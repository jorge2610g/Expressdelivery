import test from 'node:test';
import assert from 'node:assert/strict';
import { CHECK_SCHEMA, checkCard, distance, mergeCheck, parseCopy, parseMrz, printedDate } from '../supabase/functions/document-review-run/document_check.mjs';

// Datos inventados (los de la muestra oficial del SEGIP); el código del reverso lleva dígitos de control correctos.
const MRZ = ['I<BOL1234567<<4<<<<<<<<<<<<<<<', '0304052F2711014BOL<<<<<<<<<<<0', 'RODRIGUEZ<GONZALEZ<<MARIA<RENEE'];
const good = {
  giro: 'derecho', foto: 'clara', imagen: 'bien', numero: '1234567', nombres: 'MARÍA RENEÉ', apellidos: 'RODRIGUEZ GONZALEZ',
  nacimiento: '05/04/2003', emision: '01/11/2022', expiracion: '01/11/2027', texto_estado: 'ESTADO PLURINACIONAL DE BOLIVIA',
  texto_servicio: 'SERVICIO GENERAL DE IDENTIFICACIÓN PERSONAL', texto_cedula: 'CÉDULA DE IDENTIDAD',
  rotulos: ['SERIE:', 'SECCIÓN:', 'NOMBRES:', 'APELLIDOS:', 'FECHA DE NACIMIENTO:', 'FECHA DE EMISIÓN:', 'FECHA DE EXPIRACIÓN:'], mrz: [],
  tapado: [], foto_lado: 'izquierda', serie: 'impresa', firma: 'trazo', escudo: 'si', mapa: 'si', titulo_color: 'verde', dato_primero: 'nombres',
  bandera_colores: 'rojo_amarillo_verde', numero_color: 'rojo', numero_parejo: 'si', renglones: 'rectos', parche: [], letra_distinta: [],
  soporte: 'carnet', formato: 'nuevo',
};
const read = { number: '1234567', given_names: 'MARIA RENEE', surnames: 'RODRIGUEZ GONZALEZ', birth_date: '2003-04-05', issue_date: '2022-11-01', expiry_date: '2027-11-01' };
const check = (o = {}, d = {}, opts = {}) => {
  const data = { ...read, ...d };
  return checkCard({ ...good, ...o }, data, data.number, { today: '2026-12-27', ...opts });
};
const why = (...a) => check(...a).reasons;

test('un carnet bueno pasa, con y sin reverso', () => {
  assert.deepEqual(why(), []);
  assert.equal(check().verified, false);
  assert.deepEqual(why({ mrz: MRZ }), []);
  assert.equal(check({ mrz: MRZ }).verified, true);
  assert.deepEqual(why({ numero_color: 'negro', imagen: 'oscura', giro: 'al_reves', dato_primero: 'apellidos' }), []);
});

test('lo que no se ve se pide de nuevo', () => {
  assert.deepEqual(why({ numero: '123456?' }), ['numero_no_se_ve']);
  assert.deepEqual(why({ apellidos: 'RODRIGUEZ', tapado: ['apellidos'], parche: ['apellidos'] }, { surnames: 'RODRIGUEZ' }), ['nombre_no_se_ve']);
  assert.deepEqual(why({ nacimiento: '?' }, { birth_date: null }), ['fecha_no_se_ve']);
  for (const foto of ['tapada', 'borrosa', 'no_esta']) assert.deepEqual(why({ foto }), ['foto_no_se_ve']);
});

test('un dato mal visto en el frente vale si el reverso lo confirma', () => {
  assert.deepEqual(why({ numero: '123456?', expiracion: '01/11/2?', mrz: MRZ }), []);
});

test('fechas imposibles o que se contradicen', () => {
  assert.deepEqual(why({ nacimiento: '31/02/2003' }, { birth_date: null }), ['fecha_imposible']);
  assert.ok(why({ expiracion: '01/13/2027' }, { expiry_date: '2027-01-13' }).includes('fecha_imposible'));
  assert.deepEqual(why({ expiracion: '01/11/2021' }, { expiry_date: '2021-11-01' }), ['fechas_no_cuadran']);
  assert.deepEqual(why({ expiracion: '17/03/2027' }, { expiry_date: '2027-03-17' }), ['fechas_no_cuadran']);
  assert.deepEqual(why({ nacimiento: '05/04/2024' }, { birth_date: '2024-04-05' }), ['fechas_no_cuadran']);
  assert.deepEqual(why({ emision: '01/11/2028', expiracion: '01/11/2033' }, { expiry_date: '2033-11-01' }), ['fechas_no_cuadran']);
  assert.deepEqual(why({ nacimiento: '05/04/2013' }, { birth_date: '2013-04-05' }), ['menor_de_edad']);
});

test('desde los 58 años el carnet no tiene que durar 5 años', () => {
  assert.deepEqual(why({ nacimiento: '05/04/1960', expiracion: '01/11/2099' }, { birth_date: '1960-04-05', expiry_date: '2099-11-01' }), []);
  assert.deepEqual(why({ nacimiento: '05/04/1960', expiracion: 'INDEFINIDO' }, { birth_date: '1960-04-05', expiry_date: null }), []);
});

