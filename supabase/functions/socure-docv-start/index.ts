import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';
import { extractCaptureUrl, socureConfig } from '../_shared/socure.mjs';

// Inicia la verificación (carnet + selfie) de un conductor de Chile con Socure RiskOS DocV.
// Se despliega CON verificación de JWT. El entorno (sandbox o producción) lo decide la cuenta
// (`socure_docv_env_v1`: las de `socure_docv_production_testers` prueban con Producción).
// Secretos: SOCURE_API_KEY[_PROD], SOCURE_WORKFLOW_NAME[_PROD]. El resultado llega por `socure-docv-webhook`.
// La base decide quién puede (`socure_docv_reserve_v1`: interruptor `socure_docv_enabled`, Chile, solo
// conductores en registro, límite diario y tope del crédito). Aquí no se guarda ninguna foto ni dato del documento.
const cors = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, apikey, content-type, x-client-info',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};
const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors, 'Content-Type': 'application/json' } });

// Avisa a Express (Socure va dentro de un marco) y, si se abrió aparte, pide volver.
const REDIRECT = 'https://expressviajes.online/socure-listo.html';
const PENDING_REUSE_MS = 30 * 60 * 1000;
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

function toE164(raw: unknown): string | undefined {
  const digits = String(raw ?? '').replace(/[\s().-]/g, '').replace(/^\+/, '');
  return /^[1-9][0-9]{7,14}$/.test(digits) ? `+${digits}` : undefined;
}

Deno.serve(async (request) => {
  if (request.method === 'OPTIONS') return new Response('ok', { headers: cors });
  if (request.method !== 'POST') return json({ ok: false, error: 'method_not_allowed' }, 405);

  const url = Deno.env.get('SUPABASE_URL');
  const anon = Deno.env.get('SUPABASE_ANON_KEY');
  const service = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
  if (!url || !anon || !service) return json({ ok: false, error: 'not_configured' }, 503);

  const authHeader = request.headers.get('authorization') ?? '';
  const userClient = createClient(url, anon, { global: { headers: { Authorization: authHeader } } });
  const { data: auth } = await userClient.auth.getUser();
  const authUser = auth?.user;
  const userId = authUser?.id;
  if (!userId) return json({ ok: false, error: 'unauthorized' }, 401);

  let body: { zone_id?: unknown } = {};
  try { body = await request.json(); } catch { body = {}; }
  const zone = typeof body?.zone_id === 'string' && UUID.test(body.zone_id) ? body.zone_id : null;

  const admin = createClient(url, service);
  const { data: denied, error: accessError } = await admin.rpc('socure_docv_access_v1', { p_user: userId, p_zone: zone });
  if (accessError || denied) return json({ ok: false, error: denied ?? 'feature_off' }, 403);
  const { data: environment } = await admin.rpc('socure_docv_env_v1', { p_user: userId });
  const config = socureConfig(String(environment), (name: string) => Deno.env.get(name));
  if (!config) return json({ ok: false, error: 'not_configured' }, 503);

  // Una verificación pendiente reciente del mismo entorno se devuelve tal cual.
  const { data: pending } = await admin
    .from('socure_docv_checks')
    .select('capture_url')
    .eq('user_id', userId)
    .eq('environment', environment)
    .eq('status', 'pending')
    .not('capture_url', 'is', null)
    .gte('created_at', new Date(Date.now() - PENDING_REUSE_MS).toISOString())
    .order('created_at', { ascending: false })
    .limit(1)
    .maybeSingle();
  if (pending?.capture_url) return json({ ok: true, capture_url: pending.capture_url, reused: true });

  const { data: profile } = await admin.from('users').select('full_name, phone').eq('id', userId).maybeSingle();

  const { data: slot, error: reserveError } = await admin.rpc('socure_docv_reserve_v1', { p_user: userId, p_zone: zone });
  if (reserveError || slot?.ok !== true) {
    const code = slot?.error ?? 'provider_error';
    return json({ ok: false, error: code }, code === 'too_many' || code === 'monthly_cap' ? 429 : 403);
  }
  const update = (patch: Record<string, unknown>) =>
    admin.from('socure_docv_checks').update({ updated_at: new Date().toISOString(), ...patch }).eq('id', slot.check_id);
  const fail = async () => {
    await update({ status: 'error' });
    return json({ ok: false, error: 'provider_error' }, 502);
  };

  const parts = String(profile?.full_name ?? '').trim().split(/\s+/).filter(Boolean);
  const half = Math.ceil(parts.length / 2);
  const givenName = parts.length > 1 ? parts.slice(0, half).join(' ') : parts[0];
  const familyName = parts.length > 1 ? parts.slice(half).join(' ') : undefined;
  const phone = toE164(profile?.phone);
  const individual: Record<string, unknown> = {
    id: userId,
    ...(givenName ? { given_name: givenName } : {}),
    ...(familyName ? { family_name: familyName } : {}),
    ...(phone ? { phone_number: phone } : {}),
    ...(authUser?.email ? { email: authUser.email } : {}),
    address: { country: 'CL' },
    docv: { config: { language: 'es', redirect: { url: REDIRECT, method: 'GET' } } },
  };

  let evaluation: any;
  try {
    const res = await fetch(`${config.baseUrl}/api/evaluation`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${config.apiKey}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({
        id: slot.check_id,
        timestamp: new Date().toISOString(),
        workflow: config.workflow,
        data: { individual },
      }),
    });
    if (!res.ok) {
      console.error('socure start failed', environment, res.status);
      return await fail();
    }
    evaluation = await res.json();
  } catch (e) {
    console.error('socure start request error', e instanceof Error ? e.name : 'unknown');
    return await fail();
  }

  const evalId = typeof evaluation?.eval_id === 'string' ? evaluation.eval_id : '';
  const captureUrl = extractCaptureUrl(evaluation);
  if (!evalId || !captureUrl) {
    console.error('socure start: respuesta sin eval_id o URL de captura', evaluation?.eval_status);
    return await fail();
  }
  const { error: saveError } = await update({ eval_id: evalId, capture_url: captureUrl });
  if (saveError) {
    console.error('socure start save failed', saveError.message);
    return json({ ok: false, error: 'save_failed' }, 500);
  }
  return json({ ok: true, capture_url: captureUrl });
});
