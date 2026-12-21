import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

// Inicia la verificación de identidad (documento + selfie) con Socure RiskOS DocV
// (verify_jwt = true: se despliega CON verificación de JWT). Usa al usuario autenticado.
// Secretos de Edge Function: SOCURE_API_KEY, SOCURE_WORKFLOW_NAME, SOCURE_BASE_URL (opcional,
// por defecto el sandbox). El resultado llega por `socure-docv-webhook`.
// Interruptor por alcance `socure_docv_enabled`: apagado = 403 sin llamar a Socure.
// No se guarda ninguna foto ni dato del documento: solo ids y decisión.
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

const DEFAULT_BASE_URL = 'https://riskos.sandbox.socure.com';
const DEFAULT_REDIRECT = 'https://expressviajes.online/';
const PENDING_REUSE_MS = 30 * 60 * 1000;
const MAX_PER_DAY = 5;
const DAY_MS = 24 * 60 * 60 * 1000;
const APP_SCHEME = 'com.express.usuario1:';

// Solo el dominio de Express (https) o el esquema de la app.
export function isAllowedRedirect(raw: unknown): boolean {
  try {
    const u = new URL(String(raw ?? ''));
    if (u.protocol === APP_SCHEME) return true;
    return u.protocol === 'https:' &&
      (u.hostname === 'expressviajes.online' || u.hostname.endsWith('.expressviajes.online'));
  } catch {
    return false;
  }
}

// Países permitidos para el carnet. Si el usuario elige uno válido manda sobre la zona.
export const ALLOWED_DOCUMENT_COUNTRIES = ['BO', 'CL', 'PE', 'AR'];

export function pickCountry(requested: unknown, zoneCountry: string | undefined): string | undefined {
  if (requested === undefined || requested === null || requested === '') return zoneCountry;
  const code = String(requested).toUpperCase();
  return ALLOWED_DOCUMENT_COUNTRIES.includes(code) ? code : zoneCountry;
}

function toE164(raw: unknown): string | undefined {
  const digits = String(raw ?? '').replace(/[\s().-]/g, '').replace(/^\+/, '');
  return /^[1-9][0-9]{7,14}$/.test(digits) ? `+${digits}` : undefined;
}

// Busca la URL de captura alojada en data_enrichments[].response.data.
export function extractCaptureUrl(evaluation: any): string | null {
  const list = Array.isArray(evaluation?.data_enrichments) ? evaluation.data_enrichments : [];
  for (const item of list) {
    const data = item?.response?.data;
    if (typeof data?.url === 'string' && data.url.startsWith('https://')) return data.url;
    if (typeof data?.docvTransactionToken === 'string' && data.docvTransactionToken) {
      return `https://verify.socure.com/#/dv/${encodeURIComponent(data.docvTransactionToken)}`;
    }
  }
  return null;
}

