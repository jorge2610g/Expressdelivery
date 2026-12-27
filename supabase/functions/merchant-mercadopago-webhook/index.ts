import { createClient } from 'npm:@supabase/supabase-js@2';
import { notificationPaymentId, validatePayment } from '../_shared/merchant_mp.ts';

// Webhook de Mercado Pago del local (verify_jwt = false). No confía en el contenido de la notificación:
// vuelve a consultar el pago con el token DEL LOCAL y solo marca pagado si referencia, monto, moneda y
// cuenta cobradora coinciden con el pedido. En un pedido pagado y cancelado, confirma la devolución.

function serviceKey() {
  const legacy = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
  if (legacy) return legacy;
  const raw = Deno.env.get('SUPABASE_SECRET_KEYS');
  if (!raw) throw new Error('No hay clave de servicio');
  const parsed = JSON.parse(raw);
  if (!parsed.default) throw new Error('No hay secret key default');
  return parsed.default;
}

const ok = () => new Response('ok', {status: 200});

Deno.serve(async (req: Request) => {
  if (req.method !== 'POST' && req.method !== 'GET') return new Response('', {status: 405});
  try {
    const url = new URL(req.url);
    const orderId = url.searchParams.get('order_id') || '';
    if (!/^[0-9a-f-]{36}$/i.test(orderId)) return ok();
    const body = req.method === 'POST' ? await req.json().catch(() => ({})) : {};
    const paymentId = notificationPaymentId(url, body);
    if (!paymentId) return ok();

    const admin = createClient(Deno.env.get('SUPABASE_URL')!, serviceKey(), {
      auth: {persistSession: false, autoRefreshToken: false},
    });
    const {data: order} = await admin.from('marketplace_orders').select('*').eq('id', orderId).maybeSingle();
    if (!order || order.collector !== 'merchant' || order.payment_method !== 'mercado_pago') return ok();
    // Un pedido ya devuelto nunca vuelve a quedar pagado.
    if (order.payment_status === 'refunded') return ok();
    // Pagado y cancelado: la notificación puede ser de la devolución.
    const paid = order.payment_status === 'paid';
    if (paid && order.status !== 'cancelled') return ok();

    const {data: cfg, error: cfgError} = await admin.rpc('service_marketplace_merchant_mp_get', {
      p_merchant_id: order.merchant_id,
    });
    if (cfgError) return new Response('', {status: 500});
    if (!cfg?.access_token) return ok();

    const res = await fetch('https://api.mercadopago.com/v1/payments/' + paymentId, {
      headers: {Authorization: 'Bearer ' + String(cfg.access_token), Accept: 'application/json'},
    });
    if (res.status >= 500) return new Response('', {status: 502}); // Mercado Pago reintenta
    if (!res.ok) return ok();
    const payment = await res.json().catch(() => ({}));

    const checked = validatePayment({
      payment,
      orderId: String(order.id),
      expectedAmount: Number(order.total_amount),
      expectedCurrency: String(order.currency_code),
      expectedCollectorId: String(cfg.mp_user_id),
    });
    if (paid) {
      if (checked.reason || checked.status !== 'refunded') return ok();
      const {error: refundError} = await admin.rpc('service_order_refund_result_v1', {
        p_order_id: order.id, p_result: 'confirmed', p_refund_id: null, p_error: null,
      });
      return refundError ? new Response('', {status: 500}) : ok();
    }
    if (!checked.ok) return ok();

    const {error: markError} = await admin.rpc('marketplace_order_mark_paid', {
      p_order_id: order.id,
      p_provider_reference: String(payment.id),
      p_provider_data: {
        mercado_pago_payment: {
          id: payment.id, status: payment.status, status_detail: payment.status_detail,
          external_reference: payment.external_reference,
          transaction_amount: payment.transaction_amount, currency_id: payment.currency_id,
          date_approved: payment.date_approved, payment_method_id: payment.payment_method_id,
        },
        via: 'merchant_webhook',
      },
    });
    if (markError) return new Response('', {status: 500});
    return ok();
  } catch (_e) {
    return new Response('', {status: 500});
  }
});
