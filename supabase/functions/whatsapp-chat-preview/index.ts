import { advance } from './conversation.mjs';

const env = (key: string) => Deno.env.get(key);
const accountProject = 'https://zgpijrznvaskgcmauwxx.supabase.co';
const enc = new TextEncoder();
const expectedSender = env('EXPRESS_WA_CHAT_TEST_PHONE');
const secret = env('EXPRESS_WA_CHAT_RELAY_SECRET');
const service = env('SUPABASE_SERVICE_ROLE_KEY');
const routeToken = env('EXPRESS_WA_CHAT_MAPBOX_TOKEN') ?? env('MAPBOX_PUBLIC_TOKEN');
const keyName = 'X-Express-Chat-Signature';

function result(body: unknown, status=200) {
  return Response.json(body,{status,headers:{'Cache-Control':'no-store'}});
}
async function compareSigned(raw: ArrayBuffer, signature: string) {
  if (!secret || !/^[a-f0-9]{64}$/.test(signature)) return false;
  const key = await crypto.subtle.importKey('raw',enc.encode(secret),
    {name:'HMAC',hash:'SHA-256'},false,['verify']);
  const expected = Uint8Array.from(signature.match(/../g)!, pair=>parseInt(pair,16));
  return await crypto.subtle.verify('HMAC',key,expected,raw);
}
class RpcError extends Error { readonly code: string; constructor(code:string){super('RPC failed');this.code=code;} }
async function rpc(name:string, args:Record<string,unknown>) {
  const response=await fetch(accountProject+'/rest/v1/rpc/'+name,{
    method:'POST',headers:{'content-type':'application/json',apikey:service!,
      authorization:'Bearer '+service!},body:JSON.stringify(args),
    redirect:'error',signal:AbortSignal.timeout(5000),
  });
  if (!response.ok) {
    const raw=await response.json().catch(()=>null);
    if (raw?.code==='P0001' && typeof raw.message==='string' &&
        /tarifa fija cambió|cambió el precio fijo/i.test(raw.message)) throw new RpcError('price_changed');
    throw new RpcError(typeof raw?.code==='string'?raw.code:'unknown');
  }
  return await response.json();
}
type Pin = {lat:number;lng:number;label?:string};
async function route(a:Pin,b:Pin) {
  if (!routeToken?.startsWith('pk.')) return null;
  const u=new URL('https://api.mapbox.com/directions/v5/mapbox/driving/'+
    [a.lng,a.lat].join(',')+';'+[b.lng,b.lat].join(','));
  u.searchParams.set('overview','false');u.searchParams.set('steps','false');
  u.searchParams.set('access_token',routeToken);
  const response=await fetch(u,{redirect:'error',signal:AbortSignal.timeout(5500)});
  if (!response.ok) return null;
  const data=await response.json(); const leg=data?.routes?.[0];
  const km=Number(leg?.distance)/1000, minutes=Math.ceil(Number(leg?.duration)/60);
  return Number.isFinite(km)&&km>0&&km<=100&&Number.isInteger(minutes)&&minutes>0&&minutes<=360
    ? {km,minutes} : null;
}
const safePin=(v:unknown) => {
  if (!v || typeof v!=='object') return undefined;
  const p=v as Pin;
  if (!Number.isFinite(p.lat)||!Number.isFinite(p.lng)||Math.abs(p.lat)>90||Math.abs(p.lng)>180) return undefined;
  return {lat:p.lat,lng:p.lng,label:typeof p.label==='string'?p.label.replace(/[\u0000-\u001f]/g,'').slice(0,120):undefined};
};

