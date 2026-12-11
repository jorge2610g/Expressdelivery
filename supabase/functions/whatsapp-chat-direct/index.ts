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
Deno.serve(createDirectWebhook({env,base,observeInbound}));
