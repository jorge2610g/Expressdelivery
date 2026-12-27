import { createClient } from 'npm:@supabase/supabase-js@2';
import { runRefund } from '../_shared/merchant_refund.ts';

// Reembolso por Mercado Pago de un pedido cancelado (verify_jwt = true). Solo el superadministrador:
// la base lo comprueba con la sesión de quien llama y entrega el número de pago y el monto; la clave del
// local sale de Vault y nunca se devuelve. La lógica está en _shared/merchant_refund.ts: antes de enviar
// consulta lo ya devuelto y la clave de idempotencia es el pedido, así que no se devuelve dos veces.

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
    const {data: cfg, error: cfgError} = await admin.rpc('service_marketplace_merchant_mp_get', {
      p_merchant_id: claim.merchant_id,
    });
    const outcome = cfgError
      ? {result: 'retry' as const, refundId: null, error: 'No se pudo leer el Mercado Pago del local'}
      : await runRefund({
        orderId, paymentId: String(claim.payment_id), amount: Number(claim.amount),
        currency: String(claim.currency), collectorId: String(cfg?.mp_user_id ?? ''),
        token: cfg?.access_token ? String(cfg.access_token) : null, canSend: claim.can_send === true,
        refundId: claim.refund_id, rejections: Number(claim.rejections),
      });
    const {error: saveError} = await admin.rpc('service_order_refund_result_v1', {
      p_order_id: orderId, p_result: outcome.result, p_refund_id: outcome.refundId, p_error: outcome.error,
    });
    if (saveError) throw saveError;
    if (outcome.result === 'confirmed') return json({ok: true});
    if (outcome.result === 'rejected') return json({ok: false, error: outcome.error});
    return json({ok: true, pending: true});
  } catch (_e) {
    return json({error: 'No se pudo completar. Vuelve a intentarlo: el dinero no se devuelve dos veces.'}, 500);
  }
});
