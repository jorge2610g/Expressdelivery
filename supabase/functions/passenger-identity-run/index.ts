import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';
import { MAX_BYTES, sniffImage, toBase64 } from './reader_images.ts';
import {
  displayName, estimateCostUsd, parseGeminiResponse, PROMPT, readNumberDisplay, RESPONSE_SCHEMA,
} from './document_logic.mjs';
import { cropToFace, findDocumentFace, loadCascade, prepareForDetection } from './face_crop.ts';

// VERIFICACIÓN DE IDENTIDAD DEL PASAJERO. Misma lectura del carnet (Gemini) y misma comparación de cara
// (Luxand) que el conductor, con las tablas del pasajero. Nunca rechaza ni bloquea: ante cualquier duda
// la base deja el caso en revisión manual o vuelve a pedir el documento.
// Quién puede llamar: el propio pasajero (solo para sí mismo, kind identity|selfie) o un administrador
// (action finalize, para dejar la selfie aprobada como foto de perfil). El interruptor lo aplica la base.
// Secretos: GEMINI_API_KEY y LUXAND_API_TOKEN. Ningún dato del documento se escribe en logs.
const cors = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, apikey, content-type, x-client-info',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};
const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors, 'Content-Type': 'application/json' } });

const GEMINI = 'https://generativelanguage.googleapis.com/v1beta/models';
const MODEL = Deno.env.get('GEMINI_DOCUMENT_MODEL') || 'gemini-3.1-flash-lite';
const LUXAND = 'https://api.luxand.cloud';
const BUCKET = 'passenger-verification';
const PROFILE_BUCKET = 'passenger-profile';
const FACE_MAX_BYTES = 4 * 1024 * 1024;
const TIMEOUT_MS = 30_000;
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

const PROMPT_TWO = `${PROMPT}\nRecibes frente y reverso del mismo documento; une los datos de ambas caras. En el carnet antiguo de Bolivia puede no haber fecha de emisión: en ese caso issue_date es null.`;

async function callGemini(key: string, images: { mime: string; b64: string }[], withThinking: boolean) {
  const ctrl = new AbortController();
  const timer = setTimeout(() => ctrl.abort(), TIMEOUT_MS);
  try {
    const generationConfig: Record<string, unknown> = {
      temperature: 0, responseMimeType: 'application/json', responseSchema: RESPONSE_SCHEMA, maxOutputTokens: 1500,
    };
    if (withThinking) generationConfig.thinkingConfig = { thinkingLevel: 'low' };
    const res = await fetch(`${GEMINI}/${MODEL}:generateContent`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', 'x-goog-api-key': key },
      body: JSON.stringify({
        contents: [{ role: 'user', parts: [{ text: images.length > 1 ? PROMPT_TWO : PROMPT }, ...images.map((i) => ({ inlineData: { mimeType: i.mime, data: i.b64 } }))] }],
        generationConfig,
      }),
      signal: ctrl.signal,
    });
    let body: any = null;
    try { body = await res.json(); } catch { body = null; }
    return { status: res.status, body };
  } catch {
    return { status: 0, body: null };
  } finally {
    clearTimeout(timer);
  }
}

async function luxand(token: string, path: string, form: FormData) {
  const ctrl = new AbortController();
  const timer = setTimeout(() => ctrl.abort(), 20_000);
  try {
    const res = await fetch(`${LUXAND}${path}`, { method: 'POST', headers: { token }, body: form, signal: ctrl.signal });
    let body: unknown = null;
    try { body = await res.json(); } catch { body = null; }
    return { status: res.status, body };
  } finally {
    clearTimeout(timer);
  }
}

function num(v: unknown): number | null {
  const n = typeof v === 'string' ? Number(v) : v;
  return typeof n === 'number' && Number.isFinite(n) ? n : null;
}
function score01(raw: any, keys: string[]): number | null {
  let score: number | null = null;
  for (const k of keys) { score = num(raw?.[k]); if (score !== null) break; }
  if (score !== null && score > 1) score = score / 100;
  if (score !== null && (score < 0 || score > 1)) score = null;
  return score;
}

async function download(admin: any, path: string): Promise<Uint8Array | null> {
  const d = await admin.storage.from(BUCKET).download(path);
  if (d.error || !d.data) return null;
  return new Uint8Array(await d.data.arrayBuffer());
}

