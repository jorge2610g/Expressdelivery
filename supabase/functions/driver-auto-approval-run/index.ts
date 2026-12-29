import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';
import { Image } from 'https://deno.land/x/imagescript@1.3.0/mod.ts';
import { cropToFace, findDocumentFace, loadCascade, prepareForDetection } from './face_crop.ts';
import { normalizeReadNumber, numberFingerprint, validateRut } from '../document-review-run/document_logic.mjs';

// APROBACIÓN AUTOMÁTICA de conductores. Evalúa si la documentación coincide en todo y, si hace falta, hace la
// verificación facial (vida de la foto de perfil + parecido con la foto del carné, recortada en local).
// Nunca rechaza: ante cualquier duda deja el caso en revisión manual con motivos legibles.
// Quién puede llamar: el propio servidor (llave de servicio, desde document-review-run), un conductor
// (solo para sí mismo) o un administrador central (un conductor o {batch:true}). Sin sesión: 401.
// Quien no es administrador solo recibe {ok:true}: nunca puntajes ni motivos.
// Secreto: LUXAND_API_TOKEN (nunca se escribe en logs). Si falta, el caso queda en revisión manual.
const cors = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, apikey, content-type, x-client-info',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};
const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors, 'Content-Type': 'application/json' } });

const LUXAND = 'https://api.luxand.cloud';
const BUCKET = 'driver-onboarding';
const MAX_BYTES = 4 * 1024 * 1024;
const TIMEOUT_MS = 20_000;
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

export function sniffImage(bytes: Uint8Array): 'image/jpeg' | 'image/png' | null {
  if (bytes.length > 3 && bytes[0] === 0xff && bytes[1] === 0xd8 && bytes[2] === 0xff) return 'image/jpeg';
  if (bytes.length > 4 && bytes[0] === 0x89 && bytes[1] === 0x50 && bytes[2] === 0x4e && bytes[3] === 0x47) return 'image/png';
  return null;
}

function num(v: unknown): number | null {
  const n = typeof v === 'string' ? Number(v) : v;
  return typeof n === 'number' && Number.isFinite(n) ? n : null;
}

function score01(raw: any, keys: string[]): number | null {
  let score: number | null = null;
  for (const k of keys) {
    score = num(raw?.[k]);
    if (score !== null) break;
  }
  if (score !== null && score > 1) score = score / 100;
  if (score !== null && (score < 0 || score > 1)) score = null;
  return score;
}

export function parseLiveness(raw: any, min: number): { live: boolean | null; score: number | null } {
  const score = score01(raw, ['score', 'liveness', 'probability', 'confidence']);
  const text = typeof raw?.result === 'string' ? raw.result : typeof raw?.status === 'string' ? raw.status : null;
  let live: boolean | null = null;
  if (score !== null) live = score >= min;
  else if (text) {
    const t = text.toLowerCase();
    if (t === 'real' || t === 'live') live = true;
    else if (t === 'fake' || t === 'spoof') live = false;
  }
  return { live, score };
}

export function isNoFace(raw: any): boolean {
  return raw?.status === 'failure' && /no face/i.test(String(raw?.message ?? ''));
}

// La foto con un borde alrededor: en una selfie muy de cerca la cara llena el cuadro y el detector no la encuentra.
async function withMargin(bytes: Uint8Array): Promise<Uint8Array | null> {
  try {
    const p = await prepareForDetection(bytes);
    if (!p) return null;
    const canvas = new Image(Math.round(p.width * 1.6), Math.round(p.height * 1.6));
    canvas.fill(0x808080ff);
    canvas.composite(p.img, Math.round(p.width * 0.3), Math.round(p.height * 0.3));
    return await canvas.encodeJPEG(90);
  } catch {
    return null;
  }
}

async function luxand(token: string, path: string, form: FormData) {
  const ctrl = new AbortController();
  const timer = setTimeout(() => ctrl.abort(), TIMEOUT_MS);
  try {
    const res = await fetch(`${LUXAND}${path}`, { method: 'POST', headers: { token }, body: form, signal: ctrl.signal });
    let body: unknown = null;
    try { body = await res.json(); } catch { body = null; }
    return { status: res.status, body };
  } finally {
    clearTimeout(timer);
  }
}

