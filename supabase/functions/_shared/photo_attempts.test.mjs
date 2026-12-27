import test from 'node:test';
import assert from 'node:assert/strict';
import { attemptMessage } from './photo_attempts.mjs';

test('dice el motivo, los intentos que quedan y la espera', () => {
  assert.equal(attemptMessage('Quítate la gorra.', { left: 4, wait_minutes: 0 }), 'Quítate la gorra. Te quedan 4 intentos.');
  assert.equal(attemptMessage('Quítate la gorra.', { left: 1 }), 'Quítate la gorra. Te queda 1 intento.');
  assert.equal(attemptMessage('Quítate la gorra.', { left: 0, wait_minutes: 10 }),
    'Quítate la gorra. Ya usaste tus 5 intentos. Vuelve a intentarlo en 10 minutos.');
  assert.equal(attemptMessage(null, { wait_minutes: 1 }), 'Ya usaste tus 5 intentos. Vuelve a intentarlo en 1 minuto.');
  assert.equal(attemptMessage('Mira de frente.', { left: null }), 'Mira de frente.');
});
