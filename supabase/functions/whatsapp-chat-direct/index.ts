import { createDirectWebhook } from './webhook.mjs';
const base = 'https://zgpijrznvaskgcmauwxx.supabase.co';
const env = (name: string) => Deno.env.get(name);
async function observeInbound(sender: string,at: number) {
  const service=env('SUPABASE_SERVICE_ROLE_KEY');
  if(!service) throw new Error('Unavailable');
  const r=await fetch(base+'/rest/v1/rpc/whatsapp_preview_notice_inbound_v1',{
    method:'POST',headers:{'Content-Type':'application/json',apikey:service,Authorization:'Bearer '+service},
    body:JSON.stringify({p_sender:sender,p_at:at}),redirect:'error',signal:AbortSignal.timeout(3000),
  });
  if(!r.ok) throw new Error('Unavailable');
}
async function observeDelivered(sender: string,id: string,at: number) {
  const service=env('SUPABASE_SERVICE_ROLE_KEY');
  if(!service) throw new Error('Unavailable');
  const digest=await crypto.subtle.digest('SHA-256',new TextEncoder().encode(id));
  const hash=Array.from(new Uint8Array(digest),v=>v.toString(16).padStart(2,'0')).join('');
  const r=await fetch(base+'/rest/v1/rpc/whatsapp_preview_sim_notice_delivered',{
    method:'POST',headers:{'Content-Type':'application/json',apikey:service,Authorization:'Bearer '+service},
    body:JSON.stringify({p_sender:sender,p_hash:hash,p_at:at}),redirect:'error',signal:AbortSignal.timeout(2500),
  });
  if(!r.ok) throw new Error('Unavailable');
}
async function replyRpc(name:string,args:Record<string,unknown>) {
  const service=env('SUPABASE_SERVICE_ROLE_KEY');
  if(!service)throw new Error('Unavailable');
  const r=await fetch(base+'/rest/v1/rpc/'+name,{
    method:'POST',headers:{'Content-Type':'application/json',apikey:service,Authorization:'Bearer '+service},
    body:JSON.stringify(args),redirect:'error',signal:AbortSignal.timeout(4000),
  });
  if(!r.ok)throw new Error('Reply outbox unavailable');
  return await r.json();
}
const takeReply=(sender:string,eventHash:string)=>replyRpc('whatsapp_chat_preview_reply_take_v1',{p_sender:sender,p_event:eventHash});
const settleReply=(sender:string,eventHash:string,attempt:string,httpStatus:number)=>replyRpc(
  'whatsapp_chat_preview_reply_settle_v1',{p_sender:sender,p_event:eventHash,p_attempt:attempt,p_http_status:httpStatus});
Deno.serve(createDirectWebhook({env,base,observeInbound,observeDelivered,takeReply,settleReply}));