// Verificación facial de UN conductor. Devuelve true si quedó una verificación terminada.
async function faceCheck(admin: any, token: string | undefined, driverId: string): Promise<boolean> {
  if (!token) return false;
  const { data: r, error } = await admin.rpc('driver_auto_approval_face_reserve_v1', { p_driver: driverId });
  if (error || !r || r.ok !== true) return false;
  if (r.reuse === true) return true;
  const rowId = String(r.id);
  const finish = (patch: Record<string, unknown>) =>
    admin.from('driver_auto_approval_face_checks').update({ finished_at: new Date().toISOString(), ...patch }).eq('id', rowId);
  const livenessMin = num(r.liveness_min) ?? 0.6;
  const similarityMin = num(r.similarity_min) ?? 0.85;
  let calls = 0;
  try {
    const [a, b] = await Promise.all([
      admin.storage.from(BUCKET).download(String(r.profile_path)),
      admin.storage.from(BUCKET).download(String(r.front_path)),
    ]);
    if (a.error || b.error || !a.data || !b.data) { await finish({ status: 'error', error: 'download_failed' }); return false; }
    const profile = new Uint8Array(await a.data.arrayBuffer());
    const front = new Uint8Array(await b.data.arrayBuffer());
    if (profile.length > MAX_BYTES || front.length > MAX_BYTES) { await finish({ status: 'error', error: 'image_too_large' }); return false; }
    const pt = sniffImage(profile);
    const ft = sniffImage(front);
    if (!pt || !ft) { await finish({ status: 'error', error: 'unsupported_format' }); return false; }

    // 1) Vida de la foto de perfil.
    const f1 = new FormData();
    f1.append('photo', new Blob([profile], { type: pt }), pt === 'image/png' ? 'profile.png' : 'profile.jpg');
    calls++;
    const lv = await luxand(token, '/photo/liveness/v2', f1);
    if (lv.status !== 200) { await finish({ status: 'error', calls_spent: calls, error: `liveness_http_${lv.status}` }); return false; }
    const live = parseLiveness(lv.body, livenessMin);

    // 2) Cara del carné: detector local (gratis) y recorte. Sin cara en el carné no se gasta la segunda llamada.
    let docFace: boolean | null = null;
    let cropped = false;
    let docBytes: Uint8Array = front;
    let docMime: 'image/jpeg' | 'image/png' = ft;
    try {
      const prepared = await prepareForDetection(front);
      if (prepared) {
        const cascade = await loadCascade();
        const found = cascade ? findDocumentFace(prepared, cascade) : null;
        docFace = found !== null;
        if (found) {
          const c = await cropToFace(prepared, found);
          docBytes = c.jpeg; docMime = 'image/jpeg'; cropped = c.cropped;
        }
      }
    } catch { /* se compara el carné entero */ }
    // Si el detector local no halló cara, se prueba igual con la foto entera: Luxand tiene su propio detector.
    // Si tampoco halla cara, el caso queda en revisión manual (nunca se aprueba ni se rechaza por esto).

    // 3) Parecido entre el perfil y la cara del carné.
    const compare = (face1: Uint8Array, mime1: string, face2: Uint8Array, mime2: string) => {
      const f2 = new FormData();
      f2.append('face1', new Blob([face1], { type: mime1 }), mime1 === 'image/png' ? 'profile.png' : 'profile.jpg');
      f2.append('face2', new Blob([face2], { type: mime2 }), mime2 === 'image/png' ? 'document.png' : 'document.jpg');
      f2.append('threshold', String(similarityMin));
      calls++;
      return luxand(token, '/photo/similarity', f2);
    };
    let sm = await compare(profile, pt, docBytes, docMime);
    // Sin cara en alguna: un solo reintento con la foto de perfil con borde y el carnet entero, sin recortar.
    if (sm.status === 200 && isNoFace(sm.body)) {
      const wide = await withMargin(profile);
      if (wide) {
        const again = await compare(wide, 'image/jpeg', front, ft);
        if (again.status === 200 && !isNoFace(again.body)) { sm = again; cropped = false; }
      }
    }
    if (sm.status !== 200) {
      await finish({ status: 'error', calls_spent: calls, liveness_live: live.live, liveness_score: live.score, error: `similarity_http_${sm.status}` });
      return false;
    }
    if (isNoFace(sm.body)) {
      // Luxand no halló cara en alguna de las dos fotos: no se puede comparar, revisión manual.
      await finish({ status: 'done', calls_spent: calls, liveness_live: live.live, liveness_score: live.score,
        document_face_found: docFace, document_auto_cropped: cropped, error: 'no_face_detected' });
      return true;
    }
    const sim = score01(sm.body, ['score', 'similarity', 'probability', 'confidence']);
    if (sim !== null && docFace === false) docFace = true; // el detector de Luxand sí halló la cara en la foto entera
    const match = typeof (sm.body as any)?.match === 'boolean' ? (sm.body as any).match
      : typeof (sm.body as any)?.similar === 'boolean' ? (sm.body as any).similar : null;
    await finish({
      status: sim === null ? 'error' : 'done', calls_spent: calls, liveness_live: live.live, liveness_score: live.score,
      similarity_score: sim, similarity_match: match, document_face_found: docFace, document_auto_cropped: cropped,
      error: sim === null ? 'no_score' : null,
    });
    return sim !== null;
  } catch (e) {
    await finish({ status: 'error', calls_spent: calls, error: (e as Error)?.name === 'AbortError' ? 'timeout' : 'unexpected_error' });
    return false;
  }
}

