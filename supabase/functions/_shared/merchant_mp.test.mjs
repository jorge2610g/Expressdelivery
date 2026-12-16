import test from 'node:test';
import assert from 'node:assert/strict';
import {
  sanitizeToken, last4, validateAccount, notificationPaymentId, validatePayment,
} from './merchant_mp.ts';

const TOKEN = 'APP_USR-1234567890123456-abcdef-1234';

test('sanitizeToken', () => {
  assert.equal(sanitizeToken('  Bearer ' + TOKEN + ' '), TOKEN);
  assert.equal(sanitizeToken('corto'), null);
  assert.equal(sanitizeToken('con espacio ' + TOKEN), null);
  assert.equal(last4(TOKEN), '1234');
});

test('validateAccount', () => {
  assert.equal(validateAccount({id: 1, site_id: 'MLC', nickname: 'LOCAL'}, 'CLP').ok, true);
  assert.equal(validateAccount({id: 1, site_id: 'MLA'}, 'CLP').ok, false);
  assert.equal(validateAccount({id: 1, site_id: 'MLC'}, 'BOB').ok, false);
  assert.equal(validateAccount({site_id: 'MLC'}, 'CLP').ok, false);
});

test('notificationPaymentId', () => {
  assert.equal(notificationPaymentId(new URL('https://x/y?topic=payment&id=123456'), {}), '123456');
  assert.equal(notificationPaymentId(new URL('https://x/y'), {type: 'payment', data: {id: 987654}}), '987654');
  assert.equal(notificationPaymentId(new URL('https://x/y?topic=merchant_order&id=123456'), {}), null);
  assert.equal(notificationPaymentId(new URL('https://x/y?id=abc'), {}), null);
});

test('validatePayment', () => {
  const base = {
    orderId: 'o1', expectedAmount: 5990, expectedCurrency: 'CLP', expectedCollectorId: '77',
    payment: {external_reference: 'marketplace_order:o1', currency_id: 'CLP',
      transaction_amount: 5990, collector_id: 77, status: 'approved'},
  };
  assert.deepEqual(validatePayment(base), {ok: true, status: 'approved'});
  assert.equal(validatePayment({...base, payment: {...base.payment, status: 'pending'}}).ok, false);
  assert.equal(validatePayment({...base, payment: {...base.payment, transaction_amount: 100}}).reason, 'monto');
  assert.equal(validatePayment({...base, payment: {...base.payment, collector_id: 5}}).reason, 'cobrador');
  assert.equal(validatePayment({...base, payment: {...base.payment, external_reference: 'marketplace_order:o2'}}).reason, 'referencia');
  assert.equal(validatePayment({...base, payment: {...base.payment, currency_id: 'BOB'}}).reason, 'moneda');
});
