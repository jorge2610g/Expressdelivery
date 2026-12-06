import test from 'node:test';
import assert from 'node:assert/strict';
import { nameTokens, nameFingerprints } from '../supabase/functions/document-review-run/document_logic.mjs';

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
