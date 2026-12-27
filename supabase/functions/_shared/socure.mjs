// Reglas puras de Socure RiskOS DocV (sin red ni base de datos).
// Documentación: help.socure.com/riskos (POST /api/evaluation, GET /api/evaluation/{eval_id},
// webhook `evaluation_completed`; datos leídos en data_enrichments[].response.documentVerification).

const SANDBOX_URL = 'https://riskos.sandbox.socure.com';
const PRODUCTION_URL = 'https://riskos.socure.com';

const secret = (env, name) => String(env(name) ?? '').trim();

// Claves de un entorno. Producción nunca cae al sandbox: si falta algo, null.
export function socureConfig(environment, env) {
  const suffix = environment === 'production' ? '_PROD' : environment === 'preview' ? '' : null;
  if (suffix === null) return null;
  const apiKey = secret(env, `SOCURE_API_KEY${suffix}`);
  const workflow = secret(env, `SOCURE_WORKFLOW_NAME${suffix}`);
  if (!apiKey || !workflow) return null;
  return { apiKey, workflow, baseUrl: suffix ? PRODUCTION_URL : SANDBOX_URL };
}

export function timingSafeEqual(a, b) {
  const left = new TextEncoder().encode(a);
  const right = new TextEncoder().encode(b);
  let diff = left.length ^ right.length;
  const length = Math.max(left.length, right.length);
  for (let i = 0; i < length; i++) diff |= (left[i] ?? 0) ^ (right[i] ?? 0);
  return diff === 0;
}

// Entornos cuyo token de webhook coincide con alguno de los presentados (pueden ser los dos).
export function webhookEnvironments(presented, env) {
  return [['preview', 'SOCURE_WEBHOOK_TOKEN'], ['production', 'SOCURE_WEBHOOK_TOKEN_PROD']]
    .filter(([, name]) => {
      const expected = secret(env, name);
      let ok = false;
      for (const value of presented) {
        if (expected && value && timingSafeEqual(value, expected)) ok = true;
      }
      return ok;
    })
    .map(([environment]) => environment);
}

export function extractCaptureUrl(evaluation) {
  const list = Array.isArray(evaluation?.data_enrichments) ? evaluation.data_enrichments : [];
  for (const item of list) {
    const data = item?.response?.data;
    if (typeof data?.url === 'string' && data.url.startsWith('https://')) return data.url;
    if (typeof data?.docvTransactionToken === 'string' && data.docvTransactionToken) {
      return `https://verify.socure.com/#/dv/${encodeURIComponent(data.docvTransactionToken)}`;
    }
  }
  return null;
}

export function documentVerification(evaluation) {
  const list = Array.isArray(evaluation?.data_enrichments) ? evaluation.data_enrichments : [];
  for (const item of list) {
    if (item?.response?.documentVerification) return item.response.documentVerification;
  }
  return null;
}

const words = (s) => String(s ?? '').normalize('NFD').replace(/[\u0300-\u036f]/g, '')
  .toUpperCase().split(/[^A-Z]+/).filter((w) => w.length >= 3);

// ¿El nombre del documento contradice el de la cuenta? La cuenta suele llevar menos nombres que el carnet:
// casi todas sus palabras tienen que estar en el documento.
export function nameContradicts(documentName, accountName) {
  const doc = words(documentName);
  const account = words(accountName);
  if (doc.length === 0 || account.length === 0) return true;
  const hits = account.filter((w) => doc.includes(w)).length;
  return hits < Math.min(2, account.length, doc.length) || hits / account.length < 0.6;
}

const isoDay = (v) => (/^\d{4}-\d{2}-\d{2}$/.test(String(v ?? '')) ? String(v) : null);

// Resultado final de una evaluación ya terminada.
// status: accepted | rejected | review | error (error = no llegó a verificar nada: se puede repetir).
export function readEvaluation(evaluation, { environment, accountName, today }) {
  const out = { status: 'review', reason: null, name: null, number: null, numbers: [], data: null, expiresOn: null };
  const decision = String(evaluation?.decision ?? '').toUpperCase();
  const dv = documentVerification(evaluation);
  const data = dv?.documentData ?? null;
  const module = String(dv?.decision?.value ?? '').toLowerCase();
  if (data) {
    out.data = data;
    out.name = `${data.firstName ?? ''} ${data.surName ?? ''}`.trim() || String(data.fullName ?? '').trim() || null;
    // En Chile «documentNumber» puede ser el número de serie; el RUT vendría en «personalNumber».
    out.numbers = [data.personalNumber, data.documentNumber].map((v) => String(v ?? '').trim()).filter(Boolean);
    out.number = out.numbers.at(-1) ?? null;
    out.expiresOn = isoDay(data.expirationDate);
  }
  // Un resultado del otro entorno nunca sirve.
  const ran = String(evaluation?.environment_name ?? '').toLowerCase();
  if (ran && ran !== (environment === 'production' ? 'production' : 'sandbox')) {
    return { ...out, reason: 'environment' };
  }
  if (decision === 'RESUBMIT' || (decision === 'REJECT' && (!dv || module === 'resubmit'))) {
    return { ...out, status: 'error', reason: 'incomplete' };
  }
  if (decision === 'REJECT') return { ...out, status: 'rejected' };
  if (decision !== 'ACCEPT') return out;
  const country = String(dv?.documentType?.country ?? '').toUpperCase();
  if (country && country !== 'CHL' && country !== 'CL') return { ...out, reason: 'country' };
  if (!out.name || !out.number) return { ...out, reason: 'data_missing' };
  if (out.expiresOn && today && out.expiresOn < today) return { ...out, reason: 'expired' };
  if (nameContradicts(out.name, accountName)) return { ...out, reason: 'name' };
  return { ...out, status: 'accepted' };
}

