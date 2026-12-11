const phone='1582254808296363';
const clean=(s,n)=>typeof s==='string'?s.replace(/[\u0000-\u001f\u007f]/g,' ').trim().slice(0,n):'';
const msg=(body)=>({type:'text',text:{body}});
export function messageFor(event) {
  const name=clean(event?.name,70)||'Tu conductor';
  const plate=clean(event?.plate,20);
  if(event?.kind==='driver_arriving'||event?.kind==='driver_reassigned'){
    const vehicle=[clean(event?.vehicle?.brand,30),clean(event?.vehicle?.model,35)].filter(Boolean).join(' ');
    const color=clean(event?.vehicle?.color,25);
    const token=typeof event?.share_token==='string'&&/^[a-f0-9]{64}$/.test(event.share_token)?event.share_token:null;
    const tracking=token?'\n\nSigue tu viaje en el mapa:\nhttps://expressviajes.online/?trip_share='+token:'';
    const heading=event.kind==='driver_reassigned'
      ? (name==='Tu conductor'?'Cambió tu conductor. Revisa los datos del nuevo mototaxi.':'Cambió tu conductor. Ahora te recogerá '+name+'.')
      : name+' va en camino a recogerte.';
    return {type:'interactive',interactive:{type:'button',
      body:{text:heading+(vehicle?' Mototaxi: '+vehicle+'.':'')+(color?' Color: '+color+'.':'')+(plate?' Placa: '+plate+'.':'')+tracking},
      action:{buttons:[{type:'reply',reply:{id:'status',title:'Ver mi viaje'}}]}}};
  }
  if(event?.kind==='in_progress') return msg('Tu viaje ha iniciado. Ya vas rumbo a tu destino.');
  if(event?.kind==='driver_waiting'&&/^[0-9]{4}$/.test(event?.pin??'')) return msg(name+' llegó a tu punto de recogida. Tu código de abordaje es '+event.pin+'. Compártelo solo cuando estés frente al conductor y hayas comprobado el mototaxi'+(plate?' de placa '+plate:'')+'.');
  if(event?.kind==='completed') return msg('Tu viaje finalizó. ¡Gracias por viajar con Express! Aquí estamos si necesitas otro mototaxi.');
  if(event?.kind==='expiry') return {type:'interactive',interactive:{type:'button',
      body:{text:'Tu solicitud sigue pendiente. Toca «Ver mi viaje» para consultar el estado.'},
      action:{buttons:[{type:'reply',reply:{id:'status',title:'Ver mi viaje'}}]}}};
  return null;
}
const done=(status)=>new Response(null,{status,headers:{'Cache-Control':'no-store'}});
export function createNoticeWorker({env,base,fetcher=fetch,clock=Date.now}) {
  return async(req)=>{
    if(req.method!=='POST')return done(405);
    const target=env('EXPRESS_WA_CHAT_TEST_PHONE'), service=env('SUPABASE_SERVICE_ROLE_KEY');
    const token=env('EXPRESS_WA_DIRECT_ACCESS_TOKEN');
    const windowConfig=env('EXPRESS_WA_DIRECT_UNTIL'), cutoff=Number(windowConfig), initialNow=clock();
    const standing=windowConfig==='always-test-only';
    const ready=standing||(Number.isSafeInteger(cutoff)&&cutoff>initialNow&&cutoff-initialNow<=3600000);
    if(env('SUPABASE_URL')?.replace(/\/$/,'')!==base||env('EXPRESS_WA_NOTICE_ENABLED')!=='true'||
      env('EXPRESS_WA_DIRECT_ENABLED')!=='true'||env('EXPRESS_WA_CHAT_ENABLED')!=='true'||
      !/^591[0-9]{8}$/.test(target??'')||!service||!token||!ready) return done(503);
    const reader=req.body?.getReader();
    if(!reader)return done(400);
    let count=0,str='';
    const decoder=new TextDecoder();
    try {
      for(;;){const {done,value}=await reader.read();if(done)break;
        count+=value.byteLength;if(count>192){await reader.cancel();return new Response(null,{status:413});}
        str+=decoder.decode(value,{stream:true});}
      str+=decoder.decode();
    } catch{return done(400);} finally{reader.releaseLock();}
    let ticket,epoch,mac;
    try{({ticket,epoch,mac}=JSON.parse(str));}catch{return done(400);}
    if(typeof ticket!=='string'||!/^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/.test(ticket)||
      !Number.isSafeInteger(epoch)||epoch<clock()/1000-45||epoch>clock()/1000+5||
      typeof mac!=='string'||!/^[0-9a-f]{64}$/.test(mac))return done(400);
    try {
      const claim=await fetcher(base+'/rest/v1/rpc/whatsapp_preview_notice_claim_v1',{
        method:'POST',headers:{'Content-Type':'application/json',apikey:service,Authorization:'Bearer '+service},
        body:JSON.stringify({p_ticket:ticket,p_sender:target,p_epoch:epoch,p_mac:mac}),redirect:'error',signal:AbortSignal.timeout(2500),
      });
      if(!claim.ok)return done(503);
      const event=await claim.json();
      if(event===null)return done(204);
      const now=clock(), deadline=Number(event?.deadline), message=messageFor(event);
      if(!message||!Number.isFinite(deadline)||deadline<=now+10000||(!standing&&cutoff<=now+10000))return done(204);
      const sent=await fetcher('https://graph.facebook.com/v27.0/'+phone+'/messages',{
        method:'POST',headers:{'Content-Type':'application/json',Authorization:'Bearer '+token},
        body:JSON.stringify({...message,messaging_product:'whatsapp',recipient_type:'individual',to:target}),
        redirect:'error',signal:AbortSignal.timeout(4500),
      });
      // The ticket is single-use. Do not retry ambiguous sends.
      if(sent.ok&&['driver_arriving','driver_reassigned'].includes(event.kind)&&env('EXPRESS_WA_CANCEL_SIM_ENABLED')==='true'){
        try{
          const mid=(await sent.json())?.messages?.[0]?.id;
          if(typeof mid==='string'&&/^wamid\.[A-Za-z0-9+/_=-]{1,490}$/.test(mid)){
            const hash=Array.from(new Uint8Array(await crypto.subtle.digest('SHA-256',new TextEncoder().encode(mid))),
              v=>v.toString(16).padStart(2,'0')).join('');
            const saved=await fetcher(base+'/rest/v1/rpc/whatsapp_preview_sim_record_notice',{
              method:'POST',headers:{'Content-Type':'application/json',apikey:service,Authorization:'Bearer '+service},
              body:JSON.stringify({p_ticket:ticket,p_sender:target,p_hash:hash}),redirect:'error',signal:AbortSignal.timeout(2500),
            });
            if(!saved.ok)console.warn('wa_preview_notice_receipt_not_linked');
          }
        }catch{console.warn('wa_preview_notice_receipt_not_linked');}
      }
      console.info('wa_preview_notice',event.kind,sent.status);
      return done(sent.ok?204:502);
    }catch{return done(503);}
  };
}