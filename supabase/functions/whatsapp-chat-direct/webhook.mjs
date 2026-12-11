const WABA = '1823862745472643';
const PHONE_ID = '1582254808296363';
const enc = new TextEncoder();
const response = (status=200) => new Response(null,{status,headers:{'Cache-Control':'no-store'}});
const hex = (b) => Array.from(new Uint8Array(b),v=>v.toString(16).padStart(2,'0')).join('');
const key = (secret, purpose) => crypto.subtle.importKey('raw',enc.encode(secret),{name:'HMAC',hash:'SHA-256'},false,[purpose]);
async function verify(raw, provided, secret) {
  if (!secret || !/^sha256=[0-9a-f]{64}$/i.test(provided)) return false;
  const value=Uint8Array.from(provided.slice(7).match(/../g),s=>parseInt(s,16));
  return crypto.subtle.verify('HMAC',await key(secret,'verify'),value,raw);
}
async function bodyWithinLimit(request, limit=128*1024) {
  const reader=request.body?.getReader();
  if (!reader) return null;
  const chunks=[];
  let size=0;
  try {
    for (;;) {
      const {done,value}=await reader.read();
      if (done) break;
      size+=value.byteLength;
      if (size>limit) { await reader.cancel(); return null; }
      chunks.push(value);
    }
  } finally { reader.releaseLock(); }
  const raw=new Uint8Array(size);
  let offset=0;
  for (const chunk of chunks) {raw.set(chunk,offset);offset+=chunk.byteLength;}
  return raw;
}
function asEvent(message, target, now) {
  if (message?.from!==target || !/^wamid\.[A-Za-z0-9+/=_-]{1,490}$/.test(message?.id??'')) return null;
  const at=Number(message.timestamp);
  if (!Number.isSafeInteger(at) || at<now/1000-270 || at>now/1000+30) return null;
  const event={sender:target,id:message.id,receivedAt:at};
  if (message.type==='text' && typeof message.text?.body==='string') event.text=message.text.body.slice(0,140);
  else if (message.type==='interactive' && message.interactive?.type==='button_reply' &&
           typeof message.interactive.button_reply?.id==='string') event.button=message.interactive.button_reply.id.slice(0,90);
  else if (message.type==='location' && Number.isFinite(message.location?.latitude) &&
           Number.isFinite(message.location?.longitude) && Math.abs(message.location.latitude)<=90 &&
           Math.abs(message.location.longitude)<=180) {
    event.pin={lat:message.location.latitude,lng:message.location.longitude};
    if (typeof message.location.name==='string') event.pin.label=message.location.name.slice(0,120);
  } else return null;
  return event;
}
export function createDirectWebhook({env,base,fetcher=fetch,clock=Date.now,observeInbound}) {
  return async function webhook(req) {
    if (env('SUPABASE_URL')?.replace(/\/$/,'')!==base) return response(403);
    if (req.method==='GET') {
      const q=new URL(req.url).searchParams;
      const verification=env('EXPRESS_WA_DIRECT_VERIFY_TOKEN');
      const challenge=q.get('hub.challenge');
      if (!verification || q.get('hub.mode')!=='subscribe' || q.get('hub.verify_token')!==verification ||
        !/^[0-9]{1,32}$/.test(challenge??'')) return response(403);
      return new Response(challenge,{headers:{'Content-Type':'text/plain','Cache-Control':'no-store'}});
    }
    if (req.method!=='POST') return response(405);
    const appSecret=env('EXPRESS_WA_DIRECT_META_APP_SECRET');
    const given=req.headers.get('x-hub-signature-256')??'';
    if (!appSecret || !/^sha256=[0-9a-f]{64}$/i.test(given)) return response(403);
    let raw;
    try { raw=await bodyWithinLimit(req); } catch { return response(400); }
    if (!raw) return response(413);
    if (!await verify(raw,given,appSecret)) return response(403);
    // Do not acknowledge (and silently discard) signed events if routed before readiness.
    const now=clock();
    const cutoff=Number(env('EXPRESS_WA_DIRECT_UNTIL'));
    const target=env('EXPRESS_WA_CHAT_TEST_PHONE');
    const relayKey=env('EXPRESS_WA_CHAT_RELAY_SECRET');
    const token=env('EXPRESS_WA_DIRECT_ACCESS_TOKEN');
    if (env('EXPRESS_WA_DIRECT_ENABLED')!=='true'||env('EXPRESS_WA_CHAT_ENABLED')!=='true'||
        !Number.isSafeInteger(cutoff)||now>=cutoff||cutoff-now>3600000||
        !/^591[0-9]{8}$/.test(target??'')||!relayKey||!token) return response(503);
    let payload;
    try { payload=JSON.parse(new TextDecoder().decode(raw)); } catch { return response(400); }
    if (payload?.object!=='whatsapp_business_account'||!Array.isArray(payload.entry)) return response();
    try {
      for (const entry of payload.entry) {
        if (entry?.id!==WABA || !Array.isArray(entry.changes)) continue;
        for (const change of entry.changes) {
          const val=change?.value;
          if (change?.field!=='messages'||val?.metadata?.phone_number_id!==PHONE_ID || !Array.isArray(val.messages)) continue;
          for (const message of val.messages) {
            const at=Number(message?.timestamp);
            if (observeInbound && env('EXPRESS_WA_NOTICE_ENABLED')==='true' &&
                message?.from===target && /^wamid\.[A-Za-z0-9+/=_-]{1,490}$/.test(message?.id??'') &&
                Number.isSafeInteger(at) && at>=now/1000-270 && at<=now/1000+30) {
              try { await observeInbound(target,at); }
              catch { console.warn('wa_notice_window_update_failed'); }
            }
            const event=asEvent(message,target,now);
            if (!event) continue;
            const json=JSON.stringify(event);
            const signed=hex(await crypto.subtle.sign('HMAC',await key(relayKey,'sign'),enc.encode(json)));
            const operation=await fetcher(base+'/functions/v1/whatsapp-chat-preview',{
              method:'POST',headers:{'Content-Type':'application/json','X-Express-Chat-Signature':signed},
              body:json,redirect:'error',signal:AbortSignal.timeout(18000),
            });
            if (!operation.ok) return response(503);
            const {reply}=await operation.json();
            if (!reply) continue;
            const location=reply.type==='interactive'&&reply.interactive?.type==='location_request_message' &&
              reply.interactive.action?.name==='send_location' && typeof reply.interactive.body?.text==='string';
            const sendBody=reply.type==='text'&&typeof reply.text?.body==='string' ? {type:'text',text:reply.text} :
              reply.type==='interactive'&&(reply.interactive?.type==='button'||location) ? {type:'interactive',interactive:reply.interactive}:null;
            if (!sendBody) return response(503);
            const send=(message)=>fetcher('https://graph.facebook.com/v27.0/'+PHONE_ID+'/messages',{
              method:'POST',headers:{'Content-Type':'application/json',Authorization:'Bearer '+token},
              body:JSON.stringify({...message,messaging_product:'whatsapp',recipient_type:'individual',to:target}),
              redirect:'error',signal:AbortSignal.timeout(8000),
            });
            let sent=await send(sendBody);
            // An explicit rejection is safe to replace with plain instructions; never retry an ambiguous send.
            if (location&&sent.status===400) {
              sent=await send({type:'text',text:{body:reply.interactive.body.text+' Toca 📎 o + y elige Ubicación.'}});
            }
            if (!sent.ok) {
              console.warn('wa_direct_send_failed',sent.status);
              return response(503);
            }
          }
        }
      }
      return response();
    } catch { return response(503); }
  };
}
