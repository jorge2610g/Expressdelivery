import {createHandler} from './handler.mjs';

// This pilot endpoint runs only on Yummy PRO. The website never receives
// these credentials and writes authenticated Preview rides to Express.
const pilotProject = 'https://gulctljitzlwokqydigx.supabase.co';
const serviceRole = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
if (Deno.env.get('SUPABASE_URL')?.replace(/\/$/, '') !== pilotProject) {
  throw new Error('Wrong project for the WhatsApp pilot');
}

Deno.serve(createHandler({
  env: (name: string) => Deno.env.get(name),
  async forward(raw: ArrayBuffer, signature: string) {
    const previous = await fetch(pilotProject + '/functions/v1/whatsapp-webhook', {
      method: 'POST',
      headers: {'content-type':'application/json','x-hub-signature-256':signature},
      body: raw,
      redirect: 'error',
      signal: AbortSignal.timeout(8000),
    });
    return previous.ok;
  },
  async claim(eventHash: string) {
    if (!serviceRole) throw new Error('pilot storage unavailable');
    const result = await fetch(pilotProject + '/rest/v1/express_wa_ride_pilot_claims?on_conflict=event_hash',{
      method: 'POST',
      headers: {'content-type':'application/json',apikey:serviceRole,authorization:'Bearer '+serviceRole,
        prefer:'resolution=ignore-duplicates,return=representation'},
      redirect: 'error',
      signal: AbortSignal.timeout(4000),
      body: JSON.stringify({event_hash:eventHash}),
    });
    if (!result.ok) throw new Error('pilot claim failed');
    const rows = await result.json();
    if (!Array.isArray(rows)) throw new Error('invalid claim response');
    return rows.length === 1;
  },
  async conversation(event: Record<string,unknown>) {
    const relay = Deno.env.get('EXPRESS_WA_CHAT_RELAY_SECRET');
    if (!relay) throw new Error('preview chat relay inactive');
    const body = JSON.stringify(event);
    const encoder = new TextEncoder();
    const key = await crypto.subtle.importKey('raw',encoder.encode(relay),{name:'HMAC',hash:'SHA-256'},false,['sign']);
    const signature = Array.from(new Uint8Array(await crypto.subtle.sign('HMAC',key,encoder.encode(body))),
      x=>x.toString(16).padStart(2,'0')).join('');
    const resp = await fetch('https://zgpijrznvaskgcmauwxx.supabase.co/functions/v1/whatsapp-chat-preview',{
      method:'POST',headers:{'content-type':'application/json','X-Express-Chat-Signature':signature},
      body,redirect:'error',signal:AbortSignal.timeout(19000),
    });
    if (!resp.ok) throw new Error('preview chat unavailable');
    const data = await resp.json();
    return ['interactive','text'].includes(data?.reply?.type) ? data.reply : undefined;
  },
  async send({token,recipient,url,reply}: {token:string;recipient:string;url?:string;reply?:Record<string,unknown>}) {
    const response = await fetch('https://graph.facebook.com/v26.0/1582254808296363/messages', {
      method: 'POST',
      headers: {'content-type':'application/json',authorization:'Bearer '+token},
      body: JSON.stringify({
        ...(reply ?? {
          type: 'interactive',
          interactive: {
            type: 'cta_url',
            body:{text:'Tu mototaxi a precio fijo en Iquique. Piloto de Express.'},
            action:{name:'cta_url',parameters:{display_text:'Pedir mototaxi',url}},
          },
        }),
        messaging_product:'whatsapp', to:recipient,
      }),
      redirect: 'error',
      signal: AbortSignal.timeout(7000),
    });
    console.info(response.ok?'WA_RIDE_PILOT_REPLY_ACCEPTED':'WA_RIDE_PILOT_REPLY_REJECTED', response.status);
  },
}));
