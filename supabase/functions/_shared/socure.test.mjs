import test from 'node:test';
import assert from 'node:assert/strict';
import { extractCaptureUrl, nameContradicts, readEvaluation, socureConfig, webhookEnvironments } from './socure.mjs';

const env = (values) => (name) => values[name];
const sandbox = { SOCURE_API_KEY: 'k', SOCURE_WORKFLOW_NAME: 'w', SOCURE_WEBHOOK_TOKEN: 'tok-prueba' };
const production = { SOCURE_API_KEY_PROD: 'kp', SOCURE_WORKFLOW_NAME_PROD: 'wp', SOCURE_WEBHOOK_TOKEN_PROD: 'tok-prod' };

const evaluation = (decision, { module = 'accept', data = {}, country = 'CHL', environment = 'Sandbox' } = {}) => ({
  decision,
  environment_name: environment,
  data_enrichments: [
    { response: { data: { docvTransactionToken: 't' } } },
    { response: { documentVerification: {
      decision: { value: module },
      documentType: { country },
      documentData: { firstName: 'JUAN CARLOS', surName: 'PÉREZ SOTO', documentNumber: '12345678-5',
        expirationDate: '2030-01-01', ...data },
    } } },
  ],
});
const read = (value, extra = {}) => readEvaluation(value,
  { environment: 'preview', accountName: 'Juan Perez', today: '2026-12-27', ...extra });

test('cada entorno usa sus claves y Producción nunca cae al sandbox', () => {
  assert.equal(socureConfig('preview', env(sandbox)).baseUrl, 'https://riskos.sandbox.socure.com');
  assert.equal(socureConfig('production', env(production)).baseUrl, 'https://riskos.socure.com');
  assert.equal(socureConfig('production', env(sandbox)), null);
  assert.equal(socureConfig('production', env({ ...sandbox, SOCURE_API_KEY_PROD: 'kp' })), null);
  assert.equal(socureConfig('otro', env({ ...sandbox, ...production })), null);
});

test('el token del webhook dice el entorno', () => {
  const both = env({ ...sandbox, ...production });
  assert.deepEqual(webhookEnvironments(['tok-prueba', ''], both), ['preview']);
  assert.deepEqual(webhookEnvironments(['', 'tok-prod'], both), ['production']);
  assert.deepEqual(webhookEnvironments(['otro', ''], both), []);
  assert.deepEqual(webhookEnvironments(['', ''], env({})), []);
  assert.deepEqual(webhookEnvironments(['igual'],
    env({ SOCURE_WEBHOOK_TOKEN: 'igual', SOCURE_WEBHOOK_TOKEN_PROD: 'igual' })), ['preview', 'production']);
});

test('nombre: la cuenta puede llevar menos nombres, pero no otros', () => {
  assert.equal(nameContradicts('JUAN CARLOS PÉREZ SOTO', 'Juan Pérez'), false);
  assert.equal(nameContradicts('JUAN CARLOS PÉREZ SOTO', 'Pedro Pérez'), true);
  assert.equal(nameContradicts('JUAN CARLOS PÉREZ SOTO', 'María González'), true);
  assert.equal(nameContradicts('JUAN PÉREZ', ''), true);
});

test('aceptado solo con datos que no contradicen la cuenta', () => {
  assert.equal(read(evaluation('ACCEPT')).status, 'accepted');
  assert.equal(read(evaluation('ACCEPT'), { accountName: 'María González' }).reason, 'name');
  assert.equal(read(evaluation('ACCEPT', { country: 'BOL' })).reason, 'country');
  assert.equal(read(evaluation('ACCEPT', { data: { documentNumber: '' } })).reason, 'data_missing');
  assert.equal(read(evaluation('ACCEPT', { data: { expirationDate: '2020-01-01' } })).reason, 'expired');
  assert.equal(read({ decision: 'ACCEPT' }).status, 'review');
});

test('rechazo, revisión y capturas sin terminar', () => {
  assert.equal(read(evaluation('REJECT', { module: 'reject' })).status, 'rejected');
  assert.equal(read(evaluation('REVIEW')).status, 'review');
  assert.equal(read(evaluation('REJECT', { module: 'resubmit' })).status, 'error');
  assert.equal(read({ decision: 'REJECT' }).status, 'error');
  assert.equal(read({ decision: 'RESUBMIT' }).status, 'error');
});

test('un resultado del otro entorno nunca acepta', () => {
  assert.equal(read(evaluation('ACCEPT'), { environment: 'production' }).status, 'review');
  assert.equal(read(evaluation('ACCEPT', { environment: 'Production' })).status, 'review');
});

test('dirección de captura', () => {
  assert.equal(extractCaptureUrl(evaluation('REVIEW')), 'https://verify.socure.com/#/dv/t');
  assert.equal(extractCaptureUrl({}), null);
});
