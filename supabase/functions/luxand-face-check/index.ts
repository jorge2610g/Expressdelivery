import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';
import { cropToFace, findDocumentFace, loadCascade, prepareForDetection } from './face_crop.ts';

// PILOTO de verificación facial (Luxand.cloud). Solo cuentas de Prueba y solo con el
// interruptor del panel encendido (app_settings.luxand_face_pilot_enabled, apagado por
// defecto). No reemplaza a Didit ni a la revisión manual: la «decisión sugerida» no la
// lee ningún otro proceso.
// Secreto necesario en Supabase (Edge Functions > Secrets): LUXAND_API_TOKEN.
// Sin él responde 503 not_configured. El token nunca se escribe en código, respuestas ni logs.
//
// Entrada (JSON): { selfie_base64, document_base64 } (jpeg o png, máximo 4 MB cada una),
// o multipart con los campos `selfie` y `document`. Las fotos NO se guardan: se envían
// a Luxand desde el servidor y se descartan.
// Llamadas a Luxand por intento: 2 (vida de la selfie + similitud selfie/carnet). La cara del
// carnet se busca y se recorta aquí mismo con un detector local (sin llamadas extra).
const cors = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, apikey, content-type, x-client-info',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};
const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { ...cors, 'Content-Type': 'application/json' },
  });

const LUXAND = 'https://api.luxand.cloud';
const MAX_BYTES = 4 * 1024 * 1024;
const TIMEOUT_MS = 20_000;

const MESSAGES: Record<string, string> = {
  unauthorized: 'Tu sesión no es válida. Vuelve a entrar.',
  disabled: 'Esta prueba no está habilitada.',
  not_allowed: 'Esta prueba no está disponible para tu cuenta.',
  not_configured: 'La prueba todavía no está lista.',
  monthly_cap: 'Se alcanzó el límite de pruebas de este mes.',
  daily_limit: 'Hiciste demasiadas pruebas hoy. Intenta mañana.',
  too_soon: 'Espera unos segundos antes de probar de nuevo.',
  bad_request: 'No pudimos leer las fotos. Inténtalo otra vez.',
  invalid_image: 'Las fotos deben ser JPG o PNG.',
  image_too_large: 'Cada foto debe pesar menos de 4 MB.',
  method_not_allowed: 'Solicitud no permitida.',
};
const fail = (error: string, status: number) =>
  json({ ok: false, error, message: MESSAGES[error] ?? 'No se pudo completar la prueba.' }, status);

// Tipo real por los primeros bytes (no por lo que declare el cliente).
export function sniffImage(bytes: Uint8Array): 'image/jpeg' | 'image/png' | null {
  if (bytes.length > 3 && bytes[0] === 0xff && bytes[1] === 0xd8 && bytes[2] === 0xff) return 'image/jpeg';
  if (bytes.length > 4 && bytes[0] === 0x89 && bytes[1] === 0x50 && bytes[2] === 0x4e && bytes[3] === 0x47) return 'image/png';
  return null;
}

function decodeBase64(raw: unknown): Uint8Array | null {
  if (typeof raw !== 'string' || raw.length === 0) return null;
  const clean = raw.replace(/^data:[^,]*,/, '').replace(/\s/g, '');
  if (clean.length > Math.ceil((MAX_BYTES * 4) / 3) + 8) return new Uint8Array(MAX_BYTES + 1);
  try {
    const bin = atob(clean);
    const out = new Uint8Array(bin.length);
    for (let i = 0; i < bin.length; i++) out[i] = bin.charCodeAt(i);
    return out;
  } catch {
    return null;
  }
}

function num(v: unknown): number | null {
  const n = typeof v === 'string' ? Number(v) : v;
  return typeof n === 'number' && Number.isFinite(n) ? n : null;
}

// La documentación pública de Luxand no muestra ejemplos de respuesta: se lee de forma
// defensiva y siempre se guarda la respuesta cruda (sin imágenes).
export function parseSimilarity(raw: any): { score: number | null; match: boolean | null } {
  let score: number | null = null;
  for (const k of ['score', 'similarity', 'probability', 'confidence']) {
    score = num(raw?.[k]);
    if (score !== null) break;
  }
  if (score !== null && score > 1) score = score / 100;
  if (score !== null && (score < 0 || score > 1)) score = null;
  let match: boolean | null = null;
  if (typeof raw?.match === 'boolean') match = raw.match;
  else if (typeof raw?.similar === 'boolean') match = raw.similar;
  return { score, match };
}

