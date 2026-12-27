import test from 'node:test';
import assert from 'node:assert/strict';
import {runRefund} from './merchant_refund.ts';

const PAYMENT = {
  external_reference: 'marketplace_order:o1', currency_id: 'CLP', transaction_amount: 5990,
  collector_id: 77, status: 'approved',
};

/** Mercado Pago de mentira: cada ruta responde [estado, cuerpo] o 'sin respuesta'. */
function mp({payment = [200, PAYMENT], refunds = [200, []], post = [201, {id: 9, status: 'approved'}]} = {}) {
  const posts = [];
  const fetchFn = async (url, init = {}) => {
    assert.ok(init.signal, 'cada llamada lleva tiempo límite');
    let answer = url.endsWith('/refunds') ? refunds : payment;
    if (init.method === 'POST') {
      posts.push(init.headers['X-Idempotency-Key']);
      assert.equal(init.body, '{}');
      answer = post;
    }
    if (answer === 'sin respuesta') throw new Error('timeout');
    return new Response(JSON.stringify(answer[1]), {status: answer[0]});
  };
  return {fetchFn, posts};
}

const run = (server, extra = {}) => runRefund({
  orderId: 'o1', paymentId: '123', amount: 5990, currency: 'CLP', collectorId: '77', token: 'T',
  canSend: true, refundId: null, rejections: 0, fetchFn: server.fetchFn, ...extra,
});

test('aprobada', async () => {
  const s = mp();
  assert.deepEqual(await run(s), {result: 'confirmed', refundId: '9', error: null});
  assert.deepEqual(s.posts, ['express-refund-o1']);
});

test('in_process y luego confirmada, sin segundo POST', async () => {
  const first = mp({post: [201, {id: 9, status: 'in_process'}]});
  assert.deepEqual(await run(first), {result: 'waiting', refundId: '9', error: null});
  const still = mp({refunds: [200, [{id: 9, status: 'in_process', amount: 5990}]]});
  assert.equal((await run(still, {refundId: '9'})).result, 'waiting');
  const after = mp({refunds: [200, [{id: 9, status: 'approved', amount: 5990}]]});
  assert.deepEqual(await run(after, {refundId: '9'}), {result: 'confirmed', refundId: '9', error: null});
  assert.deepEqual([...still.posts, ...after.posts], []);
});

test('refund repetido: enviado y aún sin aparecer no se vuelve a enviar', async () => {
  const s = mp();
  assert.equal((await run(s, {refundId: '9'})).result, 'waiting');
  assert.deepEqual(s.posts, []);
});

test('rechazada', async () => {
  const s = mp({post: [400, {message: 'invalid'}]});
  assert.deepEqual(await run(s), {result: 'rejected', refundId: null,
    error: 'Mercado Pago no aceptó el reembolso (400)'});
  const later = mp({refunds: [200, [{id: 9, status: 'rejected', amount: 5990}]]});
  assert.equal((await run(later, {refundId: '9'})).error, 'Mercado Pago rechazó la devolución');
  assert.deepEqual(later.posts, []);
});

test('sin saldo', async () => {
  const s = mp({post: [400, {message: 'Insufficient balance'}]});
  assert.equal((await run(s)).error, 'La cuenta de Mercado Pago del local no tiene saldo suficiente');
});

test('sin respuesta, 5xx, 429 y 409: se reintenta con la misma clave', async () => {
  const keys = [];
  for (const post of ['sin respuesta', [500, {}], [429, {}], [409, {}], [201, null]]) {
    const s = mp({post});
    assert.equal((await run(s)).result, 'retry', JSON.stringify(post));
    keys.push(...s.posts);
  }
  assert.deepEqual([...new Set(keys)], ['express-refund-o1']);
  assert.equal(keys.length, 5);
  for (const server of [mp({payment: 'sin respuesta'}), mp({payment: [503, {}]}), mp({payment: [429, {}]}),
    mp({refunds: [401, {}]}), mp({refunds: 'sin respuesta'})]) {
    assert.equal((await run(server)).result, 'retry');
    assert.deepEqual(server.posts, []);
  }
});

test('ya devuelta a mano', async () => {
  for (const server of [mp({payment: [200, {...PAYMENT, status: 'refunded'}]}),
    mp({refunds: [200, [{id: 4, status: 'approved', amount: 5990}]]})]) {
    assert.equal((await run(server, {canSend: false})).result, 'confirmed');
    assert.deepEqual(server.posts, []);
  }
});

test('parcial', async () => {
  const s = mp({refunds: [200, [{id: 4, status: 'approved', amount: 1000}]]});
  assert.equal((await run(s)).error, 'El pago ya tiene una devolución parcial. Revísalo en Mercado Pago');
  assert.deepEqual(s.posts, []);
});

test('sin token, token vencido y pago que no existe', async () => {
  assert.equal((await run(mp(), {token: null})).error, 'El local desconectó su Mercado Pago');
  for (const status of [401, 403]) {
    assert.equal((await run(mp({payment: [status, {}]}))).error,
      'El permiso de Mercado Pago del local ya no es válido');
  }
  assert.equal((await run(mp({payment: [404, {}]}))).error, 'Mercado Pago no encontró el pago');
  assert.equal((await run(mp({payment: [200, {...PAYMENT, status: 'in_mediation'}]}))).result, 'rejected');
});

test('referencia, moneda, monto o cobrador distintos: nunca se envía', async () => {
  for (const change of [{external_reference: 'marketplace_order:o2'}, {currency_id: 'BOB'},
    {transaction_amount: 100}, {collector_id: 5}]) {
    const s = mp({payment: [200, {...PAYMENT, ...change}]});
    assert.equal((await run(s)).result, 'rejected', JSON.stringify(change));
    assert.deepEqual(s.posts, []);
  }
});

test('sin permiso de enviar', async () => {
  const s = mp();
  assert.equal((await run(s, {canSend: false})).error, 'No se completó. Puedes reintentarlo');
  assert.deepEqual(s.posts, []);
});

test('tras un rechazo el reintento usa una clave nueva', async () => {
  const s = mp({refunds: [200, [{id: 9, status: 'rejected', amount: 5990}]]});
  assert.equal((await run(s, {rejections: 1})).result, 'confirmed');
  assert.deepEqual(s.posts, ['express-refund-o1-1']);
});
