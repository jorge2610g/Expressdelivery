// Lógica pura (sin red) del Mercado Pago conectado por local. Se prueba con
// `node --test supabase/functions/_shared/merchant_mp.test.mjs`. Solo sintaxis borrable de TypeScript.

export function sanitizeToken(raw: unknown): string | null {
  let t = String(raw ?? '').trim();
  if (/^bearer\s+/i.test(t)) t = t.replace(/^bearer\s+/i, '').trim();
  if (t.length < 20 || t.length > 300 || /\s/.test(t)) return null;
  return t;
}

export function last4(token: string): string {
  return token.slice(-4);
}

/** Valida la respuesta de GET /users/me contra la moneda de la zona del local. */
export function validateAccount(
  me: any,
  currency: string,
): {ok: boolean; error?: string; siteId?: string; userId?: string; nickname?: string | null} {
  const cur = String(currency || '').toUpperCase();
  if (cur !== 'CLP') return {ok: false, error: 'Mercado Pago no está disponible en tu zona'};
  const userId = me?.id != null ? String(me.id) : '';
  if (!userId) return {ok: false, error: 'Mercado Pago no devolvió la cuenta'};
  const siteId = String(me?.site_id || '').toUpperCase();
  if (siteId !== 'MLC') {
    return {ok: false, error: 'La cuenta debe ser de Mercado Pago Chile (MLC)'};
  }
  return {ok: true, siteId, userId, nickname: me?.nickname ? String(me.nickname) : null};
}

/** Id del pago en una notificación: query (?topic=payment&id=) o cuerpo JSON ({type,data:{id}}). */
export function notificationPaymentId(url: URL, body: any): string | null {
  const topic = String(url.searchParams.get('topic') || url.searchParams.get('type') || body?.type ||
    body?.topic || '').toLowerCase();
  const action = String(body?.action || '').toLowerCase();
  if (topic && topic !== 'payment' && !action.startsWith('payment')) return null;
  const id = url.searchParams.get('data.id') || url.searchParams.get('id') || body?.data?.id || null;
  const s = id == null ? '' : String(id);
  return /^\d{3,20}$/.test(s) ? s : null;
}

/** El pago consultado con el token del local debe coincidir con el pedido. */
export function validatePayment(input: {
  payment: any;
  orderId: string;
  expectedAmount: number;
  expectedCurrency: string;
  expectedCollectorId: string;
}): {ok: boolean; status: string; reason?: string} {
  const p = input.payment || {};
  const status = String(p.status || 'pending').toLowerCase();
  if (String(p.external_reference || '') !== 'marketplace_order:' + input.orderId) {
    return {ok: false, status, reason: 'referencia'};
  }
  if (String(p.currency_id || '') !== input.expectedCurrency) return {ok: false, status, reason: 'moneda'};
  if (!(Math.abs(Number(p.transaction_amount) - input.expectedAmount) < 0.001)) {
    return {ok: false, status, reason: 'monto'};
  }
  if (String(p.collector_id ?? '') !== String(input.expectedCollectorId)) {
    return {ok: false, status, reason: 'cobrador'};
  }
  return {ok: status === 'approved', status};
}