export function parseLiveness(raw: any, min: number): { live: boolean | null; score: number | null; text: string | null } {
  const text = typeof raw?.result === 'string' ? raw.result : typeof raw?.status === 'string' ? raw.status : null;
  let score: number | null = null;
  for (const k of ['score', 'liveness', 'probability', 'confidence']) {
    score = num(raw?.[k]);
    if (score !== null) break;
  }
  if (score !== null && score > 1) score = score / 100;
  if (score !== null && (score < 0 || score > 1)) score = null;
  let live: boolean | null = null;
  if (score !== null) live = score >= min;
  else if (text) {
    const t = text.toLowerCase();
    if (t === 'real' || t === 'live') live = true;
    else if (t === 'fake' || t === 'spoof') live = false;
  }
  return { live, score, text };
}

// Regla conservadora: ante cualquier duda o error, revisión manual. «fail» solo si la
// vida es claramente falsa Y la similitud es claramente baja.
export function decide(
  live: boolean | null,
  sim: number | null,
  t: { similarity_pass: number; similarity_review: number },
): 'pass' | 'manual_review' | 'fail' {
  if (live === null || sim === null) return 'manual_review';
  if (live && sim >= t.similarity_pass) return 'pass';
  if (!live && sim < t.similarity_review) return 'fail';
  return 'manual_review';
}

// Luxand responde 200 con {status:'failure', message:'No face detected...'} si falta cara.
export function isNoFace(raw: any): boolean {
  return raw?.status === 'failure' && /no face/i.test(String(raw?.message ?? ''));
}

// Quita textos largos o con aspecto de imagen antes de guardar la respuesta cruda.
export function scrub(v: unknown, depth = 0): unknown {
  if (depth > 4) return null;
  if (typeof v === 'string') return v.length > 300 ? '[omitido]' : v;
  if (Array.isArray(v)) return v.slice(0, 20).map((x) => scrub(x, depth + 1));
  if (v && typeof v === 'object') {
    const out: Record<string, unknown> = {};
    for (const [k, val] of Object.entries(v as Record<string, unknown>).slice(0, 40)) out[k] = scrub(val, depth + 1);
    return out;
  }
  return v;
}

