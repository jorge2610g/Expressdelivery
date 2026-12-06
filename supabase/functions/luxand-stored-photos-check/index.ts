import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';
import { cropToFace, findDocumentFace, loadCascade, prepareForDetection } from './face_crop.ts';

// PILOTO Luxand, prueba «carnet guardado vs foto de perfil». El conductor NO sube nada:
// el servidor baja las dos fotos ya guardadas, busca y recorta la cara del carnet con un detector local (sin llamadas extra) y hace UNA llamada a /photo/similarity y
// descarta las fotos. Solo cuentas de Prueba y solo con el interruptor del piloto
// encendido (app_settings.luxand_face_pilot_enabled). No cambia ninguna decisión real.
// Quién puede llamar: un administrador central con acceso a Prueba (indica driver_id) o
// un conductor de Prueba sobre sí mismo. Secreto: LUXAND_API_TOKEN (nunca se escribe en logs).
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
const BUCKET = 'driver-onboarding';
const MAX_BYTES = 4 * 1024 * 1024;
const TIMEOUT_MS = 20_000;

const MESSAGES: Record<string, string> = {
  unauthorized: 'Tu sesión no es válida. Vuelve a entrar.',
  disabled: 'Esta prueba no está habilitada.',
  not_allowed: 'Esta prueba no está disponible para tu cuenta.',
  not_configured: 'La prueba todavía no está lista.',
  monthly_cap: 'Se alcanzó el límite de pruebas de este mes.',
  daily_limit: 'Ese conductor ya tuvo demasiadas pruebas hoy.',
  too_soon: 'Espera unos segundos antes de probar de nuevo.',
  bad_request: 'Solicitud no válida.',
  missing_photos: 'Ese conductor no tiene guardados el carnet y la foto de perfil.',
  same_image: 'El carnet guardado y la foto de perfil son el mismo archivo; no se compara.',
  unsupported_format: 'Una de las fotos guardadas no es JPG o PNG.',
  image_too_large: 'Una de las fotos guardadas pesa más de 4 MB.',
  download_failed: 'No se pudieron leer las fotos guardadas.',
  method_not_allowed: 'Solicitud no permitida.',
};
const fail = (error: string, status: number) =>
  json({ ok: false, error, message: MESSAGES[error] ?? 'No se pudo completar la prueba.' }, status);

export function sniffImage(bytes: Uint8Array): 'image/jpeg' | 'image/png' | null {
  if (bytes.length > 3 && bytes[0] === 0xff && bytes[1] === 0xd8 && bytes[2] === 0xff) return 'image/jpeg';
  if (bytes.length > 4 && bytes[0] === 0x89 && bytes[1] === 0x50 && bytes[2] === 0x4e && bytes[3] === 0x47) return 'image/png';
  return null;
}

function num(v: unknown): number | null {
  const n = typeof v === 'string' ? Number(v) : v;
  return typeof n === 'number' && Number.isFinite(n) ? n : null;
}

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

// Luxand responde 200 con {status:'failure', message:'No face detected...'} cuando una de
// las dos fotos no tiene cara (no dice cuál). Es un resultado útil, no un error.
export function isNoFace(raw: any): boolean {
  return raw?.status === 'failure' && /no face/i.test(String(raw?.message ?? ''));
}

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

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