// El primer número que es un RUT válido; si ninguno lo es, el del documento (irá a revisión al no coincidir).
export function pickRut(numbers, isRut) {
  return numbers.find((n) => isRut(n)) ?? numbers.at(-1) ?? null;
}

// Todos los textos de los datos del documento, con su ruta.
function texts(value, path = '', depth = 0) {
  if (typeof value === 'string' || typeof value === 'number') return [[path, String(value)]];
  if (!value || typeof value !== 'object' || depth > 7) return [];
  return Object.entries(value).flatMap(([key, v]) => texts(v, path ? `${path}.${key}` : key, depth + 1));
}

// El RUT del titular, o null si no viene claro. «documentNumber» suele ser el número de serie de la tarjeta (y uno
// de cada once parece un RUT válido): solo vale si está escrito como RUT. Busca en el número personal, en las líneas
// del reverso (MRZ), en el enlace del código de barras y en lo escrito con guion.
export function findRut(data, isRut) {
  const all = texts(data);
  const format = (raw) => {
    const n = String(raw).toUpperCase().replace(/[^0-9K]/g, '');
    const rut = `${n.slice(0, -1)}-${n.slice(-1)}`;
    return /^[1-9]\d{6,7}-[0-9K]$/.test(rut) && isRut(rut) === true ? rut : null;
  };
  const search = (pattern, keep = () => true) => {
    for (const [path, text] of all) {
      if (!keep(path)) continue;
      for (const m of text.toUpperCase().matchAll(pattern)) {
        const rut = format(m[1]);
        if (rut) return rut;
      }
    }
    return null;
  };
  return search(/^\s*([\d.]{7,10}[\s<-]*[\dK])[\s<]*$/g,
    (path) => /(personal|national|optional|identification)[a-z_]*\d?$|(^|[._])(run|rut)$/i.test(path) && !/type$/i.test(path))
    ?? search(/\d{7}[MFX<]\d{7}[A-Z<]{3}(\d{7,8}<?[\dK])(?!\d)/g)
    ?? search(/\bRU[NT]\W{1,3}([\d.]{7,10}-?[\dK])(?![\dK])/g)
    ?? search(/(?<![\d.])(\d{1,2}\.?\d{3}\.?\d{3}-[\dK])(?![\dA-Z])/g);
}

// RUT leído por Gemini en las fotos que Socure ya aprobó (`read`: parseGeminiResponse). Solo si es seguro: un carnet
// de Chile, con el nombre que leyó Socure y un RUT válido.
export function rutFromReading(read, socureName, isRut) {
  const d = read?.ok ? read.data : null;
  if (!d?.is_identity_document || d.country !== 'CL' || !['cedula_identidad', 'cedula_extranjero'].includes(d.document_type)) return null;
  if (!(d.confidence.number >= 0.8) || nameContradicts(`${d.given_names ?? ''} ${d.surnames ?? ''}`, socureName)) return null;
  return findRut({ personalNumber: d.number }, isRut);
}

export const PHOTO_SLOTS = ['front', 'back', 'selfie'];
export const MAX_ZIP_BYTES = 40 * 1024 * 1024;
export const MAX_PHOTO_BYTES = 12 * 1024 * 1024;

const slotOf = (name) => {
  const match = /^user_uploaded\/document_verification\/([^/]+)$/.exec(name);
  if (!match) return null;
  return /selfie/i.test(match[1]) ? 'selfie' : /front/i.test(match[1]) ? 'front' : /back/i.test(match[1]) ? 'back' : null;
};

// ¿Merece la pena descomprimir este archivo del ZIP de Socure? (`GET /api/evaluation/{eval_id}/documents`)
export const wantedPhoto = (file) => slotOf(file.name) !== null && file.originalSize <= MAX_PHOTO_BYTES;

export function imageType(bytes) {
  if (bytes?.[0] === 0xff && bytes[1] === 0xd8 && bytes[2] === 0xff) return 'image/jpeg';
  if (bytes?.[0] === 0x89 && bytes[1] === 0x50 && bytes[2] === 0x4e && bytes[3] === 0x47) return 'image/png';
  return null;
}

// Fotos del ZIP ya descomprimido: hacen falta las tres; si falta alguna, null (fotos a mano).
export function pickPhotos(files) {
  const out = {};
  for (const name of Object.keys(files).sort((a, b) => a.localeCompare(b, 'en', { numeric: true }))) {
    const slot = slotOf(name);
    const type = slot && files[name].length <= MAX_PHOTO_BYTES ? imageType(files[name]) : null;
    if (type) out[slot] = { bytes: files[name], type }; // la última captura gana
  }
  return PHOTO_SLOTS.every((slot) => out[slot]) ? out : null;
}