// Lee el carnet (frente y reverso). null si el lector no respondió: la base deja el caso en revisión.
async function readCard(admin: any, geminiKey: string, job: any): Promise<Record<string, unknown> | null> {
  const front = await download(admin, String(job.front_path));
  if (!front || front.length > MAX_BYTES) return null;
  const fm = sniffImage(front);
  if (!fm) return null;
  const images = [{ mime: fm, b64: toBase64(front) }];
  if (job.back_path && job.back_path !== job.front_path) {
    const back = await download(admin, String(job.back_path));
    const bm = back && back.length <= MAX_BYTES ? sniffImage(back) : null;
    if (back && bm) images.push({ mime: bm, b64: toBase64(back) });
  }
  let g = await callGemini(geminiKey, images, true);
  if (g.status === 400) g = await callGemini(geminiKey, images, false);
  if (g.status !== 200) return null;
  const parsed = parseGeminiResponse(g.body);
  if (!parsed.ok) return null;
  const d = parsed.data;
  const usage = g.body?.usageMetadata ?? {};
  return {
    is_identity_document: d.is_identity_document === true,
    document_type: d.document_type,
    country: d.country,
    number: d.is_identity_document ? readNumberDisplay(d.number, d.complement, d.country) : null,
    birth_date: d.birth_date, issue_date: d.issue_date, expiry_date: d.expiry_date,
    full_name: d.is_identity_document ? displayName(d.given_names, d.surnames) : null,
    cost: estimateCostUsd(usage, MODEL),
  };
}

// Compara la selfie con la foto de referencia (la cara del carnet o la selfie fija aprobada al verificar el carnet).
async function faceCheck(admin: any, token: string | undefined, job: any, kind: string, livenessMin: number, similarityMin: number) {
  if (!token || job.face_allowed !== true) return { status: 'unavailable', calls_spent: 0 };
  let calls = 0;
  try {
    const selfie = await download(admin, String(job.selfie_path));
    const refPath = kind === 'identity' ? String(job.front_path) : String(job.reference_path ?? '');
    const ref = refPath ? await download(admin, refPath) : null;
    if (!selfie || !ref || selfie.length > FACE_MAX_BYTES || ref.length > FACE_MAX_BYTES) return { status: 'unavailable', calls_spent: 0 };
    const st = sniffImage(selfie);
    const rt = sniffImage(ref);
    if (!st || !rt) return { status: 'unavailable', calls_spent: 0 };

    const f1 = new FormData();
    f1.append('photo', new Blob([selfie], { type: st }), st === 'image/png' ? 'selfie.png' : 'selfie.jpg');
    calls++;
    const lv = await luxand(token, '/photo/liveness/v2', f1);
    if (lv.status !== 200) return { status: 'error', calls_spent: calls, error: `liveness_http_${lv.status}` };
    const lscore = score01(lv.body, ['score', 'liveness', 'probability', 'confidence']);
    const ltext = typeof (lv.body as any)?.result === 'string' ? String((lv.body as any).result).toLowerCase() : '';
    const live = lscore !== null ? lscore >= livenessMin : ltext === 'real' || ltext === 'live' ? true : ltext === 'fake' || ltext === 'spoof' ? false : null;

    let refBytes = ref;
    let refMime: 'image/jpeg' | 'image/png' = rt;
    if (kind === 'identity') {
      // Recorta la cara del carnet con el detector local (gratis); si no se puede, compara la foto entera.
      try {
        const prepared = await prepareForDetection(ref);
        const cascade = prepared ? await loadCascade() : null;
        const found = prepared && cascade ? findDocumentFace(prepared, cascade) : null;
        if (prepared && found) { refBytes = (await cropToFace(prepared, found)).jpeg; refMime = 'image/jpeg'; }
      } catch { /* se compara el carnet entero */ }
    }
    const f2 = new FormData();
    f2.append('face1', new Blob([selfie], { type: st }), st === 'image/png' ? 'selfie.png' : 'selfie.jpg');
    f2.append('face2', new Blob([refBytes], { type: refMime }), refMime === 'image/png' ? 'ref.png' : 'ref.jpg');
    f2.append('threshold', String(similarityMin));
    calls++;
    const sm = await luxand(token, '/photo/similarity', f2);
    if (sm.status !== 200) return { status: 'error', calls_spent: calls, error: `similarity_http_${sm.status}`, liveness: lscore, live };
    if ((sm.body as any)?.status === 'failure' && /no face/i.test(String((sm.body as any)?.message ?? ''))) {
      return { status: 'done', calls_spent: calls, liveness: lscore, live, error: 'no_face_detected' };
    }
    const sim = score01(sm.body, ['score', 'similarity', 'probability', 'confidence']);
    return { status: sim === null ? 'error' : 'done', calls_spent: calls, similarity: sim, liveness: lscore, live, error: sim === null ? 'no_score' : null };
  } catch {
    return { status: 'error', calls_spent: calls, error: 'unexpected_error' };
  }
}

