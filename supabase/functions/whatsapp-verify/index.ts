import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

// Envía y comprueba el código de verificación del número por WhatsApp
// (Meta WhatsApp Cloud API). Secretos necesarios en Supabase:
//   WHATSAPP_ACCESS_TOKEN, WHATSAPP_PHONE_NUMBER_ID, WHATSAPP_TEMPLATE_NAME
//   WHATSAPP_TEMPLATE_LANG (opcional, por defecto "es")
// Sin ellos responde 503 not_configured y la app NO bloquea a nadie.
//
// Acciones:
//   send            código al teléfono guardado de la cuenta
//   confirm         comprueba el código del teléfono guardado
//   send_change     código al número NUEVO {phone} (cambio de número)
//   confirm_change  comprueba el código y, solo entonces, guarda el número nuevo
//                   y la verificación juntos (service role)
//
// Límites de costo (valores en app_settings, columnas whatsapp_verify_*):
//   por número 3/24 h, por usuario 10/24 h, global 500/día, 15 fallos de
//   confirmación por usuario/hora. Además: 5 envíos/hora/usuario, 45 s entre
//   envíos y 5 intentos por código. Los contadores salen de
//   whatsapp_verification_events, así que pedir un código nuevo no los reinicia.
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
const DAY_MS = 24 * 60 * 60 * 1000;
const HOUR_MS = 60 * 60 * 1000;

const DEFAULT_LIMITS = {
  perPhoneDay: 3,
  perUserDay: 10,
  globalDay: 500,
  confirmFailHour: 15,
};

async function sha256(text: string): Promise<string> {
  const data = new TextEncoder().encode(text);
  const hash = await crypto.subtle.digest('SHA-256', data);
  return Array.from(new Uint8Array(hash)).map((b) => b.toString(16).padStart(2, '0')).join('');
}

