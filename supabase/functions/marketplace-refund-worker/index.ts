import { createClient } from 'npm:@supabase/supabase-js@2';
import { runRefund } from '../_shared/merchant_refund.ts';

// Devolución automática (verify_jwt = false). Solo la base la llama, con x-express-push-secret.
// Toma el pedido, usa el Mercado Pago del local y anota el resultado. No devuelve ni registra datos
// del pago ni del local.

function serviceKey() {
  const legacy = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
  if (legacy) return legacy;
  const parsed = JSON.parse(Deno.env.get('SUPABASE_SECRET_KEYS') || '{}');
  if (!parsed.default) throw new Error('No hay clave de servicio');
  return parsed.default;
}

const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), {status, headers: {'Content-Type': 'application/json', 'Cache-Control': 'no-store'}});

function timingSafeEqual(a: string, b: string) {
  const left = new TextEncoder().encode(a);
  const right = new TextEncoder().encode(b);
  let diff = left.length ^ right.length;
  const length = Math.max(left.length, right.length);
  for (let i = 0; i < length; i++) diff |= (left[i] ?? 0) ^ (right[i] ?? 0);
  return diff === 0;
}

Deno.serve(async (req: Request) => {
  if (req.method !== 'POST') return json({error: 'Método no permitido'}, 405);
  try {
    const admin = createClient(Deno.env.get('SUPABASE_URL')!, serviceKey(), {
      auth: {persistSession: false, autoRefreshToken: false},
    });
    const supplied = req.headers.get('x-express-push-secret') ?? '';
    const {data: config} = await admin.from('push_server_config').select('webhook_secret').eq('id', true).single();
    if (!supplied || !config?.webhook_secret || !timingSafeEqual(supplied, config.webhook_secret)) {
      return json({error: 'No autorizado'}, 401);
    }
    const body = await req.json().catch(() => ({}));
    const orderId = String(body.order_id || '');
    if (!/^[0-9a-f-]{36}$/i.test(orderId)) return json({error: 'Pedido inválido'}, 400);

    const {data: claim, error} = await admin.rpc('service_order_refund_claim_v1', {p_order_id: orderId});
    if (error) throw error;
    if (!claim) return json({ok: true});

    const {data: cfg, error: cfgError} = await admin.rpc('service_marketplace_merchant_mp_get', {
      p_merchant_id: claim.merchant_id,
    });
    // Si no se pudo leer la conexión del local no se sabe nada: se reintenta.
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
    return json({ok: true});
  } catch (_e) {
    console.error('marketplace-refund-worker: no se pudo completar');
    return json({error: 'No se pudo completar'}, 500);
  }
});