test('número, nombre y textos fijos mal escritos', () => {
  for (const numero of ['12A45S7', '1234', '12345678901']) assert.ok(why({ numero }, { number: numero }).includes('numero_mal_escrito'), numero);
  assert.deepEqual(why({ numero: '1234567-1A' }), []);
  assert.ok(why({ nombres: 'MAR1A R3NEÉ' }).includes('nombre_mal_escrito'));
  assert.ok(why({ nombres: 'maría reneé' }).includes('nombre_mal_escrito'));
  assert.deepEqual(why({ texto_estado: 'ESTADO PLURINACIONAL DE BOLIBIA' }), ['texto_mal_escrito']);
  assert.deepEqual(why({ texto_cedula: 'CÉDULA DE IDENTIDAT' }), ['texto_mal_escrito']);
  assert.deepEqual(why({ rotulos: ['NOMRES:'] }), ['texto_mal_escrito']);
  assert.deepEqual(why({ texto_estado: 'CIONAL DE BOLIVIA', rotulos: ['FECH', 'N°', 'BIO'] }), []);
});

test('datos cambiados encima', () => {
  assert.ok(why({ numero_parejo: 'no' }).includes('numero_disparejo'));
  // El reverso confirma el número: unas cifras que solo «se ven» disparejas no piden otra foto.
  assert.deepEqual(why({ numero_parejo: 'no', mrz: MRZ }), []);
  assert.ok(why({ numero_color: 'azul', mrz: MRZ }).includes('numero_disparejo'));
  assert.ok(why({ numero_color: 'azul' }).includes('numero_disparejo'));
  assert.ok(why({ parche: ['expiracion'] }).includes('dato_tapado_o_reescrito'));
  assert.ok(why({ bandera_colores: 'otros' }).includes('bandera_distinta'));
});

test('el frente contra el reverso', () => {
  assert.deepEqual(why({ mrz: MRZ, numero: '1239567' }, { number: '1239567' }), ['reverso_no_coincide']);
  assert.ok(why({ mrz: MRZ, expiracion: '01/11/2032' }, { expiry_date: '2032-11-01' }).includes('reverso_no_coincide'));
  assert.deepEqual(why({ mrz: [MRZ[0], MRZ[1], 'MAMANI<QUISPE<<JUAN<CARLOS<<<<'] }), ['reverso_no_coincide']);
  // Un error de lectura rompe el dígito de control: no acusa a nadie.
  assert.deepEqual(why({ mrz: ['I<BOL1234568<<4<<<', '0304062F2711014BOL<<0', ''] }), []);
  assert.deepEqual(parseMrz(null), { number: null, birth: null, expiry: null, names: [] });
});

test('dos lecturas distintas de la misma foto: no se lee bien', () => {
  assert.deepEqual(why({ nombres: 'JUANA PONCE' }), ['lectura_insegura']);
  assert.deepEqual(why({ nacimiento: '01/01/2000' }), ['lectura_insegura']);
  assert.deepEqual(why({ nombres: 'MARIA RENE' }), []);
});

test('el carnet anterior lleva los nombres atrás y las fechas con palabras', () => {
  const old = { formato: 'anterior', bandera_colores: 'no_esta', dato_primero: 'no_se_ve', titulo_color: 'negro', rotulos: ['Emitida el', 'Expira el'], serie: 'no_esta', firma: 'no_esta' };
  assert.deepEqual(why({ ...old, nombres: '', apellidos: '', nacimiento: '', emision: '01 de Noviembre de 2022', expiracion: '01 de Noviembre de 2027' }), []);
  assert.deepEqual(why({ ...old, formato: 'nuevo', rotulos: [], nombres: '', apellidos: '', nacimiento: '', emision: '', expiracion: '' }), []);
  assert.equal(printedDate('05 de Abril de 2003'), '2003-04-05');
  assert.equal(printedDate('31/02/2003'), false);
  assert.equal(printedDate('2027-Nov-1'), null);
  assert.equal(distance('NOMRES', 'NOMBRES'), 1);
});

test('junta el aspecto con la coherencia', () => {
  const look = { odd: true, reasons: ['falta_escudo_o_mapa', 'otro'] };
  assert.deepEqual(mergeCheck(look, check()), { odd: true, reasons: ['falta_escudo_o_mapa', 'otro'], hard: false });
  // Reverso correcto: un detalle que no se ve no basta para rechazar un carnet real.
  assert.deepEqual(mergeCheck(look, check({ mrz: MRZ })), { odd: false, reasons: [], hard: false });
  assert.deepEqual(mergeCheck({ odd: true, reasons: ['foto_mal_ubicada'] }, check({ giro: 'al_reves', foto_lado: 'derecha' })).odd, false);
  assert.equal(mergeCheck({ odd: true, reasons: ['foto_mal_ubicada'] }, check({ foto_lado: 'derecha' })).odd, true);
  assert.equal(mergeCheck({ odd: false, reasons: [] }, check({ numero: '?' })).hard, true);
});

test('la respuesta de Gemini se valida', () => {
  const answer = (o) => ({ candidates: [{ content: { parts: [{ text: JSON.stringify(o) }] } }] });
  assert.deepEqual(parseCopy(answer(good)), good);
  assert.equal(parseCopy(answer({ ...good, foto: 'linda' })), null);
  assert.equal(parseCopy(answer({ ...good, mrz: 'x' })), null);
  assert.equal(parseCopy(null), null);
  assert.deepEqual(CHECK_SCHEMA.required, Object.keys(CHECK_SCHEMA.properties));
});
