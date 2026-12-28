import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';
import { MAX_BYTES, sniffImage, toBase64 } from './reader_images.ts';
import {
  compareName, compareNumber, displayName, estimateCostUsd, nameFingerprints, nameTokens, normalizeReadNumber, numberFingerprint,
  needsSecondReader, parseGeminiResponse, PROMPT, readNumberDisplay, RESPONSE_SCHEMA,
} from './document_logic.mjs';
import { LOOK_PROMPT, LOOK_SCHEMA, needsLook, parseLook, settleLook } from './document_look.mjs';
import { CHECK_PROMPT, CHECK_SCHEMA, checkCard, mergeCheck, parseCopy } from './document_check.mjs';

// REVISIÓN de carnets y licencias de conductores (Fase 2). Procesa la cola document_review_jobs:
// lee la foto guardada con Gemini y deja en la base banderas, huellas y, para el panel de administración, el
// número y las fechas leídas (nacimiento, emisión, vencimiento). Nunca fotos ni nombres legibles.
// Quién puede llamar: un conductor (procesa solo sus propios trabajos pendientes) o un administrador
// central con acceso a Prueba (procesa trabajos de cualquier conductor, de a pocos).
// Falla hacia «abierto»: si el lector falla, el trabajo se reintenta con espera y el conductor nunca se
// bloquea. Solo cuentas habilitadas por doc_review_access_v1 (Prueba; Producción apagada).
// Secretos: GEMINI_API_KEY y DOCUMENT_HASH_PEPPER (opcional). Ningún dato del documento se escribe en logs.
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
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

// Texto extra solo para el carnet de identidad de Bolivia (el texto base es el del piloto y no cambia).
const CARD_PROMPT_OLD = [
  'FORMATO ANTIGUO DE BOLIVIA: recibes DOS imágenes del mismo carnet, primero el frente y después el reverso.',
  'En el frente están la foto, el número y la fecha de vencimiento (Válida hasta). En el reverso están los nombres y apellidos, la fecha de nacimiento, el lugar y el estado civil.',
  'Une los datos de las dos caras en una sola respuesta. Este formato puede NO tener fecha de emisión: en ese caso issue_date es null y eso es normal. No inventes ningún dato.',
].join('\n');
const CARD_PROMPT_NEW = [
  'FORMATO NUEVO DE BOLIVIA: todos los datos están en el frente. Si recibes una segunda imagen (reverso), úsala solo como apoyo y no inventes datos.',
].join('\n');

// El texto base solo describe la licencia de Bolivia: en la de Chile el vencimiento tiene otro nombre.
const LICENSE_PROMPT = [
  'LICENCIA DE CONDUCIR DE CHILE: también puedes recibir esta licencia (country CL, document_type licencia_conducir). El document_number es el RUN con su dígito verificador.',
  'No dice «vencimiento»: expiry_date es la «FECHA DE CONTROL» (o «PRÓXIMO CONTROL»), hasta cuando vale la licencia. issue_date es la «FECHA ÚLTIMO CONTROL». No las confundas: la fecha de control es posterior a la del último control. En Chile las fechas van día, mes y año, y el mes puede venir con letras (por ejemplo 05 ENE 2029).',
  'No uses como vencimiento la fecha de la primera licencia ni la de nacimiento. Si no se lee la fecha de control, devuelve null en expiry_date. Esta licencia puede NO tener fecha de nacimiento: eso es normal.',
].join('\n');

function promptFor(cardType: string | null, images: number): string {
  if (cardType === 'old') return `${PROMPT}\n${CARD_PROMPT_OLD}`;
  if (cardType === 'new') return `${PROMPT}\n${CARD_PROMPT_NEW}`;
  if (cardType === 'license') {
    const both = 'Recibes DOS imágenes de la misma licencia, primero el frente y después el reverso: las fechas pueden estar en cualquiera de las dos caras.';
    return `${PROMPT}\n${LICENSE_PROMPT}${images > 1 ? `\n${both}` : ''}`;
  }
  return images > 1 ? `${PROMPT}\nRecibes frente y reverso del mismo documento; une los datos de ambas caras.` : PROMPT;
}