Deno.serve(async request=>{
  if (request.method!=='POST') return result({},405);
  if (env('SUPABASE_URL')?.replace(/\/$/,'')!==accountProject ||
      env('EXPRESS_WA_CHAT_ENABLED')!=='true' || !secret || !service ||
      !expectedSender || !routeToken?.startsWith('pk.')) return result({state:'disabled'},503);
  const raw=await request.arrayBuffer();
  if (raw.byteLength>3072 || !await compareSigned(raw,request.headers.get(keyName)??'')) return result({},403);
  let body;
  try {body=JSON.parse(new TextDecoder().decode(raw));} catch {return result({},400);}
  const at=Number(body?.receivedAt), now=Date.now();
  if (body?.sender!==expectedSender || !/^wamid\.[A-Za-z0-9+/=_\-]{1,490}$/.test(body?.id ?? '') ||
      !Number.isFinite(at) || now/1000-at>300 || at-now/1000>30) return result({},403);
  const event={text:typeof body.text==='string'?body.text.slice(0,140):undefined,
    button:typeof body.button==='string'?body.button.slice(0,90):undefined,pin:safePin(body.pin)};
  if (!event.text&&!event.button&&!event.pin) return result({});
  const hash=Array.from(new Uint8Array(await crypto.subtle.digest('SHA-256',enc.encode(body.id))),
    x=>x.toString(16).padStart(2,'0')).join('');
  const common={p_sender:expectedSender};
  const useOutbox=body.replyProtocol==='outbox-v1';
  const protocol=useOutbox?{protocol:'outbox-v1'}:{};
  try {
    const grant=await rpc('whatsapp_chat_preview_claim_v1',{...common,p_event:hash});
    if (grant?.state==='busy') return result({state:'busy'},503);
    if (grant?.state!=='claimed') return result(protocol);
    const guard={...common,p_lease:grant.lease};
    const covered=async (p:Pin)=>await rpc('whatsapp_chat_preview_coverage_v1',
      {...guard,p_lat:p.lat,p_lng:p.lng})===true;
    const save=(draft:unknown,ride:unknown,reply:unknown)=>rpc(
      useOutbox?'whatsapp_chat_preview_save_reply_v1':'whatsapp_chat_preview_save_v1',{
        ...guard,p_draft:draft??null,p_ride:ride??null,
        ...(useOutbox?{p_event:hash,p_reply:reply}:{}),
      },
    );
    try {
      const sim=env('EXPRESS_WA_CANCEL_SIM_ENABLED')==='true';
      const next=await advance({draft:grant.draft,lastRide:grant.ride,event,now,api:{
        covered,
        quote:async (pickup:Pin,destination:Pin)=>{
          const leg=await route(pickup,destination);
          if (!leg) return null;
          const data=await rpc('whatsapp_chat_preview_quote_v1',{
            ...guard,p_km:leg.km,p_minutes:leg.minutes,p_lat:pickup.lat,p_lng:pickup.lng,
            p_dest_lat:destination.lat,p_dest_lng:destination.lng,
          });
          return {id:crypto.randomUUID(),mode:data?.price_mode,currency:data?.currency,
            amount:data?.amount,pickup,destination,...leg};
        },
        confirm:async (q:{id:string})=>{
          try {return await rpc(sim?'whatsapp_preview_sim_confirm':'whatsapp_chat_preview_confirm_v1',{...guard,p_request:q.id});}
          catch (e) {if(e instanceof RpcError && e.code==='price_changed') return {state:'price_changed'};throw e;}
        },
        status:(id:string)=>rpc('whatsapp_chat_preview_status_v1',{...guard,p_ride:id}),
        ...(sim?{
          cancel:(id:string,amount:number|null)=>rpc('whatsapp_preview_sim_cancel',{...guard,p_ride:id,p_consented_amount:amount}),
          debt:(mode:string,id:string)=>rpc('whatsapp_preview_sim_debt_state',{...guard,p_op:mode,p_invoice:id}),
        }:{}),
      }});
      if (!await save(next.draft,next.ride,next.reply)) return result(protocol);
      return result(useOutbox?protocol:{reply:next.reply});
    } catch {
      // Never disclose a quote that wasn't saved or guess if creation succeeded.
      const reply={type:'text',text:{body:'No pude verificar este paso. Si ya confirmaste, vuelve a tocar el mismo botón o escribe «Hola». No se creará un duplicado.'}};
      const saved=await save(grant.draft,grant.ride,reply).catch(()=>false);
      if(useOutbox) return result(protocol,saved?200:503);
      return result({reply});
    }
  } catch { return result({},503); }
});
