import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';
import { nameFingerprints, nameTokens, normalizeReadNumber, numberFingerprint } from '../document-review-run/document_logic.mjs';
import { readEvaluation, socureConfig, webhookEnvironments } from '../_shared/socure.mjs';

// Webhook de Socure RiskOS para sandbox y producción (se despliega con --no-verify-jwt; la autenticación
// es «Bearer Auth» o `?token=`, igual a SOCURE_WEBHOOK_TOKEN o SOCURE_WEBHOOK_TOKEN_PROD).
// El token dice el entorno y solo puede tocar verificaciones creadas en ese entorno. No confía en la
// notificación: vuelve a consultar GET /api/evaluation/{eval_id} con la clave de ese entorno.
// No guarda fotos, nombres ni números: huellas HMAC (DOCUMENT_HASH_PEPPER), vencimiento y decisión.
const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { 'Content-Type': 'application/json' } });

Deno.serve(async (request) => {
  if (request.method !== 'POST') return json({ ok: false, error: 'method_not_allowed' }, 405);

  const env = (name: string) => Deno.env.get(name);
  const bearer = (request.headers.get('authorization') ?? '').replace(/^Bearer\s+/i, '').trim();
  const queryToken = (new URL(request.url).searchParams.get('token') ?? '').trim();
  const allowed: string[] = webhookEnvironments([bearer, queryToken], env);
  if (allowed.length === 0) return json({ ok: false, error: 'unauthorized' }, 401);

  const url = Deno.env.get('SUPABASE_URL');
  const service = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
  if (!url || !service) return json({ ok: false, error: 'not_configured' }, 503);

  let payload: any = {};
  try { payload = await request.json(); } catch { return json({ ok: true, ignored: 'bad_json' }); }
  const event = payload?.event_type ?? payload?.eventName ?? payload?.event;
  if (event !== undefined && event !== 'evaluation_completed') return json({ ok: true, ignored: 'event' });
  const evalId = payload?.data?.eval_id ?? payload?.eval_id;
  if (typeof evalId !== 'string' || !/^[A-Za-z0-9-]{8,80}$/.test(evalId)) {
    return json({ ok: true, ignored: 'no_eval_id' });
  }

  const admin = createClient(url, service);
  const { data: row } = await admin
    .from('socure_docv_checks')
    .select('id, user_id, environment')
    .eq('eval_id', evalId)
    .maybeSingle();
  // Si los dos tokens son iguales, decide el entorno guardado de la evaluación.
  if (!row || !allowed.includes(row.environment)) return json({ ok: true, ignored: 'unknown_eval' });
  const config = socureConfig(row.environment, env);
  if (!config) return json({ ok: false, error: 'not_configured' }, 503);

  let evaluation: any;
  try {
    const res = await fetch(`${config.baseUrl}/api/evaluation/${encodeURIComponent(evalId)}`, {
      headers: { Authorization: `Bearer ${config.apiKey}`, Accept: 'application/json' },
    });
    if (!res.ok) {
      console.error('socure webhook fetch failed', row.environment, res.status);
      return json({ ok: false, error: 'fetch_failed' }, 503); // Socure reintenta
    }
    evaluation = await res.json();
  } catch (e) {
    console.error('socure webhook fetch error', e instanceof Error ? e.name : 'unknown');
    return json({ ok: false, error: 'fetch_failed' }, 503);
  }
  if (evaluation?.eval_id !== evalId || evaluation?.eval_status !== 'evaluation_completed') {
    return json({ ok: true, ignored: 'not_completed' });
  }

  const { data: user } = await admin.from('users').select('full_name').eq('id', row.user_id).maybeSingle();
  const stamp = new Date().toISOString();
  const result = readEvaluation(evaluation, {
    environment: row.environment,
    accountName: user?.full_name,
    today: stamp.slice(0, 10),
  });
  const pepper = Deno.env.get('DOCUMENT_HASH_PEPPER') ?? '';
  const number = result.number ? normalizeReadNumber(result.number, null, 'CL') : null;
  const { error } = await admin
    .from('socure_docv_checks')
    .update({
      status: result.status,
      review_reason: result.reason,
      decision: typeof evaluation?.decision === 'string' ? evaluation.decision : null,
      number_hmac: number?.core ? await numberFingerprint(number.core, 'CL', pepper) : null,
      name_token_hashes: result.name ? await nameFingerprints(nameTokens(result.name, ''), pepper) : null,
      document_expires_on: result.expiresOn,
      number_match: null,
      number_match_sig: null,
      completed_at: stamp,
      updated_at: stamp,
    })
    .eq('id', row.id);
  if (error) {
    console.error('socure webhook save failed', error.message);
    return json({ ok: false, error: 'save_failed' }, 503);
  }
  // La aprobación automática vuelve a mirar el caso (si los documentos ya están enviados).
  try {
    const res = await fetch(`${url}/functions/v1/driver-auto-approval-run`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${service}` },
      body: JSON.stringify({ driver_id: row.user_id }),
    });
    await res.body?.cancel();
  } catch { /* el siguiente envío de documentos la vuelve a pedir */ }
  return json({ ok: true });
});
