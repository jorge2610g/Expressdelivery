import test from 'node:test';
import assert from 'node:assert/strict';
import {
  extractCaptureUrl, findRut, nameContradicts, rutFromReading, pickPhotos, pickRut, readEvaluation, socureConfig, wantedPhoto, webhookEnvironments,
} from './socure.mjs';
import { validateRut } from '../document-review-run/document_logic.mjs';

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

test('RUT: se prefiere el número que es un RUT válido', () => {
  const numbers = (data) => read(evaluation('ACCEPT', { data })).numbers;
  assert.equal(pickRut(numbers({ documentNumber: 'A012345678', personalNumber: '12.345.678-5' }), validateRut), '12.345.678-5');
  assert.equal(pickRut(numbers({}), validateRut), '12345678-5');
  assert.equal(pickRut(numbers({ documentNumber: '512345678', personalNumber: '12345678-9' }), validateRut), '512345678');
  assert.equal(pickRut([], validateRut), null);
});

test('RUT del titular: de las líneas del reverso, el código de barras o el número personal; nunca el de serie', () => {
  const rut = (data) => findRut(data, validateRut);
  assert.equal(rut({ personalNumber: '12.345.678-5', documentNumber: 'A012345678' }), '12345678-5');
  assert.equal(rut({ documentNumber: '512345678', sources: { mrz: { personalNumber: '12345678<5<<<' } } }), '12345678-5');
  assert.equal(rut({ sources: { mrz: { raw: 'INCHL5123456783S01<<<<<<<<<<<<\n8001015M3001016BOL12345678<5<<8\nPEREZ<<JUAN' } } }), '12345678-5');
  assert.equal(rut({ barcode: { data: 'https://portal.registrocivil.cl/docstatus?RUN=12345678-5&type=CEDULA&serial=512345678' } }), '12345678-5');
  assert.equal(rut({ documentNumber: '12.345.678-5' }), '12345678-5');
  // Número de serie que por casualidad pasa el dígito verificador, y fechas: no son un RUT.
  assert.equal(rut({ documentNumber: '123456785', dob: '1980-01-01', expirationDate: '20300101' }), null);
  assert.equal(rut({ personalNumber: '12345678-9' }), null);
  assert.equal(rut(null), null);
});

test('RUT leído en las fotos aprobadas: solo si es un carnet de Chile, del mismo nombre y con RUT válido', () => {
  const data = { is_identity_document: true, country: 'CL', document_type: 'cedula_extranjero', number: '12.345.678-5',
    given_names: 'JUAN CARLOS', surnames: 'PÉREZ SOTO', confidence: { number: 0.95 } };
  const rut = (change = {}, name = 'JUAN CARLOS PEREZ SOTO') => rutFromReading({ ok: true, data: { ...data, ...change } }, name, validateRut);
  assert.equal(rut(), '12345678-5');
  assert.equal(rut({ number: '12.345.678-9' }), null);
  assert.equal(rut({ number: 'A12345678' }), null);
  assert.equal(rut({ country: 'BO' }), null);
  assert.equal(rut({ document_type: 'licencia_conducir' }), null);
  assert.equal(rut({ confidence: { number: 0.5 } }), null);
  assert.equal(rut({}, 'MARIA GONZALEZ DIAZ'), null);
  assert.equal(rutFromReading({ ok: false, error: 'blocked' }, 'JUAN', validateRut), null);
});

test('fotos del ZIP: hacen falta las tres y solo valen imágenes de la carpeta del conductor', () => {
  const dir = 'user_uploaded/document_verification/';
  const jpg = (n) => new Uint8Array([0xff, 0xd8, 0xff, n]);
  const all = {
    [`${dir}documentfrontDoc_Front_1_blob.jpg`]: jpg(1),
    [`${dir}documentfrontDoc_Front_2_blob.jpg`]: jpg(2),
    [`${dir}documentbackDoc_Back_1_blob.jpg`]: jpg(3),
    [`${dir}Doc_Selfie_1_blob.jpg`]: jpg(4),
    'case_attachments/front.jpg': jpg(9),
  };
  const photos = pickPhotos(all);
  assert.deepEqual([photos.front.bytes[3], photos.back.bytes[3], photos.selfie.bytes[3]], [2, 3, 4]);
  assert.equal(photos.front.type, 'image/jpeg');
  assert.equal(pickPhotos({ ...all, [`${dir}Doc_Selfie_1_blob.jpg`]: new Uint8Array([1, 2, 3, 4]) }), null);
  assert.equal(wantedPhoto({ name: `${dir}Doc_Selfie_1_blob.jpg`, originalSize: 1000 }), true);
  assert.equal(wantedPhoto({ name: `${dir}Doc_Selfie_1_blob.jpg`, originalSize: 1e9 }), false);
  assert.equal(wantedPhoto({ name: 'case_attachments/front.jpg', originalSize: 1000 }), false);
});
