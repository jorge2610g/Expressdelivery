import test from 'node:test';
import assert from 'node:assert/strict';
import { PHOTO_REASONS, PHOTO_SCHEMA, photoMessage, readPhotoQuality } from './photo_quality.mjs';

const good = { clothing_seen: 'polera azul', worn_seen: 'nada', people: 'una', clothing: 'ropa_de_calle', light: 'buena', sharpness: 'nitida', ears: 'libres', eyes: 'sin_lentes', head: 'descubierta',
  face_covered: 'descubierta', objects: 'ninguno',
  pose: 'de_frente', framing: 'bien', source: 'persona_en_vivo' };
const read = (change = {}, finishReason = 'STOP') =>
  readPhotoQuality({ candidates: [{ finishReason, content: { parts: [{ text: JSON.stringify({ ...good, ...change }) }] } }] });

test('una foto bien sacada se acepta, también con detalles menores', () => {
  assert.deepEqual(read(), { status: 'accepted', reasons: [] });
  assert.equal(read({ light: 'aceptable', pose: 'un_poco_girada' }).status, 'accepted');
});

test('cada defecto se rechaza con su motivo', () => {
  for (const [change, reason] of [
    [{ people: 'ninguna' }, 'no_face'], [{ people: 'varias' }, 'several_people'], [{ clothing: 'torso_desnudo' }, 'no_shirt'],
    [{ clothing: 'ropa_interior' }, 'undershirt'], [{ light: 'contraluz' }, 'backlight'], [{ sharpness: 'algo_borrosa' }, 'blurry'],
    [{ clothing: 'no_se_ve' }, 'too_close'], [{ light: 'oscura' }, 'dark'], [{ sharpness: 'borrosa' }, 'blurry'],
    [{ ears: 'audifonos' }, 'headphones'], [{ eyes: 'con_lentes' }, 'glasses'], [{ head: 'gorra_casco_o_capucha' }, 'hat'],
    [{ face_covered: 'tapada' }, 'covered'], [{ objects: 'hay_objeto' }, 'object'], [{ pose: 'de_lado' }, 'not_frontal'],
    [{ framing: 'muy_lejos' }, 'too_far'], [{ framing: 'muy_cerca' }, 'too_close'], [{ source: 'foto_de_foto_o_pantalla' }, 'not_live_photo'],
  ]) assert.deepEqual(read(change), { status: 'rejected', reasons: [reason] });
});

test('con varios defectos se explica primero el más importante', () => {
  const r = read({ clothing: 'torso_desnudo', light: 'oscura' });
  assert.deepEqual(r.reasons, ['no_shirt', 'dark']);
  assert.equal(photoMessage(r.reasons), PHOTO_REASONS.no_shirt);
});

test('imagen bloqueada: se pide otra; respuesta rara: no se decide nada', () => {
  assert.deepEqual(readPhotoQuality({ promptFeedback: { blockReason: 'SAFETY' } }), { status: 'rejected', reasons: ['unclear'] });
  assert.deepEqual(read({}, 'SAFETY').reasons, ['unclear']);
  for (const bad of [null, {}, { candidates: [{ content: { parts: [{ text: 'hola' }] } }] }]) assert.equal(readPhotoQuality(bad).status, 'error');
  assert.equal(read({ clothing: 'quizas' }).status, 'error');
  assert.equal(PHOTO_SCHEMA.required.length, 14);
  assert.deepEqual(PHOTO_SCHEMA.propertyOrdering.slice(0, 2), ['clothing_seen', 'worn_seen']);
});