// Verificación de Socure (conductores de Chile): el número tecleado se compara por huella con el que leyó
// Socure. La base no tiene el secreto de las huellas, por eso se hace aquí, antes de evaluar.
async function socureNumber(admin: any, driverId: string): Promise<void> {
  const { data } = await admin.rpc('socure_docv_number_pending_v1', { p_driver: driverId });
  if (!data?.check_id) return;
  const typed = String(data.number);
  const core = normalizeReadNumber(typed, null, 'CL').core;
  const hmac = await numberFingerprint(core, 'CL', Deno.env.get('DOCUMENT_HASH_PEPPER') ?? '');
  await admin.rpc('socure_docv_number_result_v1', {
    p_check: data.check_id, p_number: typed,
    p_match: !!hmac && hmac === data.number_hmac && validateRut(typed) !== false,
  });
}

// Evalúa y, si hace falta, hace la verificación facial y vuelve a evaluar. Nunca lanza.
async function run(admin: any, token: string | undefined, driverId: string): Promise<any> {
  try {
    await socureNumber(admin, driverId);
    let { data: ev } = await admin.rpc('driver_auto_approval_evaluate_v1', { p_driver: driverId });
    if (ev?.status === 'needs_face') {
      const ok = await faceCheck(admin, token, driverId);
      ({ data: ev } = await admin.rpc('driver_auto_approval_evaluate_v1', { p_driver: driverId, p_face_unavailable: !ok }));
    }
    return ev ?? null;
  } catch {
    return null;
  }
}

Deno.serve(async (request) => {
  if (request.method === 'OPTIONS') return new Response('ok', { headers: cors });
  if (request.method !== 'POST') return json({ ok: false, error: 'method_not_allowed' }, 405);

  const url = Deno.env.get('SUPABASE_URL');
  const anon = Deno.env.get('SUPABASE_ANON_KEY');
  const service = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
  if (!url || !anon || !service) return json({ ok: false, error: 'not_configured' }, 503);

  const bearer = (request.headers.get('authorization') ?? '').replace(/^Bearer\s+/i, '').trim();
  const internal = bearer.length > 0 && bearer === service;

  let userId: string | null = null;
  let userClient: any = null;
  if (!internal) {
    userClient = createClient(url, anon, { global: { headers: { Authorization: request.headers.get('authorization') ?? '' } } });
    const { data: auth } = await userClient.auth.getUser();
    userId = auth?.user?.id ?? null;
    if (!userId) return json({ ok: false, error: 'unauthorized' }, 401);
  }

  let body: any = null;
  try { body = await request.json(); } catch { body = null; }
  const requested = body?.driver_id ?? null;
  if (requested !== null && (typeof requested !== 'string' || !UUID.test(requested))) return json({ ok: false, error: 'bad_request' }, 400);
  const wantsBatch = body?.batch === true;

  let isAdmin = internal;
  if (!internal && (wantsBatch || (requested && requested.toLowerCase() !== userId))) {
    const { data: ok } = await userClient.rpc('document_review_admin_ok_v1', { p_write: true });
    if (ok !== true) return json({ ok: false, error: 'not_allowed' }, 403);
    isAdmin = true;
  }

  const admin = createClient(url, service);
  const token = Deno.env.get('LUXAND_API_TOKEN') || undefined;
  const results: any[] = [];

  if (wantsBatch) {
    // Recuperación sin intervención: si hay una lectura atascada (la función murió a mitad), el botón
    // «Evaluar pendientes» también pide una lectura al lector con la sesión del administrador.
    if (!internal) {
      try {
        const stale = new Date(Date.now() - 3 * 60_000).toISOString();
        const { count } = await admin.from('document_review_jobs').select('id', { count: 'exact', head: true })
          .eq('status', 'running').lt('started_at', stale);
        if ((count ?? 0) > 0) {
          const ctrl = new AbortController();
          const timer = setTimeout(() => ctrl.abort(), 40_000);
          try {
            const r = await fetch(`${url}/functions/v1/document-review-run`, {
              method: 'POST',
              headers: { 'Content-Type': 'application/json', Authorization: request.headers.get('authorization') ?? '' },
              body: JSON.stringify({ drain: true }),
              signal: ctrl.signal,
            });
            await r.body?.cancel();
          } finally {
            clearTimeout(timer);
          }
        }
      } catch { /* sigue con la evaluación */ }
    }
    const { data: ids } = await admin.rpc('driver_auto_approval_candidates_v1', { p_limit: 3 });
    for (const id of (Array.isArray(ids) ? ids : []).slice(0, 3)) results.push(await run(admin, token, String(id)));
  } else {
    const driverId = (requested ? String(requested).toLowerCase() : userId) as string | null;
    if (!driverId) return json({ ok: false, error: 'bad_request' }, 400);
    results.push(await run(admin, token, driverId));
  }

  if (!isAdmin) return json({ ok: true });
  // Administración: solo estado y decisión (sin puntajes ni datos del documento).
  return json({
    ok: true,
    results: results.map((r) => (r ? { status: r.status ?? null, decision: r.decision ?? null, mode: r.mode ?? null } : null)),
  });
});
