import { createClient } from 'npm:@supabase/supabase-js@2';
import { last4, sanitizeToken, validateAccount } from '../_shared/merchant_mp.ts';
import { authorizationUrl, newState, stateHash } from '../_shared/merchant_mp_oauth.ts';

// Mercado Pago conectado por local (verify_jwt = true). Acciones: connect, disconnect, status, oauth_start.
// El token se valida contra Mercado Pago y se guarda cifrado en Vault vía service_*; nunca se devuelve.

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};

function json(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: {...corsHeaders, 'Content-Type': 'application/json'},
  });
}

function serviceKey() {
  const legacy = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
  if (legacy) return legacy;
  const raw = Deno.env.get('SUPABASE_SECRET_KEYS');
  if (!raw) throw new Error('No hay clave de servicio');
  const parsed = JSON.parse(raw);
  if (!parsed.default) throw new Error('No hay secret key default');
  return parsed.default;
}

function userClient(req: Request) {
  const authorization = req.headers.get('authorization') ?? '';
  if (!authorization.startsWith('Bearer ')) throw new Error('Sesión requerida');
  return createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_ANON_KEY')!, {
    global: {headers: {Authorization: authorization}},
    auth: {persistSession: false, autoRefreshToken: false},
  });
}

function adminClient() {
  return createClient(Deno.env.get('SUPABASE_URL')!, serviceKey(), {
    auth: {persistSession: false, autoRefreshToken: false},
  });
}

Deno.serve(async (req: Request) => {
  if (req.method === 'OPTIONS') return new Response('ok', {headers: corsHeaders});
  if (req.method !== 'POST') return json({error: 'Método no permitido'}, 405);

  try {
    const userSb = userClient(req);
    const {data: userData, error: userError} = await userSb.auth.getUser();
    if (userError || !userData.user) return json({error: 'Sesión inválida'}, 401);
    const body = await req.json().catch(() => ({}));
    const action = String(body.action || '');
    const merchantId = String(body.merchant_id || '');
    const channel = String(body.channel || 'production').toLowerCase();
    if (!merchantId) return json({error: 'Local inválido'}, 400);

    if (action === 'status') {
      const {data, error} = await userSb.rpc('marketplace_merchant_mp_status', {
        p_merchant_id: merchantId, p_channel: channel,
      });
      if (error) return json({error: 'No autorizado'}, 403);
      return json({ok: true, ...(data || {}), oauth_available: !!(
        Deno.env.get('MP_MARKETPLACE_CLIENT_ID') && Deno.env.get('MP_MARKETPLACE_CLIENT_SECRET'))});
    }

    if (action !== 'connect' && action !== 'disconnect' && action !== 'oauth_start') {
      return json({error: 'Acción no válida'}, 400);
    }

    // Exige owner/manager + interruptor encendido con la sesión del usuario.
    const {data: auth, error: authError} = await userSb.rpc('marketplace_merchant_mp_authorize', {
      p_merchant_id: merchantId, p_channel: channel,
    });
    if (authError || !auth?.ok) return json({error: 'No autorizado para cambiar los pagos'}, 403);
    const admin = adminClient();

    if (action === 'disconnect') {
      const {error} = await admin.rpc('service_marketplace_merchant_mp_delete', {p_merchant_id: merchantId});
      if (error) throw error;
      return json({ok: true, connected: false});
    }

    const currency = String(auth.currency_code || '');
    if (currency !== 'CLP') return json({error: 'Mercado Pago no está disponible en tu zona'}, 409);
    if (action === 'oauth_start') {
      const clientId = Deno.env.get('MP_MARKETPLACE_CLIENT_ID') || '';
      if (!clientId || !Deno.env.get('MP_MARKETPLACE_CLIENT_SECRET')) {
        return json({error: 'La conexión todavía no está lista'}, 503);
      }
      const state = newState();
      const {error} = await admin.rpc('service_marketplace_merchant_mp_state_create', {
        p_state_hash: await stateHash(state), p_merchant_id: merchantId, p_user_id: userData.user.id,
      });
      if (error) throw error;
      return json({ok: true, url: authorizationUrl(clientId, state)});
    }

    const token = sanitizeToken(body.access_token);
    if (!token) return json({error: 'La clave de Mercado Pago no es válida'}, 400);

    const res = await fetch('https://api.mercadopago.com/users/me', {
      headers: {Authorization: 'Bearer ' + token, Accept: 'application/json'},
    });
    const raw = await res.text();
    let me: any = {};
    try { me = raw ? JSON.parse(raw) : {}; } catch { me = {}; }
    if (!res.ok) return json({error: 'Mercado Pago no reconoce esa clave'}, 400);
    const checked = validateAccount(me, currency);
    if (!checked.ok) return json({error: checked.error}, 400);

    const {data: saved, error: saveError} = await admin.rpc('service_marketplace_merchant_mp_save', {
      p_merchant_id: merchantId,
      p_access_token: token,
      p_mp_user_id: checked.userId,
      p_site_id: checked.siteId,
      p_nickname: checked.nickname,
      p_updated_by: userData.user.id,
    });
    if (saveError) throw saveError;
    return json({ok: true, connected: true, last4: last4(token), nickname: checked.nickname,
      site_id: checked.siteId, ...(saved || {})});
  } catch (_e) {
    return json({error: 'No se pudo completar la acción'}, 500);
  }
});