async function callGemini(key: string, images: { mime: string; b64: string }[], cardType: string | null, withThinking: boolean, ask?: { prompt: string; schema: unknown }) {
  const ctrl = new AbortController();
  const timer = setTimeout(() => ctrl.abort(), TIMEOUT_MS);
  try {
    const generationConfig: Record<string, unknown> = {
      temperature: 0,
      responseMimeType: 'application/json',
      responseSchema: ask?.schema ?? RESPONSE_SCHEMA,
      maxOutputTokens: ask ? 3000 : 1500,
    };
    if (withThinking) generationConfig.thinkingConfig = { thinkingLevel: 'low' };
    const res = await fetch(`${GEMINI}/${MODEL}:generateContent`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', 'x-goog-api-key': key },
      body: JSON.stringify({
        contents: [{ role: 'user', parts: [{ text: ask?.prompt ?? promptFor(cardType, images.length) }, ...images.map((i) => ({ inlineData: { mimeType: i.mime, data: i.b64 } }))] }],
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


// Didit (ID Verification API, unos $0.20 por carnet) es solo para emergencias. Gemini lee primero y, si duda, el conductor
// vuelve a subir el carnet. Didit entra si Gemini no responde en el último intento o si tras dos repeticiones sigue dudoso
// (didit_emergency_v1), con el interruptor «didit_id_reader_enabled» encendido para esa cuenta y el secreto DIDIT_API_KEY. Va con la revisión de falsificación de Didit (foto de pantalla, copia impresa, foto cambiada).
// Devuelve { data, approved, fraud }, o null si Didit no está disponible o falla (entonces queda lo de Gemini).
const DIDIT_URL = 'https://verification.didit.me/v3/id-verification/';
const DIDIT_COST_USD = 0.2;
const DIDIT_FRAUD: Record<string, string> = {
  SCREEN_CAPTURE_DETECTED: 'foto_de_pantalla',
  PRINTED_COPY_DETECTED: 'fotocopia',
  PORTRAIT_MANIPULATION_DETECTED: 'foto_pegada_encima',
  PUBLIC_DOCUMENT_IMAGE_DETECTED: 'muestra_de_ejemplo',
  SPECIMEN_DOCUMENT_DETECTED: 'muestra_de_ejemplo',
};
const isoDate = (v: unknown): string | null => {
  if (typeof v !== 'string' || !/^\d{4}-\d{2}-\d{2}$/.test(v)) return null;
  const ms = Date.parse(`${v}T00:00:00Z`);
  return Number.isFinite(ms) && new Date(ms).toISOString().slice(0, 10) === v ? v : null;
};
const clip = (v: unknown, max: number): string | null => {
  if (typeof v !== 'string') return null;
  const t = v.replace(/[\u0000-\u001f]/g, ' ').trim();
  return t === '' ? null : t.slice(0, max);
};
export function mapDiditResult(iv: any) {
  if (!iv || typeof iv !== 'object') return null;
  const docType = String(iv.document_type ?? '').toLowerCase();
  const isId = docType === 'identity card' || docType === 'id card';
  const state = String(iv.issuing_state ?? '').toUpperCase();
  const country = state === 'BOL' ? 'BO' : state === 'CHL' ? 'CL' : 'OTHER';
  const ok = iv.status === 'Approved';
  const c = ok ? 0.95 : 0.5; // sin aprobación de Didit la decisión automática pide revisión manual
  const number = clip(iv.document_number, 40);
  if (isId && !number) return null;
  return {
    is_identity_document: isId,
    country,
    document_type: isId ? 'cedula_identidad' : 'otro',
    number,
    complement: null,
    surnames: clip(iv.last_name, 80),
    given_names: clip(iv.first_name, 80),
    birth_date: isoDate(iv.date_of_birth),
    issue_date: isoDate(iv.date_of_issue),
    expiry_date: isoDate(iv.expiration_date),
    confidence: {
      number: c, complement: c, surnames: c, given_names: c, birth_date: c, issue_date: c,
      expiry_date: c, country: c, document_type: c,
    },
  };
}

async function readWithDidit(admin: any, job: any, front: Uint8Array, back: Uint8Array | null, technical: boolean) {
  const key = Deno.env.get('DIDIT_API_KEY');
  if (!key || job.kind !== 'identity_card') return null;
  try {
    const { data: on } = await admin.rpc('feature_switch_enabled_v1', { p_key: 'didit_id_reader_enabled', p_user: job.driver_id });
    if (on !== true) return null;
    const { data: urgent } = await admin.rpc('didit_emergency_v1', { p_job: job.job_id, p_technical: technical });
    if (urgent !== true) return null;
    // Tope mensual: al llegar a «didit_monthly_cap_usd» (por defecto US$9) queda solo Gemini hasta el mes siguiente.
    // Si no se puede comprobar el gasto, también queda solo Gemini (nunca se arriesga el tope).
    const { data: usage, error: usageError } = await admin.rpc('didit_month_usage_v1');
    if (usageError || usage?.within_budget !== true) return null;
    const form = new FormData();
    form.append('front_image', new Blob([front], { type: front[0] === 0x89 ? 'image/png' : 'image/jpeg' }), 'front.jpg');
    if (back) form.append('back_image', new Blob([back], { type: back[0] === 0x89 ? 'image/png' : 'image/jpeg' }), 'back.jpg');
    form.append('perform_document_liveness', 'true');
    const ctrl = new AbortController();
    const timer = setTimeout(() => ctrl.abort(), TIMEOUT_MS);
    try {
      const res = await fetch(DIDIT_URL, { method: 'POST', headers: { 'x-api-key': key }, body: form, signal: ctrl.signal });
      if (res.status !== 200) return null;
      const body = await res.json();
      const iv = body?.id_verification;
      const risks: string[] = (Array.isArray(iv?.warnings) ? iv.warnings : []).map((w: any) => DIDIT_FRAUD[w?.risk]).filter(Boolean);
      return { data: mapDiditResult(iv), approved: iv?.status === 'Approved', fraud: [...new Set(risks)] };
    } finally {
      clearTimeout(timer);
    }
  } catch {
    return null;
  }
}

// Procesa UN trabajo. Nunca lanza: cualquier fallo reintenta o cierra como «no se pudo leer».
async function processJob(admin: any, job: any, geminiKey: string, pepper: string): Promise<boolean> {
  const fail = async (error: string, spent = 0) => {
    await admin.rpc('document_review_fail_v1', { p_job: job.job_id, p_error: error, p_calls_spent: spent });
    return false;
  };
  try {
    const dl = await admin.storage.from(BUCKET).download(String(job.front_path));
    if (dl.error || !dl.data) return await fail('download_failed');
    const bytes = new Uint8Array(await dl.data.arrayBuffer());
    if (bytes.length > MAX_BYTES) return await fail('image_too_large');
    const mime = sniffImage(bytes);
    if (!mime) return await fail('invalid_image');
    const images = [{ mime, b64: toBase64(bytes) }];
    // Reverso; null si no hay o no se puede leer (sigue solo con el frente).
    const readBack = async (): Promise<Uint8Array | null> => {
      if (!job.back_path || job.back_path === job.front_path) return null;
      try {
        const bd = await admin.storage.from(BUCKET).download(String(job.back_path));
        if (bd.error || !bd.data) return null;
        const bb = new Uint8Array(await bd.data.arrayBuffer());
        const bm = bb.length <= MAX_BYTES ? sniffImage(bb) : null;
        if (!bm) return null;
        images.push({ mime: bm, b64: toBase64(bb) });
        return bb;
      } catch { return null; }
    };
    // Carnet: obligatorio en el antiguo, opcional en el nuevo. Licencia: solo si hace falta (más abajo).
    const backBytes = job.kind === 'identity_card' ? await readBack() : null;
    const cardType = job.kind === 'driver_license' ? 'license'
      : job.kind === 'identity_card' && (job.card_type === 'old' || job.card_type === 'new') ? job.card_type : null;

    const started = Date.now();
    let readerModel = MODEL;
    let cost = 0;
    let inTok = 0;
    let outTok = 0;
    let calls = 0;
    let d: any = null;
    let g = await callGemini(geminiKey, images, cardType, true);
    if (g.status === 400) g = await callGemini(geminiKey, images, cardType, false);
    let geminiError: string | null = null;
    if (g.status === 200) {
      calls = 1;
      const usage = g.body?.usageMetadata ?? {};
      cost = estimateCostUsd(usage, MODEL);
      inTok = Number(usage.promptTokenCount) || 0;
      outTok = (Number(usage.candidatesTokenCount) || 0) + (Number(usage.thoughtsTokenCount) || 0);
      const parsed = parseGeminiResponse(g.body);
      if (parsed.ok) d = parsed.data;
      else geminiError = parsed.error;
    } else {
      calls = g.timedOut ? 1 : 0;
      geminiError = g.timedOut ? 'reader_timeout' : `reader_http_${g.status}`;
    }
    // ¿El carnet tiene la presencia de uno oficial y no se contradice (fechas, textos, reverso)? Dos miradas aparte de la
    // lectura. Si alguna no se puede hacer, cuenta como raro: no se da por bueno.
    let look: { odd: boolean; reasons: string[]; hard?: boolean } | null = null;
    if (job.kind === 'identity_card' && needsLook(d)) {
      const [l, c] = await Promise.all([
        callGemini(geminiKey, images, null, true, { prompt: LOOK_PROMPT, schema: LOOK_SCHEMA }),
        callGemini(geminiKey, images, null, true, { prompt: CHECK_PROMPT, schema: CHECK_SCHEMA }),
      ]);
      for (const x of [l, c]) {
        if (x.status === 200 || x.timedOut) calls += 1;
        if (x.status !== 200) continue;
        const used = x.body?.usageMetadata ?? {};
        cost += estimateCostUsd(used, MODEL);
        inTok += Number(used.promptTokenCount) || 0;
        outTok += (Number(used.candidatesTokenCount) || 0) + (Number(used.thoughtsTokenCount) || 0);
      }
      const seen = l.status === 200 ? parseLook(l.body) : null;
      const copy = c.status === 200 ? parseCopy(c.body) : null;
      look = seen && copy
        ? mergeCheck(seen, checkCard(copy, d, d.number ? normalizeReadNumber(d.number, d.complement, d.country).core : null, { cardType }))
        : { odd: true, reasons: ['sin_comprobar'] };
    }
    // Carnet que Gemini no pudo leer, leyó con dudas o vio raro: se le pide otra vez al conductor; Didit solo en emergencia.
    // Si el carnet se contradice o algo no se ve, no hay nada que consultar: el conductor toma otra foto.
    let odd = false;
    let oddReasons: string[] = [];
    if (look?.hard) ({ odd, reasons: oddReasons } = look);
    else if (job.kind === 'identity_card' && (look?.odd || needsSecondReader(d, job.typed_number ?? null))) {
      // Si la foto no es un carnet no hay nada que consultar.
      const second = d?.is_identity_document === false ? null : await readWithDidit(admin, job, bytes, backBytes, !d || look?.reasons[0] === 'sin_comprobar');
      if (second) {
        readerModel = 'didit-id-verification';
        cost += DIDIT_COST_USD;
        calls += 1;
      }
      ({ d, odd, reasons: oddReasons } = settleLook(d, look, second));
      // Nadie pudo mirar el aspecto (falla técnica): se reintenta, no se culpa al carnet del conductor.
      if (!second && look?.reasons[0] === 'sin_comprobar') return await fail('look_unavailable', calls);
    }
    if (!d) return await fail(geminiError ?? 'bad_model_output', calls);
    if (readerModel === MODEL) {
      // Licencia de Chile sin vencimiento en el frente: se lee otra vez con el reverso y solo se toman las fechas.
      if (cardType === 'license' && d.is_identity_document && d.country === 'CL' && !d.expiry_date && await readBack()) {
        const g2 = await callGemini(geminiKey, images, cardType, true);
        if (g2.status === 200 || g2.timedOut) calls += 1;
        const both = g2.status === 200 ? parseGeminiResponse(g2.body) : null;
        const used = g2.body?.usageMetadata ?? {};
        cost += g2.status === 200 ? estimateCostUsd(used, MODEL) : 0;
        inTok += Number(used.promptTokenCount) || 0;
        outTok += (Number(used.candidatesTokenCount) || 0) + (Number(used.thoughtsTokenCount) || 0);
        if (both?.ok && both.data.is_identity_document && both.data.country === 'CL' && both.data.document_type === 'licencia_conducir') {
          for (const field of ['issue_date', 'expiry_date']) {
            d[field] = both.data[field];
            d.confidence[field] = both.data.confidence[field];
          }
        }
      }
    }
    const latency = Date.now() - started;

    const num = d.is_identity_document && d.number ? normalizeReadNumber(d.number, d.complement, d.country) : null;
    const typedNumber = job.typed_number ?? null;
    const matchesTyped = !d.is_identity_document ? null
      : num ? compareNumber(num, typedNumber, d.country) : (typedNumber ? 'no_coincide' : 'sin_tecleado');
    const nameMatches = d.is_identity_document ? compareName(d.surnames, d.given_names, job.full_name ?? null) : null;
    const hmac = num ? await numberFingerprint(num.core, d.country, pepper) : null;

    // Huellas por palabra del nombre (para comparar carné y licencia sin guardar el nombre). Si falla, sigue sin ellas.
    if (d.is_identity_document) {
      try {
        const hashes = await nameFingerprints(nameTokens(d.surnames, d.given_names), pepper);
        if (hashes.length > 0) await admin.rpc('document_review_set_names_v1', { p_job: job.job_id, p_hashes: hashes });
      } catch { /* la decisión automática pedirá revisión manual */ }
      // Nombre tal como sale en el carné: la aprobación automática lo pone en la cuenta y lo borra de aquí.
      try {
        const shown = displayName(d.given_names, d.surnames);
        if (shown) await admin.rpc('document_review_set_read_name_v1', { p_job: job.job_id, p_name: shown });
      } catch { /* sin nombre no se cambia el de la cuenta */ }
    }

    // Valores leídos para la ficha del panel (solo servidor; la base los vuelve a validar). Si falla, la revisión sigue igual.
    if (d.is_identity_document) {
      try {
        await admin.rpc('document_review_save_read_v1', {
          p_job: job.job_id,
          p_read: {
            document_type: d.document_type,
            number: readNumberDisplay(d.number, d.complement, d.country),
            birth_date: d.birth_date,
            issue_date: d.issue_date,
            expiry_date: d.expiry_date,
          },
        });
      } catch { /* sin datos leídos el panel muestra lo tecleado */ }
    }

    const { data: fin, error } = await admin.rpc('document_review_finish_v1', {
      p_job: job.job_id,
      p_result: {
        is_identity_document: d.is_identity_document,
        country: d.country,
        document_type: d.document_type,
        core: num ? num.core : null,
        number_hmac: hmac,
        rut_valid: num?.rutValid ?? null,
        matches_typed: matchesTyped,
        name_matches: nameMatches,
        expiry: d.is_identity_document ? d.expiry_date : null,
        confidence: d.confidence,
        model: readerModel,
        estimated_cost_usd: cost,
        latency_ms: latency,
        input_tokens: inTok,
        output_tokens: outTok,
        calls_spent: calls,
        look_odd: odd,
        look_reasons: oddReasons,
      },
    });
    if (error || !fin || fin.ok !== true) return await fail('finish_failed', 1);
    return true;
  } catch {
    return await fail('unexpected_error');
  }
}

// Pide la decisión automática (solo servidor a servidor, con la llave de servicio). No espera ni falla:
// si la función no responde, el panel («Leer pendientes ahora») la vuelve a pedir.
function kickAutoApproval(url: string, service: string, drivers: string[], batch: boolean) {
  const targets = [...new Set(drivers.filter((d) => UUID.test(d)))].slice(0, 5);
  if (targets.length === 0 && !batch) return;
  const call = (payload: Record<string, unknown>) =>
    fetch(`${url}/functions/v1/driver-auto-approval-run`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${service}` },
      body: JSON.stringify(payload),
    }).then((r) => r.body?.cancel()).catch(() => {});
  const work = (async () => {
    for (const d of targets) await call({ driver_id: d });
    if (batch) await call({ batch: true });
  })();
  try { (globalThis as any).EdgeRuntime?.waitUntil(work); } catch { /* sin waitUntil: sigue en segundo plano */ }
}

// Comparación en tiempo constante (no se registra nunca ninguna llave).
function sameSecret(a: string, b: string): boolean {
  const x = new TextEncoder().encode(a);
  const y = new TextEncoder().encode(b);
  let d = x.length ^ y.length;
  for (let i = 0; i < Math.max(x.length, y.length); i++) d |= (x[i] ?? 0) ^ (y[i] ?? 0);
  return d === 0;
}

Deno.serve(async (request) => {
  if (request.method === 'OPTIONS') return new Response('ok', { headers: cors });
  if (request.method !== 'POST') return json({ ok: false, error: 'method_not_allowed' }, 405);

  const url = Deno.env.get('SUPABASE_URL');
  const anon = Deno.env.get('SUPABASE_ANON_KEY');
  const service = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
  if (!url || !anon || !service) return json({ ok: false, error: 'not_configured' }, 503);

  // Quién llama: (a) el trabajo programado de la base (secreto propio de Vault, sin JWT); (b) la llave de servicio
  // (comparación exacta); (c) un conductor o un administrador con sesión. Cualquier otra cosa: 401.
  const bearer = (request.headers.get('authorization') ?? '').replace(/^Bearer\s+/i, '').trim();
  const isJwt = bearer.split('.').length === 3;
  let trusted = false;
  if (bearer.length > 0 && sameSecret(bearer, service)) {
    trusted = true;
  } else if (bearer.length > 0 && !isJwt) {
    const { data: ok } = await createClient(url, service).rpc('document_review_cron_token_ok_v1', { p_token: bearer });
    if (ok !== true) return json({ ok: false, error: 'unauthorized' }, 401);
    trusted = true;
  }

  let userId: string | null = null;
  let userClient: any = null;
  if (!trusted) {
    userClient = createClient(url, anon, {
      global: { headers: { Authorization: request.headers.get('authorization') ?? '' } },
    });
    const { data: auth } = await userClient.auth.getUser();
    userId = auth?.user?.id ?? null;
    if (!userId) return json({ ok: false, error: 'unauthorized' }, 401);
  }

  let body: any = null;
  try { body = await request.json(); } catch { body = null; }
  // Cambio de nombre de un conductor: si coincide con la lectura de su carnet se aprueba solo; si no, o si
  // algo falla, la solicitud queda para el administrador. El nombre sale de la solicitud guardada, no del cliente.
  if (!trusted && typeof body?.name_change === 'string') {
    if (!UUID.test(body.name_change)) return json({ ok: false, error: 'bad_request' }, 400);
    const db = createClient(url, service);
    const args = { p_request: body.name_change, p_driver: userId };
    const { data: name } = await db.rpc('driver_name_change_candidate_v1', args);
    if (typeof name !== 'string') return json({ ok: true, approved: false });
    const hashes = await nameFingerprints(nameTokens(name, ''), Deno.env.get('DOCUMENT_HASH_PEPPER') ?? '');
    if (hashes.length === 0) return json({ ok: true, approved: false });
    const { data: approved } = await db.rpc('driver_name_change_auto_v1', { ...args, p_hashes: hashes });
    return json({ ok: true, approved: approved === true });
  }

  const wantsAdmin = trusted || body?.drain === true || (body?.driver_id && body.driver_id !== userId);

  let claimDriver: string | null = userId;
  let limit = 2;
  if (trusted) {
    claimDriver = null; // el disparo automático toma los trabajos pendientes (los topes los aplica la base)
    limit = 1; // de a uno por llamada: cada lectura puede tardar ~1 min y la CPU de la función es limitada
  } else if (wantsAdmin) {
    const { data: ok } = await userClient.rpc('document_review_admin_ok_v1', { p_write: true });
    if (ok !== true) return json({ ok: false, error: 'not_allowed' }, 403);
    const requested = body?.driver_id ?? null;
    if (requested !== null && (typeof requested !== 'string' || !UUID.test(requested))) {
      return json({ ok: false, error: 'bad_request' }, 400);
    }
    claimDriver = requested ? String(requested).toLowerCase() : null;
    limit = 1; // de a uno por llamada: el panel repite y controla el gasto
  }

  const geminiKey = Deno.env.get('GEMINI_API_KEY');
  if (!geminiKey) {
    kickAutoApproval(url, service, claimDriver ? [claimDriver] : [], wantsAdmin);
    return json({ ok: true, processed: 0, note: 'not_configured' });
  }
  const pepper = Deno.env.get('DOCUMENT_HASH_PEPPER') ?? '';

  const admin = createClient(url, service);
  const { data: claimed, error } = await admin.rpc('document_review_claim_v1', {
    p_driver: claimDriver, p_limit: limit,
  });
  if (error || !claimed) {
    kickAutoApproval(url, service, claimDriver ? [claimDriver] : [], wantsAdmin);
    return json({ ok: true, processed: 0 });
  }
  const jobs: any[] = Array.isArray(claimed.jobs) ? claimed.jobs : [];
  let done = 0;
  for (const job of jobs) {
    if (await processJob(admin, job, geminiKey, pepper)) done++;
  }
  // Decisión automática (apagada por defecto): conductores tocados, el propio y, si es el panel, los pendientes.
  kickAutoApproval(url, service, [...jobs.map((j) => String(j.driver_id ?? '')), ...(claimDriver ? [claimDriver] : [])], wantsAdmin);
  // Solo conteos: nunca datos del documento.
  return json({ ok: true, processed: jobs.length, read: done, capped: claimed.capped === true });
});
