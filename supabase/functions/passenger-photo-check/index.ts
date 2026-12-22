import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

// FOTO DEL PASAJERO: selfie del primer viaje (first_photo), selfie del día (daily_photo) y foto del Perfil
// (profile_photo), sin carnet. Comprueba que haya una cara, que sea una persona real y, si ya hay una foto de
// referencia, que sea la misma persona. La app espera la respuesta. Nunca queda como foto de perfil una foto sin
// comprobar. Las decisiones y el interruptor los aplica la base (passenger_photo_begin_v1 y _apply_v1).
// Quién puede llamar: el propio pasajero (solo para sí mismo) o un administrador (action review).
// Secreto: LUXAND_API_TOKEN. Las fotos no se escriben en logs.
const cors = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, apikey, content-type, x-client-info',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};
const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors, 'Content-Type': 'application/json' } });

const LUXAND = 'https://api.luxand.cloud';
const BUCKET = 'passenger-verification';
const PROFILE_BUCKET = 'passenger-profile';
const MAX_BYTES = 4 * 1024 * 1024;
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const PHOTO_NAME = /^face_selfie-[0-9]+\.(jpg|png)$/;

type Mime = 'image/jpeg' | 'image/png';
function sniffImage(b: Uint8Array): Mime | null {
  if (b.length > 3 && b[0] === 0xff && b[1] === 0xd8 && b[2] === 0xff) return 'image/jpeg';
  if (b.length > 4 && b[0] === 0x89 && b[1] === 0x50 && b[2] === 0x4e && b[3] === 0x47) return 'image/png';
  return null;
}
const ext = (mime: Mime) => (mime === 'image/png' ? 'png' : 'jpg');

function num(v: unknown): number | null {
  const n = typeof v === 'string' ? Number(v) : v;
  return typeof n === 'number' && Number.isFinite(n) ? n : null;
}
function score01(raw: any, keys: string[]): number | null {
  let score: number | null = null;
  for (const k of keys) { score = num(raw?.[k]); if (score !== null) break; }
  if (score !== null && score > 1) score = score / 100;
  return score !== null && score >= 0 && score <= 1 ? score : null;
}

async function luxand(token: string, path: string, photos: Record<string, Uint8Array>, fields: Record<string, string> = {}) {
  const form = new FormData();
  for (const [key, bytes] of Object.entries(photos)) {
    const mime = sniffImage(bytes) ?? 'image/jpeg';
    form.append(key, new Blob([bytes], { type: mime }), `${key}.${ext(mime)}`);
  }
  for (const [key, value] of Object.entries(fields)) form.append(key, value);
  const ctrl = new AbortController();
  const timer = setTimeout(() => ctrl.abort(), 20_000);
  try {
    const res = await fetch(`${LUXAND}${path}`, { method: 'POST', headers: { token }, body: form, signal: ctrl.signal });
    let body: any = null;
    try { body = await res.json(); } catch { body = null; }
    return { status: res.status, body };
  } finally {
    clearTimeout(timer);
  }
}

async function download(admin: any, path: string): Promise<Uint8Array | null> {
  const d = await admin.storage.from(BUCKET).download(path);
  if (d.error || !d.data) return null;
  return new Uint8Array(await d.data.arrayBuffer());
}

async function checkPhoto(admin: any, job: any, path: string): Promise<Record<string, unknown>> {
  const token = Deno.env.get('LUXAND_API_TOKEN');
  if (!token) return { status: 'unavailable', calls_spent: 0, error: 'not_configured' };
  if (job.face_allowed !== true) return { status: 'unavailable', calls_spent: 0, error: 'monthly_cap' };
  let calls = 0;
  try {
    const photo = await download(admin, path);
    const ref = job.reference_path ? await download(admin, String(job.reference_path)) : null;
    if (!photo || (job.reference_path && !ref)) return { status: 'error', calls_spent: 0, error: 'download_failed' };
    if (photo.length > MAX_BYTES || !sniffImage(photo)) return { status: 'error', calls_spent: 0, error: 'bad_image' };

    // 1) ¿Hay una cara? La prueba de persona real sola no lo dice. Se compara con la referencia o, si todavía no
    //    hay, con la misma foto: si no hay una cara, Luxand contesta «no face».
    calls++;
    const sm = await luxand(token, '/photo/similarity', { face1: photo, face2: ref ?? photo }, { threshold: String(num(job.similarity_min) ?? 0.85) });
    if (sm.status !== 200) return { status: 'error', calls_spent: calls, error: `similarity_http_${sm.status}` };
    if (sm.body?.status === 'failure' && /no face/i.test(String(sm.body?.message ?? ''))) {
      return { status: 'done', calls_spent: calls, face: false };
    }
    const sim = score01(sm.body, ['score', 'similarity', 'probability', 'confidence']);
    if (sim === null) return { status: 'error', calls_spent: calls, error: 'no_score' };

    // 2) ¿Es una persona real?
    calls++;
    const lv = await luxand(token, '/photo/liveness/v2', { photo });
    if (lv.status !== 200) return { status: 'error', calls_spent: calls, error: `liveness_http_${lv.status}` };
    const score = score01(lv.body, ['score', 'liveness', 'probability', 'confidence']);
    const text = String(lv.body?.result ?? '').toLowerCase();
    const live = score !== null ? score >= (num(job.liveness_min) ?? 0.6)
      : text === 'real' || text === 'live' ? true
      : text === 'fake' || text === 'spoof' ? false : null;
    return {
      status: live === null ? 'error' : 'done', calls_spent: calls, face: true, live, liveness: score,
      similarity: ref ? sim : null, error: live === null ? 'no_liveness' : null,
    };
  } catch {
    return { status: 'error', calls_spent: calls, error: 'unexpected_error' };
  }
}

