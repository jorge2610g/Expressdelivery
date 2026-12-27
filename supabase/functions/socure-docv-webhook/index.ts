import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';
import { unzipSync } from 'https://esm.sh/fflate@0.8.2';
import {
  nameFingerprints, nameTokens, normalizeReadNumber, numberFingerprint, parseGeminiResponse, PROMPT, RESPONSE_SCHEMA, validateRut,
} from '../document-review-run/document_logic.mjs';
import { MAX_BYTES, sniffImage, toBase64 } from '../document-review-run/reader_images.ts';
import { photoMessage } from '../_shared/photo_quality.mjs';
import { readPhoto } from '../_shared/photo_quality_reader.ts';
import {
  findRut, MAX_ZIP_BYTES, PHOTO_SLOTS, pickPhotos, pickRut, readEvaluation, rutFromReading, socureConfig, wantedPhoto, webhookEnvironments,
} from '../_shared/socure.mjs';

// Webhook de Socure RiskOS para sandbox y producción (se despliega con --no-verify-jwt; la autenticación
// es «Bearer Auth» o `?token=`, igual a SOCURE_WEBHOOK_TOKEN o SOCURE_WEBHOOK_TOKEN_PROD).
// El token dice el entorno y solo puede tocar verificaciones creadas en ese entorno. No confía en la
// notificación: vuelve a consultar GET /api/evaluation/{eval_id} con la clave de ese entorno.
// También acepta la clave interna de la base (Vault) para volver a consultar una verificación.
// En la verificación no quedan nombres ni números: huellas HMAC (DOCUMENT_HASH_PEPPER), vencimiento y decisión. Las fotos (frente,
// reverso y selfie) van a la carpeta privada del conductor: Luxand compara su cara con la del carnet y así no las
// sube otra vez. Necesita el paso «Socure Image Request» en el flujo de Socure; sin él, el conductor las sube a mano.
// Socure entrega el número de serie del carnet chileno, no el RUT: el RUT lo lee Gemini en las fotos ya aprobadas.
// Aprobado y con todo, el carnet queda guardado con su RUT (`socure_docv_finish_v1`): el conductor no llena nada.
const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { 'Content-Type': 'application/json' } });

const PHOTOS_TIMEOUT_MS = 20000;

// Rutas guardadas, o null si Socure no entrega las tres fotos. Nunca impide guardar el resultado.
async function savePhotos(admin: any, config: any, evalId: string, row: any): Promise<Record<string, string> | null> {
  const ctrl = new AbortController();
  const timer = setTimeout(() => ctrl.abort(), PHOTOS_TIMEOUT_MS);
  try {
    const res = await fetch(`${config.baseUrl}/api/evaluation/${encodeURIComponent(evalId)}/documents`, {
      headers: { Authorization: `Bearer ${config.apiKey}` },
      signal: ctrl.signal,
    });
    if (!res.ok || Number(res.headers.get('content-length') ?? 0) > MAX_ZIP_BYTES) {
      console.error('socure photos unavailable', row.environment, res.status);
      await res.body?.cancel();
      return null;
    }
    const zip = new Uint8Array(await res.arrayBuffer());
    if (zip.length > MAX_ZIP_BYTES) return null;
    const photos: any = pickPhotos(unzipSync(zip, { filter: wantedPhoto }));
    if (!photos) {
      console.error('socure photos incomplete', row.environment);
      return null;
    }
    const paths: Record<string, string> = {};
    for (const slot of PHOTO_SLOTS) {
      const { bytes, type } = photos[slot];
      const path = `${row.user_id}/documents/socure-${row.id}/${slot}.${type === 'image/png' ? 'png' : 'jpg'}`;
      const { error } = await admin.storage.from('driver-onboarding').upload(path, bytes, { contentType: type, upsert: true });
      if (error) {
        console.error('socure photo save failed', slot);
        return null;
      }
      paths[`photo_${slot}_path`] = path;
    }
    return paths;
  } catch (e) {
    console.error('socure photos error', e instanceof Error ? e.name : 'unknown');
    return null;
  } finally {
    clearTimeout(timer);
  }
}

