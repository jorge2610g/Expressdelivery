import { createClient } from 'npm:@supabase/supabase-js@2';
import { validateAccount } from '../_shared/merchant_mp.ts';
import { MP_REDIRECT_URI, requestTokens, stateHash } from '../_shared/merchant_mp_oauth.ts';

// Regreso de la autorización de Mercado Pago y renovación diaria (verify_jwt = false).
//  * {code, state}: lo manda la página /mercadopago/callback. No hay sesión: la prueba es `state`,
//    de un solo uso, creado para un dueño o encargado de ese local.
//  * {action: 'refresh'}: solo la base, con x-express-push-secret.
// Nunca devuelve ni registra las claves.

const corsHeaders = {
  'Access-Control-Allow-Origin': 'https://expressviajes.online',
  'Access-Control-Allow-Headers': 'content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};

const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), {
    status,
    headers: {...corsHeaders, 'Content-Type': 'application/json', 'Cache-Control': 'no-store'},
  });

function serviceKey() {
  const legacy = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
  if (legacy) return legacy;
  const parsed = JSON.parse(Deno.env.get('SUPABASE_SECRET_KEYS') || '{}');
  if (!parsed.default) throw new Error('No hay clave de servicio');
  return parsed.default;
}

function timingSafeEqual(a: string, b: string) {
  const left = new TextEncoder().encode(a);
  const right = new TextEncoder().encode(b);
  let diff = left.length ^ right.length;
  const length = Math.max(left.length, right.length);
  for (let i = 0; i < length; i++) diff |= (left[i] ?? 0) ^ (right[i] ?? 0);
  return diff === 0;
}

Deno.serve(async (req: Request) => {
  if (req.method === 'OPTIONS') return new Response('ok', {headers: corsHeaders});
  if (req.method !== 'POST') return json({error: 'Método no permitido'}, 405);
  try {
    const app = {
      clientId: Deno.env.get('MP_MARKETPLACE_CLIENT_ID') || '',
      clientSecret: Deno.env.get('MP_MARKETPLACE_CLIENT_SECRET') || '',
    };
    if (!app.clientId || !app.clientSecret) return json({error: 'La conexión todavía no está lista'}, 503);
    const admin = createClient(Deno.env.get('SUPABASE_URL')!, serviceKey(), {
      auth: {persistSession: false, autoRefreshToken: false},
    });
    const body = await req.json().catch(() => ({}));

    if (body.action === 'refresh') {
      const supplied = req.headers.get('x-express-push-secret') ?? '';
      const {data: config} = await admin.from('push_server_config').select('webhook_secret').eq('id', true).single();
      if (!config?.webhook_secret || !timingSafeEqual(supplied, String(config.webhook_secret))) {
        return json({error: 'No autorizado'}, 401);
      }
      const {data: ids, error} = await admin.rpc('service_marketplace_merchant_mp_expiring');
      if (error) throw error;
      let refreshed = 0;
      let failed = 0;
      for (const merchantId of (ids ?? []) as string[]) {
        const {data: cfg} = await admin.rpc('service_marketplace_merchant_mp_get', {p_merchant_id: merchantId});
        const tokens = cfg?.refresh_token
          ? await requestTokens(app, {grant_type: 'refresh_token', refresh_token: String(cfg.refresh_token)})
          : null;
        if (!tokens) { failed++; continue; }
        const {error: saveError} = await admin.rpc('service_marketplace_merchant_mp_save_oauth', {
          p_merchant_id: merchantId,
          p_access_token: tokens.accessToken,
          p_refresh_token: tokens.refreshToken,
          p_expires_in: tokens.expiresIn,
          p_mp_user_id: cfg.mp_user_id,
          p_site_id: cfg.site_id,
          p_nickname: cfg.nickname,
          p_updated_by: null,
        });
        if (saveError) failed++; else refreshed++;
      }
      return json({ok: true, refreshed, failed});
    }

    const code = String(body.code || '');
    const state = String(body.state || '');
    if (!/^[0-9a-f]{64}$/.test(state) || code.length < 5 || code.length > 500) {
      return json({error: 'El enlace no es válido. Empieza de nuevo desde Pagos.'}, 400);
    }
    const {data: pending, error: stateError} = await admin.rpc('service_marketplace_merchant_mp_state_consume', {
      p_state_hash: await stateHash(state),
    });
    if (stateError) throw stateError;
    if (!pending?.merchant_id) {
      return json({error: 'El enlace venció o ya se usó. Empieza de nuevo desde Pagos.'}, 400);
    }

    const tokens = await requestTokens(app,
      {grant_type: 'authorization_code', code, redirect_uri: MP_REDIRECT_URI});
    if (!tokens) return json({error: 'Mercado Pago no entregó la autorización. Intenta de nuevo.'}, 502);

    const res = await fetch('https://api.mercadopago.com/users/me', {
      headers: {Authorization: 'Bearer ' + tokens.accessToken, Accept: 'application/json'},
    });
    if (!res.ok) return json({error: 'No pudimos leer la cuenta de Mercado Pago'}, 502);
    const checked = validateAccount(await res.json().catch(() => ({})), String(pending.currency_code || ''));
    if (!checked.ok) return json({error: checked.error}, 400);

    const {error: saveError} = await admin.rpc('service_marketplace_merchant_mp_save_oauth', {
      p_merchant_id: pending.merchant_id,
      p_access_token: tokens.accessToken,
      p_refresh_token: tokens.refreshToken,
      p_expires_in: tokens.expiresIn,
      p_mp_user_id: checked.userId,
      p_site_id: checked.siteId,
      p_nickname: checked.nickname,
      p_updated_by: pending.user_id,
    });
    if (saveError) throw saveError;
    return json({ok: true, nickname: checked.nickname});
  } catch (_e) {
    return json({error: 'No se pudo completar la acción'}, 500);
  }
});
