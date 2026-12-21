import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

// Webhook de Socure RiskOS (verify_jwt = false: se despliega con --no-verify-jwt; la
// autenticación es el parámetro ?token= igual al secreto SOCURE_WEBHOOK_TOKEN).
// Secretos: SOCURE_API_KEY, SOCURE_WEBHOOK_TOKEN, SOCURE_BASE_URL (opcional).
// No confía en el contenido de la notificación para decidir: toma eval_id y vuelve a consultar
// GET /api/evaluation/{eval_id} con la clave de API; solo esa decisión se guarda.
// Responde 200 con token válido (Socure no reintenta en bucle) y 401 si no.
const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { 'Content-Type': 'application/json' },
  });

const DEFAULT_BASE_URL = 'https://riskos.sandbox.socure.com';

function timingSafeEqual(a: string, b: string) {
  const left = new TextEncoder().encode(a);
  const right = new TextEncoder().encode(b);
  let diff = left.length ^ right.length;
  const length = Math.max(left.length, right.length);
  for (let i = 0; i < length; i++) {
    diff |= (left[i] ?? 0) ^ (right[i] ?? 0);
  }
  return diff === 0;
}

export function statusForDecision(decision: unknown): 'accepted' | 'rejected' | 'review' {
  const d = String(decision ?? '').toUpperCase();
  if (d === 'ACCEPT') return 'accepted';
  if (d === 'REJECT') return 'rejected';
  return 'review';
}

Deno.serve(async (request) => {
  if (request.method !== 'POST') return json({ ok: false, error: 'method_not_allowed' }, 405);

  // trim(): el cuadro de secretos de Supabase admite saltos de línea al final.
  const expected = (Deno.env.get('SOCURE_WEBHOOK_TOKEN') ?? '').trim();
  // Acepta la contraseña en `?token=` o como «Bearer Auth» de Socure (Authorization: Bearer).
  const bearer = (request.headers.get('authorization') ?? '').replace(/^Bearer\s+/i, '').trim();
  const queryToken = (new URL(request.url).searchParams.get('token') ?? '').trim();
  // Socure agrega unos pocos caracteres alrededor de la ficha (siempre +3 en las pruebas):
  // se acepta si la ficha configurada aparece entera dentro, con como mucho 8 extra.
  const bearerIndex = expected.length >= 20 && bearer.length - expected.length <= 8
    ? bearer.indexOf(expected)
    : -1;
  const bearerWrapped = bearerIndex >= 0;
  const ok = !!expected && (
    (!!queryToken && timingSafeEqual(queryToken, expected)) ||
    (!!bearer && timingSafeEqual(bearer, expected)) ||
    bearerWrapped
  );
  if (bearerWrapped && bearer.length !== expected.length) {
    // Solo los caracteres que agrega Socure, nunca la ficha.
    console.log('socure webhook bearer extra', JSON.stringify({
      index: bearerIndex,
      before: bearer.slice(0, bearerIndex),
      after: bearer.slice(bearerIndex + expected.length),
    }));
  }
  if (!ok) {
    // Diagnóstico sin valores: solo largos, nunca la contraseña.
    console.warn('socure webhook unauthorized', JSON.stringify({
      expected_len: expected.length,
      query_len: queryToken.length,
      bearer_len: bearer.length,
      has_auth_header: request.headers.has('authorization'),
    }));
    return json({ ok: false, error: 'unauthorized' }, 401);
  }

  const url = Deno.env.get('SUPABASE_URL');
  const service = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
  const apiKey = Deno.env.get('SOCURE_API_KEY');
  if (!url || !service || !apiKey) {
    console.error('socure webhook: not configured');
    return json({ ok: true, ignored: 'not_configured' });
  }
  const baseUrl = (Deno.env.get('SOCURE_BASE_URL') ?? DEFAULT_BASE_URL).replace(/\/+$/, '');

  let payload: any = {};
  try { payload = await request.json(); } catch { return json({ ok: true, ignored: 'bad_json' }); }

  const event = payload?.eventName ?? payload?.type ?? payload?.event ?? payload?.event_type ?? payload?.eventType
    ?? payload?.data?.eval_status;
  if (event !== undefined && event !== 'evaluation_completed') {
    return json({ ok: true, ignored: 'event' });
  }
  const evalId = payload?.data?.eval_id ?? payload?.eval_id;
  if (typeof evalId !== 'string' || !/^[A-Za-z0-9-]{8,80}$/.test(evalId)) {
    return json({ ok: true, ignored: 'no_eval_id' });
  }

  const admin = createClient(url, service);
  const { data: row } = await admin
    .from('socure_docv_checks')
    .select('id')
    .eq('eval_id', evalId)
    .maybeSingle();
  if (!row) return json({ ok: true, ignored: 'unknown_eval' });

  // Fuente de verdad: la evaluación consultada directamente a Socure.
  let evaluation: any;
  try {
    const res = await fetch(`${baseUrl}/api/evaluation/${encodeURIComponent(evalId)}`, {
      headers: { Authorization: `Bearer ${apiKey}`, Accept: 'application/json' },
    });
    if (!res.ok) {
      console.error('socure webhook fetch failed', res.status);
      return json({ ok: true, ignored: 'fetch_failed' });
    }
    evaluation = await res.json();
  } catch (e) {
    console.error('socure webhook fetch error', e instanceof Error ? e.message : 'unknown');
    return json({ ok: true, ignored: 'fetch_failed' });
  }

  if (evaluation?.eval_status !== 'evaluation_completed') {
    return json({ ok: true, ignored: 'not_completed' });
  }

  const stamp = new Date().toISOString();
  const tags = Array.isArray(evaluation?.tags)
    ? evaluation.tags.filter((t: unknown) => typeof t === 'string').slice(0, 20)
    : null;
  const { error } = await admin
    .from('socure_docv_checks')
    .update({
      status: statusForDecision(evaluation?.decision),
      decision: typeof evaluation?.decision === 'string' ? evaluation.decision : null,
      raw_tags: tags,
      completed_at: stamp,
      updated_at: stamp,
    })
    .eq('id', row.id);
  if (error) console.error('socure webhook save failed', error.message);
  return json({ ok: true });
});
