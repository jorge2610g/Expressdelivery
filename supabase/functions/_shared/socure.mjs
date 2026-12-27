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
  const out = { status: 'review', reason: null, name: null, number: null, expiresOn: null };
  const decision = String(evaluation?.decision ?? '').toUpperCase();
  const dv = documentVerification(evaluation);
  const data = dv?.documentData ?? null;
  const module = String(dv?.decision?.value ?? '').toLowerCase();
  if (data) {
    out.name = `${data.firstName ?? ''} ${data.surName ?? ''}`.trim() || String(data.fullName ?? '').trim() || null;
    out.number = String(data.documentNumber ?? '').trim() || null;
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
