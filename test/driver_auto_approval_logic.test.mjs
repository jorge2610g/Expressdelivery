import test from 'node:test';
import assert from 'node:assert/strict';
import { nameTokens, nameFingerprints, needsSecondReader } from '../supabase/functions/document-review-run/document_logic.mjs';

test('palabras del nombre: sin tildes, mayúsculas, 3+ letras, sin repetir y ordenadas', () => {
  assert.deepEqual(nameTokens('Pérez  de la Cruz', 'María José'), ['CRUZ', 'JOSE', 'MARIA', 'PEREZ']);
  assert.deepEqual(nameTokens('PEREZ', 'PEREZ Ana'), ['ANA', 'PEREZ']);
  assert.deepEqual(nameTokens(null, undefined), []);
  assert.deepEqual(nameTokens('Li', 'Xu'), []);
});

test('el orden y las tildes no cambian las huellas del carné frente a la licencia', async () => {
  const a = await nameFingerprints(nameTokens('Pérez Quispe', 'María José'), 'secreto');
  const b = await nameFingerprints(nameTokens('MARIA JOSE', 'perez quispe'), 'secreto');
  assert.deepEqual(a, b);
  assert.equal(a.length, 4);
  for (const h of a) assert.match(h, /^[0-9a-f]{64}$/);
});

test('sin secreto no hay huellas y con otro secreto son distintas', async () => {
  assert.deepEqual(await nameFingerprints(['PEREZ'], ''), []);
  assert.deepEqual(await nameFingerprints([], 'x'), []);
  const [h1] = await nameFingerprints(['PEREZ'], 'uno');
  const [h2] = await nameFingerprints(['PEREZ'], 'dos');
  assert.notEqual(h1, h2);
  assert.ok(!h1.includes('PEREZ'));
});

test('segundo lector del carnet: solo si Gemini no pudo leer o hay dudas', () => {
  const confidence = { number: 1, surnames: 1, given_names: 1, expiry_date: 0.9, document_type: 1 };
  const card = {
    is_identity_document: true, country: 'BO', document_type: 'cedula_identidad', number: '1234567', complement: null,
    surnames: 'PEREZ ROJAS', given_names: 'ANA', birth_date: '1990-01-02', issue_date: null, expiry_date: '2030-01-02', confidence,
  };
  assert.equal(needsSecondReader(card, '1234567'), false);
  assert.equal(needsSecondReader(card, '1234567 BN'), false);
  // Sin número tecleado Didit no ayuda: no se gasta.
  assert.equal(needsSecondReader(card, null), false);
  assert.equal(needsSecondReader(null, '1234567'), true);
  assert.equal(needsSecondReader({ ...card, is_identity_document: false }, '1234567'), true);
  assert.equal(needsSecondReader({ ...card, document_type: 'licencia_conducir' }, '1234567'), true);
  assert.equal(needsSecondReader({ ...card, country: 'UNKNOWN' }, '1234567'), true);
  assert.equal(needsSecondReader(card, '7654321'), true);
  for (const k of ['number', 'surnames', 'given_names', 'expiry_date']) {
    assert.equal(needsSecondReader({ ...card, [k]: null }, '1234567'), true, k);
    assert.equal(needsSecondReader({ ...card, confidence: { ...confidence, [k]: 0.7 } }, '1234567'), true, k);
  }
  assert.equal(needsSecondReader({ ...card, confidence: undefined }, '1234567'), true);
});
