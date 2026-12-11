import test from 'node:test';
import assert from 'node:assert/strict';
import { createHmac } from 'node:crypto';
import { createDirectWebhook } from '../../supabase/functions/whatsapp-chat-direct/webhook.mjs';
const base='https://unit.supabase.invalid', now=1796957000000, target='59100000000', app='synthetic-app', phone='1582254808296363';
const url=base+'/functions/v1/whatsapp-chat-direct';
const config={SUPABASE_URL:base,EXPRESS_WA_DIRECT_VERIFY_TOKEN:'synthetic-verify',EXPRESS_WA_DIRECT_META_APP_SECRET:app,
  EXPRESS_WA_DIRECT_UNTIL:String(now+30000),EXPRESS_WA_CHAT_TEST_PHONE:target,EXPRESS_WA_DIRECT_ACCESS_TOKEN:'synthetic-send',
  EXPRESS_WA_CHAT_RELAY_SECRET:'synthetic-relay',EXPRESS_WA_CHAT_ENABLED:'true',EXPRESS_WA_DIRECT_ENABLED:'true'};
const text={from:target,id:'wamid.example',timestamp:String(now/1000),type:'text',text:{body:'Hola'}};
function payload(msgs=[text],num=phone,waba='1823862745472643'){
  return {object:'whatsapp_business_account',entry:[{id:waba,changes:[{field:'messages',
    value:{metadata:{phone_number_id:num},statuses:[{status:'delivered'}],messages:msgs}}]}]};
}
function post(p,secret=app){
  const body=JSON.stringify(p),mac=createHmac('sha256',secret).update(body).digest('hex');
  return new Request(url,{method:'POST',headers:{'X-Hub-Signature-256':'sha256='+mac},body});
}
const fixture=(over={},reply={type:'interactive',interactive:{type:'button',body:{text:'¿Qué necesitas?'}}})=>{
  const calls=[];
  const webhook=createDirectWebhook({base,env:k=>({...config,...over})[k],clock:()=>now,
    fetcher:async(u,o)=>{calls.push([u,o]);return u.startsWith(base)?Response.json({reply}):new Response(null,{status:200});}});
  return {calls,webhook};
};
test('Meta: únicamente la verificación autorizada devuelve el reto',async()=>{
  const {webhook}=fixture();
  const p='?hub.mode=subscribe&hub.challenge=12345&hub.verify_token=';
  assert.equal(await(await webhook(new Request(url+p+'synthetic-verify'))).text(),'12345');
  assert.equal((await webhook(new Request(url+p+'incorrecto'))).status,403);
});
test('firma inválida, proyecto equivocado y payload excedido no salen a red',async()=>{
  const {calls,webhook}=fixture();
  assert.equal((await webhook(post(payload(),'wrong'))).status,403);
  assert.equal((await fixture({SUPABASE_URL:'https://other.invalid'}).webhook(post(payload()))).status,403);
  assert.equal((await webhook(post({p:'a'.repeat(132*1024)}))).status,413);
  assert.equal(calls.length,0);
});
test('apagado y ventana expirada no aceptan envíos y nunca llaman al backend',async()=>{
  for (const flags of [{EXPRESS_WA_DIRECT_ENABLED:'false'},{EXPRESS_WA_CHAT_ENABLED:'false'},{EXPRESS_WA_DIRECT_UNTIL:String(now-1)}]){
    const {webhook,calls}=fixture(flags);
    assert.equal((await webhook(post(payload()))).status,503);
    assert.equal(calls.length,0);
  }
});
test('se ignoran remitente, ID de negocio, número, mensaje viejo y estados',async()=>{
  const {webhook,calls}=fixture();
  for(const p of [payload([{...text,from:'59199999999'}]),payload([text],'7880'),payload([text],phone,'other'),payload([]),payload([{...text,timestamp:String(now/1000-301)}])]){
    assert.equal((await webhook(post(p))).status,200);
  }
  assert.equal(calls.length,0);
});
test('Hola llega firmado al bot de Express y devuelve botón al único número de Prueba',async()=>{
  const {webhook,calls}=fixture();
  assert.equal((await webhook(post(payload()))).status,200);
  assert.equal(calls.length,2);
  const [[core,coreReq],[graph,graphReq]]=calls;
  assert.equal(core,base+'/functions/v1/whatsapp-chat-preview');
  assert.equal(coreReq.headers['X-Express-Chat-Signature'],createHmac('sha256','synthetic-relay').update(coreReq.body).digest('hex'));
  assert.equal(JSON.parse(coreReq.body).text,'Hola');
  assert.equal(graph,'https://graph.facebook.com/v27.0/'+phone+'/messages');
  assert.equal(JSON.parse(graphReq.body).to,target);
  assert.equal(JSON.parse(graphReq.body).interactive.type,'button');
});
test('un acuse duplicado del bot no reenvía otro mensaje',async()=>{
  const {webhook,calls}=fixture({},null);
  assert.equal((await webhook(post(payload()))).status,200);
  assert.equal(calls.length,1);
});
test('pines y confirmación de botón solo se remiten al bot de Express',async()=>{
  const {webhook,calls}=fixture({},null);
  assert.equal((await webhook(post(payload([
    {...text,id:'wamid.pin',type:'location',location:{latitude:-20.2,longitude:-70.1}},
    {...text,id:'wamid.button',type:'interactive',interactive:{type:'button_reply',button_reply:{id:'confirm:example'}}},
  ])))).status,200);
  assert.equal(calls.length,2);
  assert.deepEqual(JSON.parse(calls[0][1].body).pin,{lat:-20.2,lng:-70.1});
  assert.equal(JSON.parse(calls[1][1].body).button,'confirm:example');
});
const locReply={type:'interactive',interactive:{type:'location_request_message',body:{text:'Comparte el punto de recogida.'},action:{name:'send_location'}}};
test('el botón Pedir mototaxi muestra el selector de ubicación',async()=>{
  const {webhook,calls}=fixture({},locReply);
  const click={...text,type:'interactive',interactive:{type:'button_reply',button_reply:{id:'order'}}};
  assert.equal((await webhook(post(payload([click])))).status,200);
  assert.equal(calls.length,2);
  assert.equal(JSON.parse(calls[1][1].body).interactive.action.name,'send_location');
});
test('si Meta rechaza el selector con 400 el bot pide el pin por texto',async()=>{
  const calls=[];
  const webhook=createDirectWebhook({base,clock:()=>now,env:k=>config[k],fetcher:async (u,o)=>{
    calls.push(JSON.parse(o.body));
    if(calls.length===1)return Response.json({reply:locReply});
    return new Response(null,{status:calls.length===2?400:200});
  }});
  assert.equal((await webhook(post(payload()))).status,200);
  assert.equal(calls.length,3);
  assert.equal(calls[2].type,'text');
  assert.match(calls[2].text.body,/Ubicación/);
});

