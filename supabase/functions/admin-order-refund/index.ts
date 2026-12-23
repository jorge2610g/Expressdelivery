import { createClient } from 'npm:@supabase/supabase-js@2';

// Reembolso por Mercado Pago de un pedido cancelado (verify_jwt = true). Solo el superadministrador:
// la base lo comprueba con la sesión de quien llama y entrega el número de pago y el monto; la clave del
// local sale de Vault y nunca se devuelve. La clave de idempotencia es el pedido, así que un segundo
// intento no devuelve el dinero dos veces.

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};
const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), {status, headers: {...corsHeaders, 'Content-Type': 'application/json'}});

function serviceKey() {
  const legacy = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
  if (legacy) return legacy;
  const parsed = JSON.parse(Deno.env.get('SUPABASE_SECRET_KEYS') || '{}');
  if (!parsed.default) throw new Error('No hay clave de servicio');
  return parsed.default;
}
const options = {auth: {persistSession: false, autoRefreshToken: false}};

Deno.serve(async (req: Request) => {
  if (req.method === 'OPTIONS') return new Response('ok', {headers: corsHeaders});
  if (req.method !== 'POST') return json({error: 'Método no permitido'}, 405);
  const authorization = req.headers.get('authorization') ?? '';
  if (!authorization.startsWith('Bearer ')) return json({error: 'Sesión requerida'}, 401);
  const body = await req.json().catch(() => ({}));
  const orderId = String(body.order_id || '');
  if (!/^[0-9a-f-]{36}$/i.test(orderId)) return json({error: 'Pedido inválido'}, 400);
  try {
    const url = Deno.env.get('SUPABASE_URL')!;
    const user = createClient(url, Deno.env.get('SUPABASE_ANON_KEY')!, {
      global: {headers: {Authorization: authorization}}, ...options,
    });
    const {data: claim, error} = await user.rpc('admin_order_refund_v1', {
      p_channel: String(body.channel || 'production'), p_order_id: orderId, p_step: 'claim',
    });
    if (error) return json({error: error.message}, 403);

    const admin = createClient(url, serviceKey(), options);
    const finish = async (ok: boolean, refundId: string | null, message: string | null) => {
      const {error: e} = await admin.rpc('service_order_refund_finish_v1', {
        p_order_id: orderId, p_ok: ok, p_refund_id: refundId, p_error: message,
      });
      if (e) throw e;
      return ok ? json({ok: true}) : json({ok: false, error: message});
    };
    const {data: cfg} = await admin.rpc('service_marketplace_merchant_mp_get', {p_merchant_id: claim.merchant_id});
    if (!cfg?.access_token) return await finish(false, null, 'El local desconectó su Mercado Pago');

    const headers = {Authorization: 'Bearer ' + String(cfg.access_token), Accept: 'application/json'};
    const base = 'https://api.mercadopago.com/v1/payments/' + encodeURIComponent(String(claim.payment_id));
    const current = await fetch(base, {headers});
    const payment = await current.json().catch(() => ({}));
    if (!current.ok) return await finish(false, null, 'Mercado Pago no encontró el pago');
    if (String(payment.external_reference || '') !== 'marketplace_order:' + orderId) {
      return await finish(false, null, 'El pago no corresponde a este pedido');
    }
    // Ya devuelto desde Mercado Pago o en un intento anterior cuya respuesta se perdió.
    if (payment.status === 'refunded') return await finish(true, null, null);

    const res = await fetch(base + '/refunds', {
      method: 'POST',
      headers: {...headers, 'Content-Type': 'application/json', 'X-Idempotency-Key': 'express-refund-' + orderId},
      body: '{}',
    });
    const refund = await res.json().catch(() => ({}));
    if (res.ok && (refund.status === 'approved' || refund.status === 'in_process')) {
      return await finish(true, refund.id == null ? null : String(refund.id), null);
    }
    return await finish(false, null, /amount|balance|funds|money/i.test(String(refund.message || ''))
      ? 'La cuenta de Mercado Pago del local no tiene saldo suficiente'
      : 'Mercado Pago no aceptó el reembolso (' + res.status + ')');
  } catch (_e) {
    return json({error: 'No se pudo completar. Vuelve a intentarlo: el dinero no se devuelve dos veces.'}, 500);
  }
});
