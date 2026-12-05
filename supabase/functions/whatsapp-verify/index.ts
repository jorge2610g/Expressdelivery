import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

// Envía y comprueba el código de verificación del número por WhatsApp
// (Meta WhatsApp Cloud API). Secretos necesarios en Supabase:
//   WHATSAPP_ACCESS_TOKEN, WHATSAPP_PHONE_NUMBER_ID, WHATSAPP_TEMPLATE_NAME
//   WHATSAPP_TEMPLATE_LANG (opcional, por defecto "es")
// Sin ellos responde 503 not_configured y la app NO bloquea a nadie.
const cors = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, apikey, content-type, x-client-info',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};
const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { ...cors, 'Content-Type': 'application/json' },
  });

const CODE_TTL_MS = 10 * 60 * 1000;
const RESEND_GAP_MS = 45 * 1000;
const MAX_PER_HOUR = 5;
const MAX_ATTEMPTS = 5;

async function sha256(text: string): Promise<string> {
  const data = new TextEncoder().encode(text);
  const hash = await crypto.subtle.digest('SHA-256', data);
  return Array.from(new Uint8Array(hash)).map((b) => b.toString(16).padStart(2, '0')).join('');
}

Deno.serve(async (request) => {
  if (request.method === 'OPTIONS') return new Response('ok', { headers: cors });
  if (request.method !== 'POST') return json({ ok: false, error: 'method_not_allowed' }, 405);

  const url = Deno.env.get('SUPABASE_URL');
  const anon = Deno.env.get('SUPABASE_ANON_KEY');
  const service = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
  if (!url || !anon || !service) return json({ ok: false, error: 'not_configured' }, 503);

  const authHeader = request.headers.get('authorization') ?? '';
  const userClient = createClient(url, anon, { global: { headers: { Authorization: authHeader } } });
  const { data: auth } = await userClient.auth.getUser();
  const userId = auth?.user?.id;
  if (!userId) return json({ ok: false, error: 'unauthorized' }, 401);

  let body: { action?: string; code?: string } = {};
  try { body = await request.json(); } catch { return json({ ok: false, error: 'bad_json' }, 400); }

  const admin = createClient(url, service);
  const { data: user } = await admin.from('users').select('id, phone').eq('id', userId).maybeSingle();
  const phone = (user?.phone ?? '').toString().trim();
  if (!phone) return json({ ok: false, error: 'no_phone' }, 400);
  const to = phone.replace(/[^\d]/g, '');

  if (body.action === 'send') {
    const token = Deno.env.get('WHATSAPP_ACCESS_TOKEN');
    const phoneId = Deno.env.get('WHATSAPP_PHONE_NUMBER_ID');
    const template = Deno.env.get('WHATSAPP_TEMPLATE_NAME');
    if (!token || !phoneId || !template) return json({ ok: false, error: 'not_configured' }, 503);

    const now = Date.now();
    const { data: recent } = await admin
      .from('whatsapp_verification_codes')
      .select('created_at')
      .eq('user_id', userId)
      .gte('created_at', new Date(now - 60 * 60 * 1000).toISOString())
      .order('created_at', { ascending: false });
    if ((recent?.length ?? 0) >= MAX_PER_HOUR) return json({ ok: false, error: 'too_many' }, 429);
    const last = recent?.[0]?.created_at ? new Date(recent[0].created_at).getTime() : 0;
    if (now - last < RESEND_GAP_MS) {
      return json({ ok: false, error: 'wait', retry_after: Math.ceil((RESEND_GAP_MS - (now - last)) / 1000) }, 429);
    }

    const buf = new Uint32Array(1);
    crypto.getRandomValues(buf);
    const code = String(buf[0] % 1000000).padStart(6, '0');
    const lang = Deno.env.get('WHATSAPP_TEMPLATE_LANG') ?? 'es';
    const res = await fetch(`https://graph.facebook.com/v21.0/${phoneId}/messages`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${token}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({
        messaging_product: 'whatsapp',
        to,
        type: 'template',
        template: {
          name: template,
          language: { code: lang },
          components: [
            { type: 'body', parameters: [{ type: 'text', text: code }] },
            { type: 'button', sub_type: 'url', index: '0', parameters: [{ type: 'text', text: code }] },
          ],
        },
      }),
    });
    if (!res.ok) {
      console.error('whatsapp send failed', res.status, (await res.text()).slice(0, 300));
      return json({ ok: false, error: 'send_failed' }, 502);
    }
    await admin.from('whatsapp_verification_codes').insert({
      user_id: userId,
      phone,
      code_hash: await sha256(`${userId}:${phone}:${code}`),
      expires_at: new Date(now + CODE_TTL_MS).toISOString(),
    });
    return json({ ok: true, resend_in: Math.ceil(RESEND_GAP_MS / 1000) });
  }

  if (body.action === 'confirm') {
    const code = (body.code ?? '').replace(/\D/g, '');
    if (code.length !== 6) return json({ ok: false, error: 'bad_code' }, 400);
    const { data: row } = await admin
      .from('whatsapp_verification_codes')
      .select('id, phone, code_hash, attempts, expires_at')
      .eq('user_id', userId)
      .is('consumed_at', null)
      .order('created_at', { ascending: false })
      .limit(1)
      .maybeSingle();
    if (!row || row.phone !== phone || new Date(row.expires_at).getTime() < Date.now()) {
      return json({ ok: false, error: 'expired' }, 400);
    }
    if (row.attempts >= MAX_ATTEMPTS) return json({ ok: false, error: 'too_many' }, 429);
    if (row.code_hash !== (await sha256(`${userId}:${phone}:${code}`))) {
      await admin.from('whatsapp_verification_codes').update({ attempts: row.attempts + 1 }).eq('id', row.id);
      return json({ ok: false, error: 'wrong_code', attempts_left: MAX_ATTEMPTS - row.attempts - 1 }, 400);
    }
    const stamp = new Date().toISOString();
    await admin.from('whatsapp_verification_codes').update({ consumed_at: stamp }).eq('id', row.id);
    await admin.from('users').update({ whatsapp_verified_at: stamp, whatsapp_verified_phone: phone }).eq('id', userId);
    return json({ ok: true });
  }

  return json({ ok: false, error: 'unknown_action' }, 400);
});
