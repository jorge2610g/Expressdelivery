import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';
import { attemptMessage } from '../_shared/photo_attempts.mjs';
import { photoMessage } from '../_shared/photo_quality.mjs';
import { readPhoto } from '../_shared/photo_quality_reader.ts';

// ¿La foto de perfil está bien sacada? La llama el propio conductor (con JWT) para una foto suya recién subida.
// Responde {ok, accepted, message, wait_minutes}: 5 intentos, 10 minutos de espera y otros 5; nunca pasa a una persona.
// Si está apagado o Gemini no responde, accepted = true: sigue como siempre.
// Con la clave interna de la base (Vault) solo prueba una foto y responde qué vio: no guarda ni decide nada.
// Se despliega sin JWT obligatorio; la sesión se comprueba aquí.
// No compara caras ni aprueba a nadie: eso sigue en driver-auto-approval-run. Las fotos no se escriben en logs.
const cors = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, apikey, content-type, x-client-info',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};
const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors, 'Content-Type': 'application/json' } });

Deno.serve(async (request) => {
  if (request.method === 'OPTIONS') return new Response('ok', { headers: cors });
  if (request.method !== 'POST') return json({ ok: false, error: 'method_not_allowed' }, 405);
  const url = Deno.env.get('SUPABASE_URL');
  const service = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
  if (!url || !service) return json({ ok: false, error: 'not_configured' }, 503);
  const admin = createClient(url, service);
  const token = (request.headers.get('authorization') ?? '').replace(/^Bearer\s+/i, '').trim();
  let path = '';
  try { path = String((await request.json())?.path ?? ''); } catch { /* ruta vacía */ }
  if (token.length >= 32 && !token.includes('.')) {
    const { data: internal } = await admin.rpc('document_review_cron_token_ok_v1', { p_token: token });
    return internal === true ? json({ ok: true, seen: await readPhoto(admin, path) }) : json({ ok: false, error: 'unauthorized' }, 401);
  }
  const { data: auth } = await admin.auth.getUser(token);
  const user = auth?.user?.id;
  if (!user) return json({ ok: false, error: 'unauthorized' }, 401);

  const { data: begin, error } = await admin.rpc('driver_photo_check_begin_v1', { p_user: user, p_path: path });
  if (error || !begin) return json({ ok: false, error: 'begin_failed' }, 503);
  if (begin.reason === 'bad_path') return json({ ok: false, error: 'bad_path' }, 400);
  if (begin.reason === 'disabled') return json({ ok: true, accepted: true, last: false });

  if (begin.reason === 'wait') {
    return json({ ok: true, accepted: false, last: false, wait_minutes: begin.wait_minutes, message: attemptMessage(null, begin) });
  }

  const seen = await readPhoto(admin, path);
  const { data: saved, error: saveError } = await admin.rpc('driver_photo_check_save_v1', {
    p_user: user, p_path: path, p_status: seen.status, p_reasons: seen.reasons,
  });
  if (saveError || !saved) return json({ ok: false, error: 'save_failed' }, 503);
  return json({
    ok: true, accepted: saved.accepted === true, last: false, wait_minutes: saved.wait_minutes ?? 0,
    message: saved.accepted === true ? null : attemptMessage(photoMessage(seen.reasons), saved),
  });
});
