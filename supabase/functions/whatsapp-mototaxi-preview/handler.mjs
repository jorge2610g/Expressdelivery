const encoder = new TextEncoder();
const expectedPhone = '1582254808296363';
const expectedAccount = '1823862745472643';
const officialWeb = 'https://expressviajes.online/';

async function verified(raw, signature, secret) {
  if (!secret || !/^sha256=[a-f0-9]{64}$/i.test(signature)) return false;
  const key = await crypto.subtle.importKey(
    'raw', encoder.encode(secret),
    {name: 'HMAC', hash: 'SHA-256'}, false, ['verify'],
  );
  const digest = Uint8Array.from(signature.slice(7).match(/../g), hex => parseInt(hex, 16));
  return crypto.subtle.verify('HMAC', key, digest, raw);
}

export function createHandler({env, forward, claim, send, conversation, now = Date.now}) {
  return async request => {
    if (request.method === 'GET') {
      const query = new URL(request.url).searchParams;
      const token = env('EXPRESS_WA_RIDE_VERIFY_TOKEN');
      const challenge = query.get('hub.challenge');
      if (!token || !challenge || query.get('hub.mode') !== 'subscribe' ||
          query.get('hub.verify_token') !== token) return new Response(null, {status: 403});
      return new Response(challenge);
    }
    if (request.method !== 'POST') return new Response(null, {status: 405});
    const raw = await request.arrayBuffer();
    const signature = request.headers.get('x-hub-signature-256') ?? '';
    if (!await verified(raw, signature, env('META_APP_SECRET'))) {
      return new Response(null, {status: 403});
    }
    let payload;
    try {
      payload = JSON.parse(new TextDecoder().decode(raw));
    } catch {
      return new Response(null, {status: 400});
    }
    if (payload?.object !== 'whatsapp_business_account') return new Response('OK');
    // Preserve every raw signed notification for the existing handler,
    // including OTP delivery receipts and events the pilot never answers.
    try {
      if (!await forward(raw, signature)) return new Response(null, {status: 503});
    } catch {
      return new Response(null, {status: 503});
    }
    const recipient = env('EXPRESS_WA_RIDE_TEST_PHONE');
    const token = env('EXPRESS_WA_RIDE_ACCESS_TOKEN');
    const expires = Number(env('EXPRESS_WA_RIDE_END_EPOCH'));
    if (env('EXPRESS_WA_RIDE_ENABLED') !== 'true' || !recipient || !token ||
        !Number.isFinite(expires) || now() >= expires * 1000) return new Response('OK');

    for (const entry of Array.isArray(payload.entry) ? payload.entry : []) {
      if (entry?.id !== expectedAccount) continue;
      for (const change of Array.isArray(entry.changes) ? entry.changes : []) {
        if (change?.field !== 'messages' ||
            change.value?.metadata?.phone_number_id !== expectedPhone ||
            !Array.isArray(change.value?.messages)) continue;
        for (const message of change.value.messages) {
          const age = now() / 1000 - Number(message?.timestamp);
          const phrase = typeof message?.text?.body === 'string'
            ? message.text.body.trim().toLowerCase() : '';
          if (message?.from !== recipient ||
              !Number.isFinite(age) || age < -30 || age > 300 ||
              typeof message.id !== 'string' || !message.id.startsWith('wamid.') ||
              message.id.length > 512) continue;
          if (env('EXPRESS_WA_RIDE_NATIVE_CHAT') === 'true') {
            if (!conversation) return new Response(null,{status:503});
            const item={sender:recipient,id:message.id,receivedAt:message.timestamp};
            if (message.type==='text' && phrase) item.text=phrase.slice(0,140);
            else if (message.type==='location' && message.location) {
              const label=message.location.address ?? message.location.name;
              item.pin={lat:message.location.latitude,lng:message.location.longitude,
                label:typeof label==='string'?label.slice(0,120):undefined};
            } else if (message.type==='interactive' && message.interactive?.type==='button_reply' &&
                typeof message.interactive?.button_reply?.id==='string') {
              item.button=message.interactive.button_reply.id.slice(0,90);
            } else continue;
            let reply;
            try {reply=await conversation(item);}
            catch {return new Response(null,{status:503});}
            if (!reply) continue;
            try {await send({token,recipient,reply});}
            catch {console.error('WA_CHAT_PILOT_REPLY_UNCONFIRMED');}
            continue;
          }
          if (message.type !== 'text' || !['hola','pedir mototaxi'].includes(phrase)) continue;
          const eventHash = Array.from(new Uint8Array(await crypto.subtle.digest(
            'SHA-256', encoder.encode(message.id),
          )), x => x.toString(16).padStart(2, '0')).join('');
          let won;
          try { won = await claim(eventHash); }
          catch { return new Response(null, {status: 503}); }
          if (!won) continue;
          const url = new URL(officialWeb);
          url.searchParams.set('mototaxi_prueba', crypto.randomUUID());
          // Don't resend if Meta's receipt is uncertain; a new inbound request
          // can start a new test. No push, trip creation or follow-up here.
          try { await send({token, recipient, url: url.toString()}); }
          catch { console.error('WA_RIDE_PILOT_REPLY_UNCONFIRMED'); }
        }
      }
    }
    return new Response('OK');
  };
}
