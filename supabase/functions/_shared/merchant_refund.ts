// Devolución total de un pago con el Mercado Pago del local. La usan marketplace-refund-worker y
// admin-order-refund. Sin dependencias: se prueba con
// `node --test supabase/functions/_shared/merchant_refund.test.mjs`. Solo sintaxis borrable de TypeScript.
//
// confirmed: Mercado Pago confirma que el dinero se devolvió. waiting: la tiene en proceso.
// retry: no se sabe (sin respuesta, 5xx, 429). rejected: no se puede; lo revisa una persona.

export type RefundResult = {
  result: 'confirmed' | 'waiting' | 'retry' | 'rejected';
  refundId: string | null;
  error: string | null;
};

export type RefundInput = {
  orderId: string;
  paymentId: string;
  amount: number;
  currency: string;
  collectorId: string;
  token: string | null | undefined;
  canSend: boolean;
  refundId: string | null | undefined;
  rejections: number;
  fetchFn?: typeof fetch;
};

const NO_ANSWER = 'Mercado Pago no respondió';
const BAD_TOKEN = 'El permiso de Mercado Pago del local ya no es válido';
const temporary = (status: number) => status >= 500 || status === 429;

export async function runRefund(input: RefundInput): Promise<RefundResult> {
  const done = (result: RefundResult['result'], refundId: string | null = null,
    error: string | null = null): RefundResult => ({result, refundId, error});
  const retry = () => done('retry', null, NO_ANSWER);
  const rejected = (error: string) => done('rejected', null, error);
  if (!input.token) return rejected('El local desconectó su Mercado Pago');

  const fetchFn = input.fetchFn ?? fetch;
  const headers = {Authorization: 'Bearer ' + input.token, Accept: 'application/json'};
  // Devuelve null si no hubo respuesta dentro de 15 s. El cuerpo ilegible queda en null.
  const call = async (url: string, init: RequestInit) => {
    try {
      const res = await fetchFn(url, {...init, signal: AbortSignal.timeout(15000)});
      const body = await res.json().catch(() => null);
      return {status: res.status, ok: res.ok, body};
    } catch (_e) {
      return null;
    }
  };

  const base = 'https://api.mercadopago.com/v1/payments/' + encodeURIComponent(input.paymentId);
  const current = await call(base, {headers});
  if (!current || temporary(current.status)) return retry();
  if (current.status === 401 || current.status === 403) return rejected(BAD_TOKEN);
  if (!current.ok) return rejected('Mercado Pago no encontró el pago');
  const payment = current.body;
  if (!payment) return retry();

  if (String(payment.external_reference || '') !== 'marketplace_order:' + input.orderId) {
    return rejected('El pago no corresponde a este pedido');
  }
  if (String(payment.currency_id || '') !== input.currency) return rejected('La moneda del pago no coincide con el pedido');
  if (!(Math.abs(Number(payment.transaction_amount) - input.amount) < 0.001)) {
    return rejected('El monto del pago no coincide con el pedido');
  }
  if (String(payment.collector_id ?? '') !== String(input.collectorId)) {
    return rejected('El pago entró en otra cuenta de Mercado Pago');
  }

  const sentId = input.refundId ? String(input.refundId) : null;
  // Ya devuelto desde Mercado Pago o en un intento anterior cuya respuesta se perdió.
  if (payment.status === 'refunded') return done('confirmed', sentId);
  if (payment.status !== 'approved') {
    return rejected('El pago no está aprobado en Mercado Pago (' + String(payment.status || 'sin estado') + ')');
  }

  const listed = await call(base + '/refunds', {headers});
  if (!listed || !listed.ok || !Array.isArray(listed.body)) return retry();
  const refunds: any[] = [...listed.body].sort((a, b) =>
    String(a.date_created || '').localeCompare(String(b.date_created || '')));
  const running = refunds.find((r) => r.status === 'in_process' || r.status === 'pending');
  if (running) return done('waiting', String(running.id));
  const approved = refunds.filter((r) => r.status === 'approved');
  const returned = approved.reduce((sum, r) => sum + Number(r.amount || 0), 0);
  if (returned >= input.amount - 0.001) return done('confirmed', String(approved[approved.length - 1].id));
  if (returned > 0) return rejected('El pago ya tiene una devolución parcial. Revísalo en Mercado Pago');
  if (sentId) {
    const sent = refunds.find((r) => String(r.id) === sentId);
    // Ya se envió y todavía no aparece: nunca un segundo envío.
    if (!sent) return done('waiting', sentId);
    if ((sent.status === 'rejected' || sent.status === 'cancelled') && sent === refunds[refunds.length - 1]) {
      return rejected('Mercado Pago rechazó la devolución');
    }
  }

  if (!input.canSend) return rejected('No se completó. Puedes reintentarlo');
  const res = await call(base + '/refunds', {
    method: 'POST',
    headers: {
      ...headers, 'Content-Type': 'application/json',
      // Cambia solo después de un rechazo: un reintento sin respuesta nunca devuelve dos veces.
      'X-Idempotency-Key': 'express-refund-' + input.orderId + (input.rejections > 0 ? '-' + input.rejections : ''),
    },
    body: '{}',
  });
  if (!res || temporary(res.status) || res.status === 409) return retry();
  if (res.status === 401 || res.status === 403) return rejected(BAD_TOKEN);
  const refund = res.body;
  const id = refund?.id == null ? null : String(refund.id);
  if (res.ok) {
    if (!refund?.status) return retry();
    if (refund.status === 'approved') return done('confirmed', id);
    if (refund.status === 'in_process' || refund.status === 'pending') return done('waiting', id);
  }
  return rejected(/amount|balance|funds|money/i.test(String(refund?.message || ''))
    ? 'La cuenta de Mercado Pago del local no tiene saldo suficiente'
    : 'Mercado Pago no aceptó el reembolso (' + res.status + ')');
}