// E.164: solo dígitos (se acepta un "+" inicial y separadores), 8 a 15, sin 0 inicial.
export function normalizePhone(raw: unknown): string | null {
  const digits = String(raw ?? '').replace(/[\s().-]/g, '').replace(/^\+/, '');
  if (!/^[1-9][0-9]{7,14}$/.test(digits)) return null;
  return `+${digits}`;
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

  let body: { action?: string; code?: string; phone?: string } = {};
  try { body = await request.json(); } catch { return json({ ok: false, error: 'bad_json' }, 400); }

  const admin = createClient(url, service);
  const { data: user } = await admin.from('users').select('id, phone').eq('id', userId).maybeSingle();
  const savedPhone = (user?.phone ?? '').toString().trim();
  const action = body.action;
  const isChange = action === 'send_change' || action === 'confirm_change';

  if (!['send', 'confirm', 'send_change', 'confirm_change'].includes(action ?? '')) {
    return json({ ok: false, error: 'unknown_action' }, 400);
  }

  // Número sobre el que se opera: el guardado, o el nuevo en un cambio.
  let phone: string;
  if (isChange) {
    const next = normalizePhone(body.phone);
    if (!next) return json({ ok: false, error: 'invalid_phone' }, 400);
    phone = next;
    if (savedPhone && savedPhone.replace(/\D/g, '') === next.slice(1)) {
      return json({ ok: false, error: 'same_phone' }, 400);
    }
    // Pasajero y conductor cambian su número igual: código por WhatsApp al número nuevo.
    // Un número que ya es de otra cuenta nunca se puede asignar: no se gasta un envío.
    const { data: taken } = await admin
      .from('users')
      .select('id')
      .neq('id', userId)
      .in('phone', [next, next.slice(1)])
      .limit(1);
    if ((taken?.length ?? 0) > 0) return json({ ok: false, error: 'phone_in_use' }, 409);
  } else {
    if (!savedPhone) return json({ ok: false, error: 'no_phone' }, 400);
    const own = normalizePhone(savedPhone);
    if (!own) return json({ ok: false, error: 'invalid_phone' }, 400);
    phone = savedPhone;
  }
  const to = phone.replace(/[^\d]/g, '');
  const purpose = isChange ? 'change' : 'verify';

  const { data: settings } = await admin
    .from('app_settings')
    .select('whatsapp_verify_max_per_phone_day, whatsapp_verify_max_per_user_day, whatsapp_verify_max_global_day, whatsapp_verify_max_confirm_fail_hour')
    .eq('id', true)
    .maybeSingle();
  const limits = {
    perPhoneDay: settings?.whatsapp_verify_max_per_phone_day ?? DEFAULT_LIMITS.perPhoneDay,
    perUserDay: settings?.whatsapp_verify_max_per_user_day ?? DEFAULT_LIMITS.perUserDay,
    globalDay: settings?.whatsapp_verify_max_global_day ?? DEFAULT_LIMITS.globalDay,
    confirmFailHour: settings?.whatsapp_verify_max_confirm_fail_hour ?? DEFAULT_LIMITS.confirmFailHour,
  };

  const countEvents = async (kinds: string[], sinceMs: number, filter: { phone?: string; user?: string } = {}) => {
    let q = admin
      .from('whatsapp_verification_events')
      .select('id', { count: 'exact', head: true })
      .in('kind', kinds)
      .gte('created_at', new Date(Date.now() - sinceMs).toISOString());
    if (filter.phone) q = q.eq('phone', filter.phone);
    if (filter.user) q = q.eq('user_id', filter.user);
    const { count } = await q;
    return count ?? 0;
  };

  if (action === 'send' || action === 'send_change') {
    // Verificación apagada para la zona de la cuenta (interruptor por alcance: entorno + país + zona;
    // sin regla = apagado): no se envía nada a Meta, así no se paga ningún mensaje.
    const [normalOn, criticalOn] = await Promise.all([
      admin.rpc('feature_switch_enabled_v1', { p_key: 'whatsapp_verification_enabled', p_user: userId }),
      admin.rpc('feature_switch_enabled_v1', { p_key: 'whatsapp_verification_critical_enabled', p_user: userId }),
    ]);
    const verificationOn = normalOn.data === true || criticalOn.data === true;
    if (!verificationOn) {
      // Cambio de número donde la verificación está apagada: se aplica directo, sin código.
      if (action === 'send_change') {
        const stamp = new Date().toISOString();
        const { error: directError } = await admin
          .from('users')
          .update({ phone, whatsapp_verified_at: null, whatsapp_verified_phone: null, updated_at: stamp })
          .eq('id', userId);
        if (directError) {
          if (directError.code === '23505') return json({ ok: false, error: 'phone_in_use' }, 409);
          console.error('whatsapp direct change failed', directError.message);
          return json({ ok: false, error: 'save_failed' }, 500);
        }
        return json({ ok: true, applied: true, phone });
      }
      return json({ ok: false, error: 'verification_off' }, 403);
    }

    // Bolivia OTP cutover. Do not change the sender for other countries or other test accounts.
    // Sender scope is based on the authenticated account's server-owned binding.
    let useBoliviaSender = false;
    if (/^591[0-9]{8}$/.test(to)) {
      const { data: environment, error: environmentError } = await admin.rpc(
        'feature_switch_env_v1', { p_user: userId },
      );
      if (environmentError) return json({ ok: false, error: 'not_configured' }, 503);
      useBoliviaSender = environment === 'production'
        || (environment === 'preview' && action === 'send' && to === '59157657165');
    }
    // Chile (+56 y 9 dígitos) sale por el número chileno de la misma cuenta de WhatsApp.
    // Los demás países siguen con el número general de los secretos.
    const useChileSender = /^56[0-9]{9}$/.test(to);
    const directPhoneId = useBoliviaSender
      ? '1582254808296363'
      : useChileSender ? '1254852494386527' : null;
    const token = Deno.env.get(directPhoneId ? 'EXPRESS_WA_DIRECT_ACCESS_TOKEN' : 'WHATSAPP_ACCESS_TOKEN');
    const phoneId = directPhoneId ?? Deno.env.get('WHATSAPP_PHONE_NUMBER_ID');
    const template = directPhoneId ? 'express_codigo_verificacion' : Deno.env.get('WHATSAPP_TEMPLATE_NAME');
    if (!token || !phoneId || !template) return json({ ok: false, error: 'not_configured' }, 503);

    const now = Date.now();
    const { data: recent } = await admin
      .from('whatsapp_verification_codes')
      .select('created_at')
      .eq('user_id', userId)
      .gte('created_at', new Date(now - HOUR_MS).toISOString())
      .order('created_at', { ascending: false });
    if ((recent?.length ?? 0) >= MAX_PER_HOUR) return json({ ok: false, error: 'too_many' }, 429);
    const last = recent?.[0]?.created_at ? new Date(recent[0].created_at).getTime() : 0;
    if (now - last < RESEND_GAP_MS) {
      return json({ ok: false, error: 'wait', retry_after: Math.ceil((RESEND_GAP_MS - (now - last)) / 1000) }, 429);
    }

    const sendKinds = ['send'];
    if ((await countEvents(sendKinds, DAY_MS, { phone: to })) >= limits.perPhoneDay) {
      return json({ ok: false, error: 'phone_daily_limit' }, 429);
    }
    if ((await countEvents(sendKinds, DAY_MS, { user: userId })) >= limits.perUserDay) {
      return json({ ok: false, error: 'user_daily_limit' }, 429);
    }
    if ((await countEvents(sendKinds, DAY_MS)) >= limits.globalDay) {
      // Se registra una sola vez por día cuando se alcanza el tope global.
      if ((await countEvents(['global_cap'], DAY_MS)) === 0) {
        await admin.from('whatsapp_verification_events').insert({ user_id: userId, kind: 'global_cap', phone: null });
        console.error('whatsapp-verify: tope global diario alcanzado', limits.globalDay);
      }
      return json({ ok: false, error: 'global_daily_limit' }, 429);
    }

    // El envío se cuenta antes de llamar a Meta: un fallo no permite reintentar sin límite.
    await admin.from('whatsapp_verification_events').insert({ user_id: userId, kind: 'send', phone: to });

    const buf = new Uint32Array(1);
    crypto.getRandomValues(buf);
    const code = String(buf[0] % 1000000).padStart(6, '0');
    const lang = directPhoneId ? 'es' : (Deno.env.get('WHATSAPP_TEMPLATE_LANG') ?? 'es');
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
      purpose,
      code_hash: await sha256(`${userId}:${phone}:${code}`),
      expires_at: new Date(now + CODE_TTL_MS).toISOString(),
    });
    return json({ ok: true, resend_in: Math.ceil(RESEND_GAP_MS / 1000) });
  }

  // confirm / confirm_change
  const code = (body.code ?? '').replace(/\D/g, '');
  if (code.length !== 6) return json({ ok: false, error: 'bad_code' }, 400);

  // Tope de fallos por usuario/hora, aparte del límite por código.
  if ((await countEvents(['confirm_fail'], HOUR_MS, { user: userId })) >= limits.confirmFailHour) {
    return json({ ok: false, error: 'too_many' }, 429);
  }

  const { data: row } = await admin
    .from('whatsapp_verification_codes')
    .select('id, phone, code_hash, attempts, expires_at, purpose')
    .eq('user_id', userId)
    .eq('purpose', purpose)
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
    await admin.from('whatsapp_verification_events').insert({
      user_id: userId,
      kind: 'confirm_fail',
      phone: phone.replace(/[^\d]/g, ''),
    });
    return json({ ok: false, error: 'wrong_code', attempts_left: MAX_ATTEMPTS - row.attempts - 1 }, 400);
  }
  const stamp = new Date().toISOString();
  await admin.from('whatsapp_verification_codes').update({ consumed_at: stamp }).eq('id', row.id);
  const patch = isChange
    ? { phone, whatsapp_verified_at: stamp, whatsapp_verified_phone: phone, updated_at: stamp }
    : { whatsapp_verified_at: stamp, whatsapp_verified_phone: phone };
  const { error: updateError } = await admin.from('users').update(patch).eq('id', userId);
  if (updateError) {
    if (updateError.code === '23505') return json({ ok: false, error: 'phone_in_use' }, 409);
    console.error('whatsapp confirm update failed', updateError.message);
    return json({ ok: false, error: 'save_failed' }, 500);
  }
  return json({ ok: true, phone });
});
