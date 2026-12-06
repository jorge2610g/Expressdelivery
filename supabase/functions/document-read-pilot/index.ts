import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';
import { decodeBase64, MAX_BYTES, prepareForReader, sniffImage, toBase64 } from './image_prep.ts';
import {
  compareDate, compareName, compareNumber, estimateCostUsd, normalizeReadNumber, numberFingerprint,
  parseGeminiResponse, PROMPT, RESPONSE_SCHEMA, typedKindFor,
} from './document_logic.mjs';

// PILOTO «lectura del carnet» (Fase 1, solo medición). Lee todos los datos de la foto de un
// carnet con la API de Gemini y dice (a) qué se leyó, (b) si coincide con lo que el conductor
// tecleó y (c) si ese número ya existe en OTRA cuenta (solo sí/no y cuántas). NO cambia ningún
// registro, aprobación ni estado. Solo cuentas de Prueba y solo con el interruptor del piloto
// facial encendido (app_settings.luxand_face_pilot_enabled). No guarda fotos, ni URLs, ni la
// respuesta cruda: el número solo se guarda como huella HMAC con el secreto DOCUMENT_HASH_PEPPER.
// Quién puede llamar: un conductor de Prueba sobre sí mismo (foto subida o carnet guardado) o un
// administrador central con acceso a Prueba (carnet guardado de un conductor; sin datos legibles).
// Secretos: GEMINI_API_KEY y DOCUMENT_HASH_PEPPER. Nada de esto se escribe en logs.
const cors = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, apikey, content-type, x-client-info',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};
const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors, 'Content-Type': 'application/json' } });

const GEMINI = 'https://generativelanguage.googleapis.com/v1beta/models';
const MODEL = Deno.env.get('GEMINI_DOCUMENT_MODEL') || 'gemini-3.1-flash-lite';
const BUCKET = 'driver-onboarding';
const TIMEOUT_MS = 30_000;
const MAX_B64_CHARS = Math.ceil((MAX_BYTES * 4) / 3) + 1024;

const MESSAGES: Record<string, string> = {
  unauthorized: 'Tu sesión no es válida. Vuelve a entrar.',
  disabled: 'Esta prueba no está habilitada.',
  not_allowed: 'Esta prueba no está disponible para tu cuenta.',
  not_configured: 'La prueba todavía no está lista.',
  monthly_cap: 'Se alcanzó el límite de lecturas de este mes.',
  daily_limit: 'Ese conductor ya tuvo demasiadas lecturas hoy.',
  too_soon: 'Espera unos segundos antes de probar de nuevo.',
  bad_request: 'Solicitud no válida.',
  missing_photos: 'Ese conductor no tiene un carnet guardado.',
  invalid_image: 'La foto debe ser JPG o PNG.',
  image_too_large: 'La foto pesa más de 6 MB.',
  download_failed: 'No se pudo leer el carnet guardado.',
  reader_failed: 'No se pudo leer el carnet. Inténtalo otra vez.',
  bad_model_output: 'No se pudo entender la lectura. Inténtalo con otra foto.',
  blocked: 'El lector no pudo procesar esa foto.',
  method_not_allowed: 'Solicitud no permitida.',
};
const fail = (error: string, status: number, extra: Record<string, unknown> = {}) =>
  json({ ok: false, error, message: MESSAGES[error] ?? 'No se pudo completar la prueba.', ...extra }, status);

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

