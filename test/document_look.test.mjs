import test from 'node:test';
import assert from 'node:assert/strict';
import { needsLook, parseLook, settleLook } from '../supabase/functions/document-review-run/document_look.mjs';

const answer = (o) => ({ candidates: [{ content: { parts: [{ text: JSON.stringify(o) }] } }] });
const card = { is_identity_document: true, country: 'BO', document_type: 'cedula_identidad', number: '1' };
const odd = { odd: true, reasons: ['letra_distinta'] };
const fine = { odd: false, reasons: [] };

test('solo se mira el aspecto de cédulas que no son chilenas', () => {
  assert.equal(needsLook(card), true);
  assert.equal(needsLook({ ...card, document_type: 'cedula_extranjero' }), true);
  assert.equal(needsLook({ ...card, country: 'CL' }), false);
  assert.equal(needsLook({ ...card, document_type: 'licencia_conducir' }), false);
  assert.equal(needsLook({ ...card, is_identity_document: false }), false);
  assert.equal(needsLook(null), false);
});

const good = {
  foto_lado: 'izquierda', foto_recuadro: 'no', bandera: 'si', titulo_estado: 'si', titulo_cedula: 'si', escudo: 'si', mapa: 'si',
  fondo_dibujado: 'si', color: 'si', orden_datos: 'bien', letra: 'igual', formato: 'nuevo', motivos: [], veredicto: 'parece_autentico',
};
const look = (o) => parseLook(answer({ ...good, ...o }));

test('lo que Gemini ve decide, aunque su veredicto diga que parece auténtico', () => {
  assert.deepEqual(look({}), fine);
  assert.deepEqual(look({ foto_lado: 'derecha' }).reasons, ['foto_mal_ubicada']);
  assert.deepEqual(look({ foto_recuadro: 'si' }).reasons, ['foto_pegada_encima']);
  assert.deepEqual(look({ letra: 'distinta' }), odd);
  assert.deepEqual(look({ orden_datos: 'mal' }).reasons, ['datos_mal_ubicados']);
  assert.deepEqual(look({ color: 'no' }).reasons, ['fotocopia']);
  assert.deepEqual(look({ fondo_dibujado: 'no' }).reasons, ['fondo_sin_diseno']);
  assert.deepEqual(look({ bandera: 'no' }).reasons, ['faltan_banderas']);
  assert.deepEqual(look({ titulo_estado: 'tapado', titulo_cedula: 'tapado' }).reasons, ['falta_titulo']);
  assert.deepEqual(look({ escudo: 'no', mapa: 'no' }).reasons, ['falta_escudo_o_mapa']);
});

test('una parte tapada por brillo o un dedo no es sospechosa', () => {
  assert.deepEqual(look({ bandera: 'tapado', escudo: 'tapado', titulo_cedula: 'tapado' }), fine);
  assert.deepEqual(look({ escudo: 'no' }), fine);
});

test('el carnet anterior y el de extranjero no llevan escudo ni las banderas del nuevo', () => {
  for (const formato of ['anterior', 'extranjero']) {
    assert.deepEqual(look({ formato, bandera: 'no', escudo: 'no', mapa: 'no', orden_datos: 'no_aplica' }), fine);
  }
});

test('el veredicto también cuenta y la respuesta se valida', () => {
  assert.deepEqual(look({ veredicto: 'dudoso', motivos: ['foto_de_pantalla', 'inventado'] }).reasons, ['foto_de_pantalla', 'otro']);
  assert.deepEqual(look({ veredicto: 'parece_falso' }).reasons, ['otro']);
  assert.equal(look({ veredicto: 'aprobado' }), null);
  assert.equal(look({ foto_lado: 'arriba' }), null);
  assert.equal(parseLook({ candidates: [{ content: { parts: [{ text: 'no es json' }] } }] }), null);
  assert.equal(parseLook(null), null);
});

test('aspecto raro: solo la aprobación de Didit lo despeja', () => {
  const read = { ...card, number: '2' };
  assert.deepEqual(settleLook(card, odd, { data: read, approved: true, fraud: [] }), { d: read, odd: false, reasons: [] });
  // Didit no lo aprueba, no lo reconoce o no responde: quedan los datos de Gemini y lo ve una persona.
  for (const second of [{ data: read, approved: false, fraud: [] }, { data: null, approved: false, fraud: [] }, null]) {
    assert.deepEqual(settleLook(card, odd, second), { d: card, odd: true, reasons: ['letra_distinta'] });
  }
});

test('aspecto normal: manda la lectura de Didit si la hubo, y una falsificación que vea Didit también es raro', () => {
  const read = { ...card, number: '2' };
  assert.deepEqual(settleLook(card, fine, null), { d: card, odd: false, reasons: [] });
  assert.deepEqual(settleLook(card, fine, { data: read, approved: false, fraud: [] }), { d: read, odd: false, reasons: [] });
  assert.deepEqual(settleLook(card, fine, { data: read, approved: false, fraud: ['fotocopia'] }), { d: card, odd: true, reasons: ['fotocopia'] });
  assert.deepEqual(settleLook(null, null, { data: read, approved: false, fraud: ['fotocopia'] }), { d: read, odd: true, reasons: ['fotocopia'] });
  assert.deepEqual(settleLook(null, null, null), { d: null, odd: false, reasons: [] });
});