// Copia una foto aprobada al depósito de fotos de perfil, con nombre nuevo para que se vea al instante.
async function copyToProfile(admin: any, userId: string, path: string): Promise<string | null> {
  const bytes = await download(admin, path);
  const mime = bytes ? sniffImage(bytes) : null;
  if (!bytes || !mime) return null;
  const target = `${userId}/profile-${Date.now()}.${ext(mime)}`;
  for (let i = 0; i < 2; i++) {
    const up = await admin.storage.from(PROFILE_BUCKET).upload(target, bytes, { contentType: mime, upsert: true });
    if (!up.error) return target;
  }
  return null;
}
async function dropOldProfile(admin: any, userId: string, oldPath: unknown, newPath: string) {
  if (typeof oldPath === 'string' && oldPath.startsWith(`${userId}/`) && oldPath !== newPath) {
    await admin.storage.from(PROFILE_BUCKET).remove([oldPath]);
  }
}

async function runPhoto(admin: any, userId: string, body: any) {
  const path = typeof body?.path === 'string' ? body.path : '';
  const [folder, name, ...rest] = path.split('/');
  // Solo las selfies que subió la app en la carpeta del propio pasajero.
  if (folder !== userId || rest.length > 0 || !PHOTO_NAME.test(name ?? '')) return { ok: false, error: 'bad_path' };
  const { data: job, error } = await admin.rpc('passenger_photo_begin_v1', {
    p_user: userId, p_kind: String(body.kind ?? ''), p_path: path,
    p_consent: typeof body.consent === 'string' ? body.consent : null,
  });
  if (error) return { ok: false, error: 'unavailable' };
  if (!job?.ok) return { ok: false, error: job?.error ?? 'unavailable' };
  // Volver a mandar la foto de referencia no prueba nada, y no se debe borrar.
  const result = path === job.reference_path ? { status: 'done', calls_spent: 0, face: false } : await checkPhoto(admin, job, path);
  const { data: applied, error: applyError } = await admin.rpc('passenger_photo_apply_v1', {
    p_user: userId, p_check: job.check_id, p_path: path, p_result: result,
  });
  if (applyError || !applied?.ok) return { ok: false, error: 'unavailable' };

  if (applied.decision === 'approved' && applied.keep === true) {
    const profilePath = await copyToProfile(admin, userId, path);
    if (profilePath) {
      await admin.rpc('passenger_identity_set_photo_v1', { p_user: userId, p_path: profilePath });
      await dropOldProfile(admin, userId, job.profile_path, profilePath);
    }
  }
  const trash = [applied.keep === true || path === job.reference_path ? null : path, applied.replaced_pending]
    .filter((p) => typeof p === 'string');
  if (trash.length > 0) await admin.storage.from(BUCKET).remove(trash);
  return { ok: true, decision: applied.decision, reason: applied.reason, allowed: applied.allowed === true };
}

// Administración: foto nueva del Perfil que no coincidió con la anterior.
async function review(admin: any, userClient: any, body: any) {
  const target = typeof body.user_id === 'string' && UUID.test(body.user_id) ? body.user_id.toLowerCase() : null;
  if (!target || typeof body.approve !== 'boolean') return json({ ok: false, error: 'bad_request' }, 400);
  const { data: info, error } = await userClient.rpc('admin_passenger_identity_get_v1', { p_user: target });
  if (error || !info?.exists || !info.pending_photo_path) return json({ ok: false, error: 'not_allowed' }, 403);
  const { data: before } = await admin.from('users').select('profile_photo_path').eq('id', target).maybeSingle();
  const copied = body.approve ? await copyToProfile(admin, target, String(info.pending_photo_path)) : null;
  if (body.approve && !copied) return json({ ok: false, error: 'copy_failed' }, 503);
  const { data: done, error: reviewError } = await userClient.rpc('admin_passenger_photo_review_v1', {
    p_user: target, p_approve: body.approve, p_profile_path: copied,
  });
  if (reviewError || !done?.ok) return json({ ok: false, error: 'not_allowed' }, 403);
  if (copied) await dropOldProfile(admin, target, before?.profile_photo_path, copied);
  else await admin.storage.from(BUCKET).remove([String(done.photo_path)]);
  return json({ ok: true });
}

Deno.serve(async (request) => {
  if (request.method === 'OPTIONS') return new Response('ok', { headers: cors });
  if (request.method !== 'POST') return json({ ok: false, error: 'method_not_allowed' }, 405);
  const url = Deno.env.get('SUPABASE_URL');
  const anon = Deno.env.get('SUPABASE_ANON_KEY');
  const service = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
  if (!url || !anon || !service) return json({ ok: false, error: 'not_configured' }, 503);

  const userClient = createClient(url, anon, { global: { headers: { Authorization: request.headers.get('authorization') ?? '' } } });
  const { data: auth } = await userClient.auth.getUser();
  const userId = auth?.user?.id ?? null;
  if (!userId) return json({ ok: false, error: 'unauthorized' }, 401);
  let body: any = null;
  try { body = await request.json(); } catch { body = null; }
  const admin = createClient(url, service);
  try {
    if (body?.action === 'review') return await review(admin, userClient, body);
    return json(await runPhoto(admin, userId, body));
  } catch {
    return json({ ok: false, error: 'unavailable' }, 500);
  }
});