Deno.serve(async (request) => {
  if (request.method === 'OPTIONS') return new Response('ok', { headers: cors });
  if (request.method !== 'POST') return fail('method_not_allowed', 405);

  const url = Deno.env.get('SUPABASE_URL');
  const anon = Deno.env.get('SUPABASE_ANON_KEY');
  const service = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
  if (!url || !anon || !service) return fail('not_configured', 503);

  const userClient = createClient(url, anon, {
    global: { headers: { Authorization: request.headers.get('authorization') ?? '' } },
  });
  const { data: auth } = await userClient.auth.getUser();
  const userId = auth?.user?.id;
  if (!userId) return fail('unauthorized', 401);

  let requested: unknown = null;
  try {
    const body = await request.json();
    requested = body?.driver_id ?? null;
  } catch {
    requested = null;
  }
  let driverId = userId;
  if (requested !== null && requested !== userId) {
    // Otro conductor: solo un administrador central con acceso a Prueba.
    if (typeof requested !== 'string' || !UUID.test(requested)) return fail('bad_request', 400);
    const { data: isAdmin } = await userClient.rpc('face_pilot_stored_admin_ok_v1');
    if (isAdmin !== true) return fail('not_allowed', 403);
    driverId = requested.toLowerCase();
  }

  const admin = createClient(url, service);

  // 1) Interruptor y cuenta de Prueba del conductor (nunca Producción).
  const { data: access, error: accessError } = await admin.rpc('face_pilot_access_v1', { p_user: driverId });
  if (accessError) return fail('disabled', 403);
  if (access) return fail(String(access), 403);

  // 2) Secreto.
  const token = Deno.env.get('LUXAND_API_TOKEN');
  if (!token) return fail('not_configured', 503);

  // 3) Reserva atómica de 1 llamada (tope mensual, diario y separación).
  const { data: reserved, error: reserveError } = await admin.rpc('face_pilot_reserve_stored_v1', {
    p_driver: driverId,
    p_requested_by: userId,
  });
  if (reserveError || !reserved) return fail('not_allowed', 403);
  if (reserved.ok !== true) {
    const code = String(reserved.error ?? 'not_allowed');
    const status = code === 'monthly_cap' || code === 'daily_limit' || code === 'too_soon' ? 429
      : code === 'missing_photos' || code === 'same_image' ? 422 : 403;
    return fail(code, status);
  }
  const rowId = String(reserved.id);
  const finish = (patch: Record<string, unknown>) =>
    admin.from('face_pilot_results').update({ finished_at: new Date().toISOString(), ...patch }).eq('id', rowId);

  // 4) Bajar las dos fotos (quedan solo en memoria).
  let profile: Uint8Array;
  let front: Uint8Array;
  try {
    const [a, b] = await Promise.all([
      admin.storage.from(BUCKET).download(String(reserved.profile_path)),
      admin.storage.from(BUCKET).download(String(reserved.front_path)),
    ]);
    if (a.error || b.error || !a.data || !b.data) throw new Error('download');
    profile = new Uint8Array(await a.data.arrayBuffer());
    front = new Uint8Array(await b.data.arrayBuffer());
  } catch {
    await finish({ status: 'error', calls_spent: 0, error: 'download_failed' });
    return fail('download_failed', 502);
  }
  if (profile.length > MAX_BYTES || front.length > MAX_BYTES) {
    await finish({ status: 'error', calls_spent: 0, error: 'image_too_large' });
    return fail('image_too_large', 413);
  }
  const profileType = sniffImage(profile);
  const frontType = sniffImage(front);
  if (!profileType || !frontType) {
    await finish({ status: 'error', calls_spent: 0, error: 'unsupported_format' });
    return fail('unsupported_format', 415);
  }

  // 5) Cara del carnet: detector local (gratis), recorte con margen y, si hace falta, se endereza.
  let sim: number | null = null;
  let simMatch: boolean | null = null;
  let errorText: string | null = null;
  let raw: unknown = null;
  let detectRaw: unknown = null;
  let cropRaw: unknown = null;
  let calls = 0;
  let docFaceFound: boolean | null = null;
  let docCropped = false;
  let frontBytes: Uint8Array = front;
  let frontMime: 'image/jpeg' | 'image/png' = frontType;
  try {
    const prepared = await prepareForDetection(front);
    if (prepared) {
      const cascade = await loadCascade();
      const found = cascade ? findDocumentFace(prepared, cascade) : null;
      docFaceFound = found !== null;
      detectRaw = { found: docFaceFound, image: { w: prepared.width, h: prepared.height } };
      if (found) {
        const c = await cropToFace(prepared, found);
        frontBytes = c.jpeg;
        frontMime = 'image/jpeg';
        docCropped = c.cropped;
        cropRaw = { cropped: c.cropped, rot: c.rot, box: c.box, out: c.out };
      }
    }
  } catch {
    // Si el recorte falla se compara el carnet entero (como antes).
    detectRaw = { error: 'crop_failed' };
  }

  // 6) UNA llamada de similitud (cara1 = perfil, cara2 = carnet recortado, o entero si no se halló cara).
  if (!errorText) {
    const ctrl = new AbortController();
    const timer = setTimeout(() => ctrl.abort(), TIMEOUT_MS);
    try {
      const f = new FormData();
      f.append('face1', new Blob([profile], { type: profileType }), profileType === 'image/png' ? 'profile.png' : 'profile.jpg');
      f.append('face2', new Blob([frontBytes], { type: frontMime }), frontMime === 'image/png' ? 'document.png' : 'document.jpg');
      f.append('threshold', String(num(reserved.similarity_pass) ?? 0.85));
      calls++;
      const res = await fetch(`${LUXAND}/photo/similarity`, { method: 'POST', headers: { token }, body: f, signal: ctrl.signal });
      let body: unknown = null;
      try { body = await res.json(); } catch { body = null; }
      raw = { status: res.status, body: scrub(body) };
      if (res.status === 200) {
        if (isNoFace(body)) errorText = 'no_face_detected';
        else {
          const p = parseSimilarity(body);
          sim = p.score; simMatch = p.match;
          if (sim === null) errorText = 'no_score';
        }
      } else {
        errorText = `similarity_http_${res.status}`;
      }
    } catch (e) {
      errorText = (e as Error)?.name === 'AbortError' ? 'similarity_timeout' : 'similarity_failed';
    } finally {
      clearTimeout(timer);
    }
  }

  // 7) Se guarda solo el número y el aviso; sin decisión (no afecta a nadie).
  const harmless = errorText === 'no_face_detected';
  await finish({
    status: errorText && !harmless ? 'error' : 'done',
    similarity_score: sim,
    similarity_match: simMatch,
    decision: null,
    luxand_raw: { detect: detectRaw, crop: cropRaw, similarity: raw, document_id: reserved.document_id ?? null },
    document_face_found: docFaceFound,
    document_auto_cropped: docCropped,
    calls_spent: calls,
    error: errorText,
  });

  return json({
    ok: true,
    no_face_detected: harmless,
    auto_cropped: docCropped,
    similarity_percent: sim === null ? null : Math.round(sim * 1000) / 10,
    similar: simMatch,
    had_error: errorText !== null && !harmless,
  });
});