// RUT del frente y el reverso ya guardados, o null (entonces lo escribe el conductor). Nunca lanza.
async function readRut(admin: any, paths: (string | null)[], socureName: string | null): Promise<string | null> {
  const key = Deno.env.get('GEMINI_API_KEY');
  if (!key || !socureName) return null;
  const ctrl = new AbortController();
  const timer = setTimeout(() => ctrl.abort(), PHOTOS_TIMEOUT_MS);
  try {
    const images = [];
    for (const path of paths) {
      const { data } = path ? await admin.storage.from('driver-onboarding').download(path) : { data: null };
      if (!data) return null;
      const bytes = new Uint8Array(await data.arrayBuffer());
      const mime = bytes.length <= MAX_BYTES ? sniffImage(bytes) : null;
      if (!mime) {
        console.error('socure rut photo not readable', bytes.length);
        return null;
      }
      images.push({ inlineData: { mimeType: mime, data: toBase64(bytes) } });
    }
    const model = Deno.env.get('GEMINI_DOCUMENT_MODEL') || 'gemini-3.1-flash-lite';
    const res = await fetch(`https://generativelanguage.googleapis.com/v1beta/models/${model}:generateContent`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', 'x-goog-api-key': key },
      body: JSON.stringify({
        contents: [{ role: 'user', parts: [{
          text: `${PROMPT}\nRecibes frente y reverso de la misma cédula de Chile. document_number es el RUN, nunca el «NÚMERO DOCUMENTO».`,
        }, ...images] }],
        generationConfig: { temperature: 0, responseMimeType: 'application/json', responseSchema: RESPONSE_SCHEMA, maxOutputTokens: 1500 },
      }),
      signal: ctrl.signal,
    });
    if (!res.ok) {
      console.error('socure rut reader failed', res.status);
      await res.body?.cancel();
      return null;
    }
    return rutFromReading(parseGeminiResponse(await res.json()), socureName, validateRut);
  } catch (e) {
    console.error('socure rut reader error', e instanceof Error ? e.name : 'unknown');
    return null;
  } finally {
    clearTimeout(timer);
  }
}

// La selfie de Socure queda como foto de perfil si está bien sacada; si no, se pide solo esa foto. Nunca lanza.
async function useSelfie(admin: any, row: any, path: string) {
  try {
    const { data: begin } = await admin.rpc('driver_photo_check_begin_v1', { p_user: row.user_id, p_path: path });
    if (begin?.run !== true) return;
    const seen = await readPhoto(admin, path);
    await admin.rpc('driver_photo_check_save_v1', { p_user: row.user_id, p_path: path, p_status: seen.status, p_reasons: seen.reasons });
    if (seen.status === 'error') return;
    let copy: string | null = null;
    if (seen.status === 'accepted') {
      copy = `${row.user_id}/profile/profile-${Date.now()}.${path.split('.').pop()}`;
      const { error } = await admin.storage.from('driver-onboarding').copy(path, copy);
      if (error) return;
    }
    const { error } = await admin.rpc('socure_selfie_profile_v1', {
      p_check: row.id, p_profile_path: copy, p_reason: copy ? null : photoMessage(seen.reasons),
    });
    if (error) console.error('socure selfie profile failed', error.code);
  } catch (e) {
    console.error('socure selfie error', e instanceof Error ? e.name : 'unknown');
  }
}