import {advance} from '../../supabase/functions/whatsapp-chat-preview/conversation.mjs';
import {messageFor} from '../../supabase/functions/whatsapp-chat-notices/notices.mjs';
const ride='11111111-1111-4111-8111-111111111111',bill='22222222-2222-4222-8222-222222222222';
const tick=Date.now(), invoke=(button,api,draft=null)=>advance({draft,lastRide:ride,event:{button},now:tick,api});
test('estado ofrece cancelar y el servidor puede pedir una nueva confirmación de tarifa',async()=>{
  const gate=async(id,fee)=>({state:'quote',amount:fee===null?0:2});
  const status=await invoke('status',{status:async()=> 'driver_arriving',cancel:gate});
  assert.equal(status.reply.interactive.action.buttons[0].reply.title,'Cancelar viaje');
  const r=await invoke('cx0:'+ride,{cancel:gate});
  assert.match(r.reply.interactive.body.text,/Bs 2/);
  assert.equal(r.reply.interactive.action.buttons[0].reply.id,'cx2:'+ride);
  const leave=await invoke('keep',{cancel:()=>{throw Error('must not cancel');}});
  assert.match(leave.reply.interactive.body.text,/No se canceló/);
});
test('deuda bloquea confirmación; QR no paga hasta pulsar simulación',async()=>{
  const draft={step:'confirm',until:tick+120000,quote:{id:ride,until:tick+120000,amount:1200,pickup:{}}};
  const debt={state:'due',invoice:bill,amount:2,when:'11/12/2026 00:45',from:'A',to:'B'};
  const blocked=await invoke('yes:'+ride,{confirm:async()=>({state:'debt',debt})},draft);
  assert.match(blocked.reply.interactive.body.text,/Bs 2/);
  assert.match(blocked.reply.interactive.body.text,/de A a B/);
  const qr=await invoke('qr:'+bill,{debt:async (op)=>{assert.equal(op,'qr');return debt;}},draft);
  assert.equal(qr.reply.simQr,true);
  assert.match(qr.reply.interactive.body.text,/No hagas ninguna transferencia/);
  const pay=await invoke('paytest:'+bill,{debt:async (op)=>{assert.equal(op,'pay');return {state:'paid'};}},draft);
  assert.match(pay.reply.interactive.body.text,/Pago de Prueba confirmado/);
});
test('aviso de inicio, marca, modelo, color y placa',()=>{
  const r=messageFor({kind:'driver_arriving',name:'Pasajero de prueba',vehicle:{brand:'Honda',model:'Navi',color:'Roja'},plate:'ABC123'});
  assert.match(r.interactive.body.text,/Honda Navi/);assert.match(r.interactive.body.text,/Roja/);assert.match(r.interactive.body.text,/ABC123/);
  assert.deepEqual(r.interactive.action.buttons[0].reply,{id:'status',title:'Ver mi viaje'});
  assert.match(messageFor({kind:'in_progress',pin:'1234'}).text.body,/rumbo a tu destino/);
});
test('solo se toma el acuse entregado/ leído del destinatario y número autorizados',async()=>{
  const receipts=[];
  const webhook=createDirectWebhook({base,clock:()=>now,env:k=>({...config,EXPRESS_WA_CANCEL_SIM_ENABLED:'true'})[k],
  observeDelivered:async(...args)=>receipts.push(args),fetcher:async()=>{throw Error('unwanted');}});
  const ev=payload([]);ev.entry[0].changes[0].value.statuses=[
    {status:'sent',recipient_id:target,id:'wamid.sent',timestamp:String(now/1000)},
    {status:'delivered',recipient_id:target,id:'wamid.delivery',timestamp:String(now/1000)},
    {status:'delivered',recipient_id:'59199999999',id:'wamid.wrong',timestamp:String(now/1000)}];
  assert.equal((await webhook(post(ev))).status,200);
  assert.deepEqual(receipts,[[target,'wamid.delivery',now/1000]]);
});