Deno.serve(async (request) => {
  if (request.method === 'OPTIONS') return new Response('ok', { headers: cors });
  if (request.method !== 'POST') return json({ ok: false, error: 'method_not_allowed' }, 405);

  const url = Deno.env.get('SUPABASE_URL');
  const anon = Deno.env.get('SUPABASE_ANON_KEY');
  const service = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
  const apiKey = Deno.env.get('SOCURE_API_KEY');
  const workflow = Deno.env.get('SOCURE_WORKFLOW_NAME');
  if (!url || !anon || !service || !apiKey || !workflow) {
    return json({ ok: false, error: 'not_configured' }, 503);
  }
  const baseUrl = (Deno.env.get('SOCURE_BASE_URL') ?? DEFAULT_BASE_URL).replace(/\/+$/, '');

  const authHeader = request.headers.get('authorization') ?? '';
  const userClient = createClient(url, anon, { global: { headers: { Authorization: authHeader } } });
  const { data: auth } = await userClient.auth.getUser();
  const authUser = auth?.user;
  const userId = authUser?.id;
  if (!userId) return json({ ok: false, error: 'unauthorized' }, 401);

  let body: { redirect_url?: string; document_country?: string } = {};
  try { body = await request.json(); } catch { body = {}; }
  let redirectUrl = DEFAULT_REDIRECT;
  if (body.redirect_url !== undefined && body.redirect_url !== null && body.redirect_url !== '') {
    if (!isAllowedRedirect(body.redirect_url)) {
      return json({ ok: false, error: 'invalid_redirect' }, 400);
    }
    redirectUrl = String(body.redirect_url);
  }

  let requestedCountry: string | undefined;
  if (body.document_country !== undefined && body.document_country !== null && body.document_country !== '') {
    const code = String(body.document_country).toUpperCase();
    if (!ALLOWED_DOCUMENT_COUNTRIES.includes(code)) {
      return json({ ok: false, error: 'invalid_country' }, 400);
    }
    requestedCountry = code;
  }

  const admin = createClient(url, service);

  const { data: enabled } = await admin.rpc('feature_switch_enabled_v1', {
    p_key: 'socure_docv_enabled',
    p_user: userId,
  });
  if (enabled !== true) return json({ ok: false, error: 'feature_off' }, 403);

  // Idempotencia: una verificación pendiente reciente se devuelve tal cual
  // (salvo que el usuario haya elegido un país del carnet: entonces se crea una nueva).
  const { data: pending } = requestedCountry ? { data: null } : await admin
    .from('socure_docv_checks')
    .select('eval_id, capture_url, created_at')
    .eq('user_id', userId)
    .eq('status', 'pending')
    .not('capture_url', 'is', null)
    .gte('created_at', new Date(Date.now() - PENDING_REUSE_MS).toISOString())
    .order('created_at', { ascending: false })
    .limit(1)
    .maybeSingle();
  if (pending?.capture_url) {
    return json({ ok: true, capture_url: pending.capture_url, eval_id: pending.eval_id, reused: true });
  }

  const { count: today } = await admin
    .from('socure_docv_checks')
    .select('id', { count: 'exact', head: true })
    .eq('user_id', userId)
    .gte('created_at', new Date(Date.now() - DAY_MS).toISOString());
  if ((today ?? 0) >= MAX_PER_DAY) return json({ ok: false, error: 'too_many' }, 429);

  const { data: profile } = await admin
    .from('users')
    .select('full_name, phone, last_zone_id')
    .eq('id', userId)
    .maybeSingle();
  const { data: driver } = await admin
    .from('driver_profiles')
    .select('id')
    .eq('id', userId)
    .maybeSingle();
  const role = driver ? 'driver' : 'passenger';

  let country: string | undefined;
  if (profile?.last_zone_id) {
    const { data: zone } = await admin
      .from('service_zones')
      .select('country_code')
      .eq('id', profile.last_zone_id)
      .maybeSingle();
    country = zone?.country_code ? String(zone.country_code).toUpperCase() : undefined;
  }
  country = pickCountry(requestedCountry, country);

  const parts = String(profile?.full_name ?? '').trim().split(/\s+/).filter(Boolean);
  const givenName = parts.length > 1 ? parts.slice(0, Math.ceil(parts.length / 2)).join(' ') : parts[0];
  const familyName = parts.length > 1 ? parts.slice(Math.ceil(parts.length / 2)).join(' ') : undefined;
  const individual: Record<string, unknown> = {
    id: userId,
    ...(givenName ? { given_name: givenName } : {}),
    ...(familyName ? { family_name: familyName } : {}),
    ...(toE164(profile?.phone) ? { phone_number: toE164(profile?.phone) } : {}),
    ...(authUser?.email ? { email: authUser.email } : {}),
    ...(country ? { address: { country } } : {}),
    docv: {
      config: {
        language: 'es',
        redirect: { url: redirectUrl, method: 'GET' },
      },
    },
  };

  let evaluation: any;
  try {
    const res = await fetch(`${baseUrl}/api/evaluation`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${apiKey}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({
        id: crypto.randomUUID(),
        timestamp: new Date().toISOString(),
        workflow,
        data: { individual },
      }),
    });
    if (!res.ok) {
      console.error('socure start failed', res.status, (await res.text()).slice(0, 200));
      return json({ ok: false, error: 'provider_error' }, 502);
    }
    evaluation = await res.json();
  } catch (e) {
    console.error('socure start request error', e instanceof Error ? e.message : 'unknown');
    return json({ ok: false, error: 'provider_error' }, 502);
  }

  const evalId = typeof evaluation?.eval_id === 'string' ? evaluation.eval_id : '';
  const captureUrl = extractCaptureUrl(evaluation);
  if (!evalId || !captureUrl) {
    console.error('socure start: respuesta sin eval_id o URL de captura', evaluation?.decision, evaluation?.eval_status);
    return json({ ok: false, error: 'provider_error' }, 502);
  }

  const { error: insertError } = await admin.from('socure_docv_checks').insert({
    user_id: userId,
    role,
    eval_id: evalId,
    status: 'pending',
    capture_url: captureUrl,
  });
  if (insertError) {
    console.error('socure start save failed', insertError.message);
    return json({ ok: false, error: 'save_failed' }, 500);
  }
  return json({ ok: true, capture_url: captureUrl, eval_id: evalId });
});