Deno.serve(async (request) => {
  if (request.method !== 'POST') return json({ ok: false, error: 'method_not_allowed' }, 405);

  const env = (name: string) => Deno.env.get(name);
  const bearer = (request.headers.get('authorization') ?? '').replace(/^Bearer\s+/i, '').trim();
  const queryToken = (new URL(request.url).searchParams.get('token') ?? '').trim();
  let allowed: string[] = webhookEnvironments([bearer, queryToken], env);
  const url = Deno.env.get('SUPABASE_URL');
  const service = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
  if (allowed.length === 0 && bearer.length >= 32 && url && service) {
    const { data: internal } = await createClient(url, service).rpc('document_review_cron_token_ok_v1', { p_token: bearer });
    if (internal === true) allowed = ['preview', 'production'];
  }
  if (allowed.length === 0) return json({ ok: false, error: 'unauthorized' }, 401);
  if (!url || !service) return json({ ok: false, error: 'not_configured' }, 503);

  let payload: any = {};
  try { payload = await request.json(); } catch { return json({ ok: true, ignored: 'bad_json' }); }
  const event = payload?.event_type ?? payload?.eventName ?? payload?.event;
  if (event !== undefined && event !== 'evaluation_completed') return json({ ok: true, ignored: 'event' });
  const evalId = payload?.data?.eval_id ?? payload?.eval_id;
  if (typeof evalId !== 'string' || !/^[A-Za-z0-9-]{8,80}$/.test(evalId)) {
    return json({ ok: true, ignored: 'no_eval_id' });
  }

  const admin = createClient(url, service);
  const { data: row } = await admin
    .from('socure_docv_checks')
    .select('id, user_id, environment, photo_front_path, photo_back_path')
    .eq('eval_id', evalId)
    .maybeSingle();
  // Si los dos tokens son iguales, decide el entorno guardado de la evaluación.
  if (!row || !allowed.includes(row.environment)) return json({ ok: true, ignored: 'unknown_eval' });
  const config = socureConfig(row.environment, env);
  if (!config) return json({ ok: false, error: 'not_configured' }, 503);

  let evaluation: any;
  try {
    const res = await fetch(`${config.baseUrl}/api/evaluation/${encodeURIComponent(evalId)}`, {
      headers: { Authorization: `Bearer ${config.apiKey}`, Accept: 'application/json' },
    });
    if (!res.ok) {
      console.error('socure webhook fetch failed', row.environment, res.status);
      return json({ ok: false, error: 'fetch_failed' }, 503); // Socure reintenta
    }
    evaluation = await res.json();
  } catch (e) {
    console.error('socure webhook fetch error', e instanceof Error ? e.name : 'unknown');
    return json({ ok: false, error: 'fetch_failed' }, 503);
  }
  if (evaluation?.eval_id !== evalId || evaluation?.eval_status !== 'evaluation_completed') {
    return json({ ok: true, ignored: 'not_completed' });
  }

  const { data: user } = await admin.from('users').select('full_name').eq('id', row.user_id).maybeSingle();
  const stamp = new Date().toISOString();
  const result = readEvaluation(evaluation, {
    environment: row.environment,
    accountName: user?.full_name,
    today: stamp.slice(0, 10),
  });
  const pepper = Deno.env.get('DOCUMENT_HASH_PEPPER') ?? '';
  // Antes de guardar el resultado: cuando la app lo vea, las fotos ya están.
  const photos = result.status === 'error' || row.photo_front_path ? null : await savePhotos(admin, config, evalId, row);
  const found = findRut(result.data, validateRut) ?? (result.status !== 'accepted' ? null : await readRut(admin,
    [photos?.photo_front_path ?? row.photo_front_path, photos?.photo_back_path ?? row.photo_back_path], result.name));
  if (!found && result.status === 'accepted') console.error('socure rut not found');
  const rut = found ?? pickRut(result.numbers, validateRut);
  const number = rut ? normalizeReadNumber(rut, null, 'CL') : null;
  // Antes de guardar el carnet, para que la verificación automática ya use la foto correcta.
  if (result.status === 'accepted' && photos) await useSelfie(admin, row, photos.photo_selfie_path);
  const { data: saved, error } = await admin.rpc('socure_docv_finish_v1', {
    p_check: row.id,
    p_rut: found,
    p_result: {
      status: result.status,
      review_reason: result.reason,
      decision: typeof evaluation?.decision === 'string' ? evaluation.decision : null,
      number_hmac: number?.core ? await numberFingerprint(number.core, 'CL', pepper) : null,
      name_token_hashes: result.name ? await nameFingerprints(nameTokens(result.name, ''), pepper) : null,
      document_expires_on: result.expiresOn,
      ...(photos ?? {}),
    },
  });
  if (error) {
    console.error('socure webhook save failed', error.message);
    return json({ ok: false, error: 'save_failed' }, 503);
  }
  // La aprobación automática vuelve a mirar el caso (si los documentos ya están enviados).
  try {
    const res = await fetch(`${url}/functions/v1/driver-auto-approval-run`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${service}` },
      body: JSON.stringify({ driver_id: row.user_id }),
    });
    await res.body?.cancel();
  } catch { /* el siguiente envío de documentos la vuelve a pedir */ }
  return json({ ok: true, rut: !!found, saved: saved === true });
});