test('un piloto sin vencimiento explícito sigue limitado a un solo pasajero y puede apagarse',async()=>{
  const standing={EXPRESS_WA_DIRECT_UNTIL:'always-test-only'};
  const {webhook,calls}=fixture(standing);
  assert.equal((await webhook(post(payload([{...text,from:'59199999999'}])))).status,200);
  assert.equal(calls.length,0);
  assert.equal((await webhook(post(payload()))).status,200);
  assert.equal(JSON.parse(calls[1][1].body).to,target);
  for(const over of [{EXPRESS_WA_DIRECT_ENABLED:'false'},{EXPRESS_WA_CHAT_ENABLED:'false'},{EXPRESS_WA_CHAT_TEST_PHONE:''}]){
    const off=fixture({...standing,...over});
    assert.equal((await off.webhook(post(payload()))).status,503);
    assert.equal(off.calls.length,0);
  }
  assert.equal((await fixture({EXPRESS_WA_DIRECT_UNTIL:'always'}).webhook(post(payload()))).status,503);
});


function outboxFixture(statuses){
  let sends=0, computations=0, attempts=0, activeId=null, state='initial';
  const settleCalls=[];
  const stored={type:'text',text:{body:'Solicitud procesada una vez.'}};
  const webhook=createDirectWebhook({
    base,clock:()=>now,env:k=>config[k],
    takeReply:async (recipient,hash)=>{
      assert.equal(recipient,target);
      assert.equal(hash.length,64);
      if(state!=='ready')return null;
      state='attempted';
      activeId='attempt-'+(++attempts);
      return {id:activeId,reply:stored};
    },
    settleReply:async(recipient,hash,attempt,status)=>{
      assert.equal(recipient,target);assert.equal(hash.length,64);assert.equal(attempt,activeId);
      settleCalls.push(status);
      if([401,403,429].includes(status)&&attempts<3){state='ready';return true;}
      state='terminal';return false;
    },
    fetcher:async (url,opts)=>{
      if(url.startsWith(base)){
        assert.equal(JSON.parse(opts.body).replyProtocol,'outbox-v1');
        if(state==='initial'){computations++;state='ready';}
        return Response.json({protocol:'outbox-v1'});
      }
      assert.equal(JSON.parse(opts.body).to,target);
      const next=statuses[sends++];
      if(next==='timeout')throw new DOMException('Timed out','TimeoutError');
      return new Response(null,{status:next??500});
    },
  });
  return {webhook,get sends(){return sends},get computations(){return computations},settleCalls};
}

test('a rejected authorization is retried without replaying the booking; a successful reply stays deduplicated',async()=>{
  const f=outboxFixture([401,200]);
  assert.equal((await f.webhook(post(payload()))).status,503);
  assert.equal((await f.webhook(post(payload()))).status,200);
  assert.equal((await f.webhook(post(payload()))).status,200);
  assert.deepEqual(f.settleCalls,[401,200]);
  assert.equal(f.computations,1);
  assert.equal(f.sends,2);
});
test('a timeout or upstream 5xx never sends the same reply again',async()=>{
  for(const [outcome,status] of [['timeout',0],[502,502]]){
    const f=outboxFixture([outcome]);
    assert.equal((await f.webhook(post(payload()))).status,200);
    assert.equal((await f.webhook(post(payload()))).status,200);
    assert.deepEqual(f.settleCalls,[status]);
    assert.equal(f.sends,1);
    assert.equal(f.computations,1);
  }
});
test('concurrent deliveries take one reply and confirmed rate rejections stop after three sends',async()=>{
  const f=outboxFixture([429,429,429]);
  await Promise.all([f.webhook(post(payload())),f.webhook(post(payload()))]);
  // At most three sends irrespective of Meta webhook retry count.
  for(let i=0;i<5;i++)await f.webhook(post(payload()));
  assert.deepEqual(f.settleCalls,[429,429,429]);
  assert.equal(f.sends,3);
  assert.equal(f.computations,1);
});