// Deja la selfie aprobada como foto de perfil del pasajero.
async function setProfilePhoto(admin: any, userId: string, selfiePath: string) {
  const bytes = await download(admin, selfiePath);
  const mime = bytes ? sniffImage(bytes) : null;
  if (!bytes || !mime) return;
  const ext = mime === 'image/png' ? 'png' : 'jpg';
  const path = `${userId}/profile.${ext}`;
  const up = await admin.storage.from(PROFILE_BUCKET).upload(path, bytes, { contentType: mime, upsert: true });
  if (up.error) return;
  await admin.rpc('passenger_identity_set_photo_v1', { p_user: userId, p_path: path });
}

async function process(admin: any, userId: string, kind: string) {
  try {
    const { data: job } = await admin.rpc('passenger_identity_job_v1', { p_user: userId, p_kind: kind });
    if (!job || job.ok !== true) return;
    const geminiKey = Deno.env.get('GEMINI_API_KEY');
    const token = Deno.env.get('LUXAND_API_TOKEN') || undefined;
    const similarityMin = num(job.similarity_min) ?? 0.85;
    const livenessMin = num(job.liveness_min) ?? 0.6;
    const result: Record<string, unknown> = {};
    if (kind === 'identity') {
      result.read = geminiKey ? (await readCard(admin, geminiKey, job)) ?? {} : {};
    }
    const face = await faceCheck(admin, token, job, kind, livenessMin, similarityMin);
    result.face = face;
    result.calls_spent = face.calls_spent ?? 0;
    result.error = (face as any).error ?? null;
    const { data: applied } = await admin.rpc('passenger_identity_apply_v1', {
      p_user: userId, p_check: job.check_id, p_kind: kind, p_result: result,
    });
    if (applied?.decision === 'approved' && kind === 'identity') await setProfilePhoto(admin, userId, String(job.selfie_path));
    // La selfie de cada día solo se usa para comparar: no se guarda (la referencia fija es la del primer carnet).
    if (kind === 'selfie' && job.selfie_path && job.selfie_path !== job.reference_path) {
      await admin.storage.from(BUCKET).remove([String(job.selfie_path)]);
    }
  } catch { /* la base ya dejó el caso pendiente: el panel lo puede revisar */ }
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

  if (body?.action === 'finalize') {
    // Administración: tras aprobar a mano, deja la selfie como foto de perfil.
    const target = typeof body.user_id === 'string' && UUID.test(body.user_id) ? body.user_id.toLowerCase() : null;
    if (!target) return json({ ok: false, error: 'bad_request' }, 400);
    const { data: info, error } = await userClient.rpc('admin_passenger_identity_get_v1', { p_user: target });
    if (error || !info?.exists || info.status !== 'approved' || !info.selfie_path) return json({ ok: false, error: 'not_allowed' }, 403);
    await setProfilePhoto(admin, target, String(info.selfie_path));
    return json({ ok: true });
  }

  const kind = body?.kind === 'selfie' ? 'selfie' : body?.kind === 'identity' ? 'identity' : null;
  if (!kind) return json({ ok: false, error: 'bad_request' }, 400);
  // Responde enseguida; el trabajo sigue en segundo plano y el pasajero nunca espera ni queda bloqueado.
  const work = process(admin, userId, kind);
  try { (globalThis as any).EdgeRuntime?.waitUntil(work); } catch { /* sigue igual */ }
  return json({ ok: true });
});