async function callGemini(key: string, mime: string, b64: string, withThinking: boolean) {
  const ctrl = new AbortController();
  const timer = setTimeout(() => ctrl.abort(), TIMEOUT_MS);
  try {
    const generationConfig: Record<string, unknown> = {
      temperature: 0,
      responseMimeType: 'application/json',
      responseSchema: RESPONSE_SCHEMA,
      maxOutputTokens: 1500,
    };
    if (withThinking) generationConfig.thinkingConfig = { thinkingLevel: 'low' };
    const res = await fetch(`${GEMINI}/${MODEL}:generateContent`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', 'x-goog-api-key': key },
      body: JSON.stringify({
        contents: [{ role: 'user', parts: [{ text: PROMPT }, { inlineData: { mimeType: mime, data: b64 } }] }],
        generationConfig,
      }),
      signal: ctrl.signal,
    });
    let body: any = null;
    try { body = await res.json(); } catch { body = null; }
    return { status: res.status, body, timedOut: false };
  } catch (e) {
    return { status: 0, body: null, timedOut: (e as Error)?.name === 'AbortError' };
  } finally {
    clearTimeout(timer);
  }
}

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

  let body: any = null;
  try { body = await request.json(); } catch { body = null; }
  const requested = body?.driver_id ?? null;
  const imageB64 = typeof body?.image_base64 === 'string' ? body.image_base64 : null;

  let driverId = userId;
  if (requested !== null && requested !== userId) {
    // Otro conductor: solo un administrador central con acceso a Prueba, y solo su carnet guardado.
    if (typeof requested !== 'string' || !UUID.test(requested) || imageB64 !== null) return fail('bad_request', 400);
    const { data: isAdmin } = await userClient.rpc('face_pilot_stored_admin_ok_v1');
    if (isAdmin !== true) return fail('not_allowed', 403);
    driverId = requested.toLowerCase();
  }
  const own = driverId === userId;
  const source: 'upload' | 'stored' = imageB64 !== null ? 'upload' : 'stored';

  const admin = createClient(url, service);

  // 1) Interruptor y cuenta de Prueba del conductor (nunca Producción).
  const { data: access, error: accessError } = await admin.rpc('face_pilot_access_v1', { p_user: driverId });
  if (accessError) return fail('disabled', 403);
  if (access) return fail(String(access), 403);

  // 2) Secretos (la huella del número es opcional: sin secreto se guarda null).
  const geminiKey = Deno.env.get('GEMINI_API_KEY');
  if (!geminiKey) return fail('not_configured', 503);
  const pepper = Deno.env.get('DOCUMENT_HASH_PEPPER') ?? '';

  // 3) La foto subida se valida ANTES de reservar (no gasta cupo si es inválida).
  let uploaded: Uint8Array | null = null;
  if (source === 'upload') {
    if ((imageB64 as string).length > MAX_B64_CHARS) return fail('image_too_large', 413);
    uploaded = decodeBase64(imageB64 as string);
    if (!uploaded) return fail('invalid_image', 400);
    if (uploaded.length > MAX_BYTES) return fail('image_too_large', 413);
    if (!sniffImage(uploaded)) return fail('invalid_image', 415);
  }

  // 4) Reserva atómica de 1 lectura (tope mensual, diario y separación).
  const { data: reserved, error: reserveError } = await admin.rpc('document_read_reserve_v1', {
    p_driver: driverId,
    p_requested_by: userId,
    p_source: source,
  });
  if (reserveError || !reserved) return fail('not_allowed', 403);
  if (reserved.ok !== true) {
    const code = String(reserved.error ?? 'not_allowed');
    const status = code === 'monthly_cap' || code === 'daily_limit' || code === 'too_soon' ? 429
      : code === 'missing_photos' ? 422 : 403;
    return fail(code, status);
  }
  const rowId = String(reserved.id);
  const closeError = async (error: string, calls = 0) => {
    await admin.rpc('document_read_finish_v1', {
      p_id: rowId,
      p_result: { status: 'error', error, calls_spent: calls, model: MODEL },
    });
  };

  // 5) Foto: la subida, o el carnet guardado (solo en memoria).
  let bytes: Uint8Array;
  if (source === 'upload') {
    bytes = uploaded as Uint8Array;
  } else {
    try {
      const dl = await admin.storage.from(BUCKET).download(String(reserved.front_path));
      if (dl.error || !dl.data) throw new Error('download');
      bytes = new Uint8Array(await dl.data.arrayBuffer());
    } catch {
      await closeError('download_failed');
      return fail('download_failed', 502);
    }
    if (bytes.length > MAX_BYTES * 2) {
      await closeError('image_too_large');
      return fail('image_too_large', 413);
    }
  }
  const mime = sniffImage(bytes);
  if (!mime) {
    await closeError('invalid_image');
    return fail('invalid_image', 415);
  }
  const prepared = await prepareForReader(bytes, mime);
  const b64 = toBase64(prepared.bytes);

  // 6) UNA lectura con Gemini (si rechaza la configuración de «pensar», se reintenta sin ella).
  const started = Date.now();
  let g = await callGemini(geminiKey, prepared.mime, b64, true);
  if (g.status === 400) g = await callGemini(geminiKey, prepared.mime, b64, false);
  const latency = Date.now() - started;
  const spent = g.status === 200 || g.timedOut ? 1 : 0;
  if (g.status !== 200) {
    const code = g.timedOut ? 'reader_timeout' : `reader_http_${g.status}`;
    await closeError(code, spent);
    // Solo se devuelve el estado del lector (nunca contenido de la foto ni del carnet).
    const hint = typeof g.body?.error?.status === 'string' ? String(g.body.error.status).slice(0, 40) : undefined;
    return fail('reader_failed', 502, { reader_status: g.status, reader_hint: hint });
  }
  const parsed = parseGeminiResponse(g.body);
  const usage = g.body?.usageMetadata ?? {};
  const cost = estimateCostUsd(usage, MODEL);
  const inTok = Number(usage.promptTokenCount) || 0;
  const outTok = (Number(usage.candidatesTokenCount) || 0) + (Number(usage.thoughtsTokenCount) || 0);
  if (!parsed.ok) {
    await admin.rpc('document_read_finish_v1', {
      p_id: rowId,
      p_result: {
        status: 'error', error: parsed.error, calls_spent: 1, model: MODEL, estimated_cost_usd: cost,
        latency_ms: latency, input_tokens: inTok, output_tokens: outTok,
      },
    });
    return fail(parsed.error, 502);
  }
  const d = parsed.data;

  // 7) Comparaciones. Los datos tecleados se usan solo aquí, en memoria.
  const num = d.number ? normalizeReadNumber(d.number, d.complement, d.country) : null;
  const kind = typedKindFor(d.document_type);
  const typed = kind && reserved.typed ? reserved.typed[kind] : null;
  const matchesTyped = !d.is_identity_document ? null
    : num ? compareNumber(num, typed?.number ?? null, d.country) : (typed?.number ? 'no_coincide' : 'sin_tecleado');
  const nameMatches = d.is_identity_document ? compareName(d.surnames, d.given_names, reserved.full_name ?? null) : null;
  const expiryMatches = d.is_identity_document ? compareDate(d.expiry_date, typed?.expires_at ?? null) : null;
  const hmac = num ? await numberFingerprint(num.core, d.country, pepper) : null;

  // 8) Se guarda solo lo normalizado (nunca el número ni los nombres) y se cuenta en otras cuentas.
  const { data: fin } = await admin.rpc('document_read_finish_v1', {
    p_id: rowId,
    p_result: {
      status: 'done',
      error: d.is_identity_document ? null : 'not_a_document',
      core: d.is_identity_document && num ? num.core : null,
      country: d.country,
      document_type: d.document_type,
      confidence: d.confidence,
      rut_valid: num?.rutValid ?? null,
      matches_typed: matchesTyped,
      name_matches: nameMatches,
      expiry_matches: expiryMatches,
      number_hmac: hmac,
      model: MODEL,
      estimated_cost_usd: cost,
      latency_ms: latency,
      input_tokens: inTok,
      output_tokens: outTok,
      calls_spent: 1,
    },
  });

  const flags = {
    is_identity_document: d.is_identity_document,
    country: d.country,
    document_type: d.document_type,
    confidence: d.confidence,
    fields_read: {
      number: d.number !== null, complement: d.complement !== null, surnames: d.surnames !== null,
      given_names: d.given_names !== null, birth_date: d.birth_date !== null,
      issue_date: d.issue_date !== null, expiry_date: d.expiry_date !== null,
    },
    rut_valid: num?.rutValid ?? null,
    matches_typed: matchesTyped,
    name_matches: nameMatches,
    expiry_matches: expiryMatches,
    number_exists_elsewhere: fin?.exists_elsewhere ?? null,
    other_accounts_count: fin?.other_accounts ?? null,
    fingerprint_saved: hmac !== null,
    latency_ms: latency,
    estimated_cost_usd: cost,
    model: MODEL,
  };
  // Los datos legibles solo van a quien probó con su propia cuenta (nunca al administrador).
  return json({
    ok: true,
    ...flags,
    ...(own && d.is_identity_document
      ? {
        read: {
          number: d.number, complement: d.complement, surnames: d.surnames, given_names: d.given_names,
          birth_date: d.birth_date, issue_date: d.issue_date, expiry_date: d.expiry_date,
        },
      }
      : {}),
  });
});