async function callLuxand(token: string, path: string, form: FormData): Promise<{ status: number; body: unknown }> {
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

const blobOf = (bytes: Uint8Array, type: string) => new Blob([bytes], { type });
const ext = (type: string) => (type === 'image/png' ? 'png' : 'jpg');

Deno.serve(async (request) => {
  if (request.method === 'OPTIONS') return new Response('ok', { headers: cors });
  if (request.method !== 'POST') return fail('method_not_allowed', 405);

  const url = Deno.env.get('SUPABASE_URL');
  const anon = Deno.env.get('SUPABASE_ANON_KEY');
  const service = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
  if (!url || !anon || !service) return fail('not_configured', 503);

  const authHeader = request.headers.get('authorization') ?? '';
  const userClient = createClient(url, anon, { global: { headers: { Authorization: authHeader } } });
  const { data: auth } = await userClient.auth.getUser();
  const userId = auth?.user?.id;
  if (!userId) return fail('unauthorized', 401);

  const admin = createClient(url, service);

  // 1) Interruptor y cuenta de Prueba (cualquier error cuenta como apagado).
  const { data: access, error: accessError } = await admin.rpc('face_pilot_access_v1', { p_user: userId });
  if (accessError) return fail('disabled', 403);
  if (access) return fail(String(access), 403);

  // 2) Secreto.
  const token = Deno.env.get('LUXAND_API_TOKEN');
  if (!token) return fail('not_configured', 503);

  // 3) Entrada.
  let selfie: Uint8Array | null = null;
  let document: Uint8Array | null = null;
  try {
    const ctype = request.headers.get('content-type') ?? '';
    if (ctype.includes('multipart/form-data')) {
      const form = await request.formData();
      const s = form.get('selfie');
      const d = form.get('document');
      if (s instanceof File && d instanceof File) {
        if (s.size > MAX_BYTES || d.size > MAX_BYTES) return fail('image_too_large', 413);
        selfie = new Uint8Array(await s.arrayBuffer());
        document = new Uint8Array(await d.arrayBuffer());
      }
    } else {
      const body = await request.json();
      selfie = decodeBase64(body?.selfie_base64);
      document = decodeBase64(body?.document_base64);
    }
  } catch {
    return fail('bad_request', 400);
  }
  if (!selfie || !document) return fail('bad_request', 400);
  if (selfie.length > MAX_BYTES || document.length > MAX_BYTES) return fail('image_too_large', 413);
  const selfieType = sniffImage(selfie);
  const documentType = sniffImage(document);
  if (!selfieType || !documentType) return fail('invalid_image', 415);

  // 4) Reserva atómica (tope mensual, diario y separación entre intentos).
  const { data: reserved, error: reserveError } = await admin.rpc('face_pilot_reserve_v1', { p_user: userId });
  if (reserveError || !reserved) return fail('not_allowed', 403);
  if (reserved.ok !== true) {
    const code = String(reserved.error ?? 'not_allowed');
    return fail(code, code === 'monthly_cap' || code === 'daily_limit' || code === 'too_soon' ? 429 : 403);
  }
  const rowId = String(reserved.id);
  const th = {
    liveness_min: num(reserved.liveness_min) ?? 0.5,
    similarity_pass: num(reserved.similarity_pass) ?? 0.85,
    similarity_review: num(reserved.similarity_review) ?? 0.6,
  };

  let calls = 0;
  const raws: Record<string, unknown> = {};
  let errorText: string | null = null;
  let live: boolean | null = null;
  let liveScore: number | null = null;
  let liveText: string | null = null;
  let sim: number | null = null;
  let simMatch: boolean | null = null;
  let docFaceFound: boolean | null = null;
  let docCropped = false;
  let docBytes: Uint8Array = document;
  let docType: 'image/jpeg' | 'image/png' = documentType;

  // 5) Vida de la selfie.
  try {
    const f = new FormData();
    f.append('photo', blobOf(selfie, selfieType), `selfie.${ext(selfieType)}`);
    calls++;
    const r = await callLuxand(token, '/photo/liveness/v2', f);
    raws.liveness = { status: r.status, body: scrub(r.body) };
    if (r.status === 200) {
      const p = parseLiveness(r.body, th.liveness_min);
      live = p.live; liveScore = p.score; liveText = p.text;
    } else {
      errorText = `liveness_http_${r.status}`;
    }
  } catch (e) {
    errorText = (e as Error)?.name === 'AbortError' ? 'liveness_timeout' : 'liveness_failed';
  }

  // 6) Cara del carnet: detector local (gratis), recorte con margen y, si hace falta, se endereza.
  if (!errorText) {
    try {
      const prepared = await prepareForDetection(document);
      if (prepared) {
        const cascade = await loadCascade();
        const found = cascade ? findDocumentFace(prepared, cascade) : null;
        docFaceFound = found !== null;
        raws.local_detect = { found: docFaceFound, image: { w: prepared.width, h: prepared.height } };
        if (found) {
          const c = await cropToFace(prepared, found);
          docBytes = c.jpeg;
          docType = 'image/jpeg';
          docCropped = c.cropped;
          raws.crop = { cropped: c.cropped, rot: c.rot, box: c.box, out: c.out };
        }
      }
    } catch {
      // Si el recorte falla se compara el carnet entero (como antes).
      raws.local_detect = { error: 'crop_failed' };
    }
  }

  // 7) Similitud selfie vs carnet (recortado si hubo recorte).
  if (!errorText) {
    try {
      const f = new FormData();
      f.append('face1', blobOf(selfie, selfieType), `selfie.${ext(selfieType)}`);
      f.append('face2', blobOf(docBytes, docType), `document.${ext(docType)}`);
      f.append('threshold', String(th.similarity_pass));
      calls++;
      const r = await callLuxand(token, '/photo/similarity', f);
      raws.similarity = { status: r.status, body: scrub(r.body) };
      if (r.status === 200) {
        const p = parseSimilarity(r.body);
        sim = p.score; simMatch = p.match;
        if (sim === null && isNoFace(r.body)) errorText = docFaceFound === false ? 'no_face_in_document' : 'no_face_detected';
      } else {
        errorText = `similarity_http_${r.status}`;
      }
    } catch (e) {
      errorText = (e as Error)?.name === 'AbortError' ? 'similarity_timeout' : 'similarity_failed';
    }
  }

  // 8) Resultado: ante error o duda, revisión manual (nunca rechazo automático por error).
  const harmless = errorText === 'no_face_in_document' || errorText === 'no_face_detected';
  const decision = errorText ? 'manual_review' : decide(live, sim, th);
  await admin
    .from('face_pilot_results')
    .update({
      status: errorText && !harmless ? 'error' : 'done',
      document_face_found: docFaceFound,
      document_auto_cropped: docCropped,
      finished_at: new Date().toISOString(),
      liveness_live: live,
      liveness_score: liveScore,
      liveness_text: liveText,
      similarity_score: sim,
      similarity_match: simMatch,
      decision,
      luxand_raw: raws,
      calls_spent: calls,
      error: errorText,
    })
    .eq('id', rowId);

  return json({
    ok: true,
    is_live: live,
    similarity_percent: sim === null ? null : Math.round(sim * 1000) / 10,
    decision,
    had_error: errorText !== null && !harmless,
    no_face_in_document: harmless,
    auto_cropped: docCropped,
  });
});
