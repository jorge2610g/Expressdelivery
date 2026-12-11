import test from 'node:test';
import assert from 'node:assert/strict';
import {createNoticeWorker,messageFor} from '../../supabase/functions/whatsapp-chat-notices/notices.mjs';
const base='https://stub.invalid', now=Date.now(), target='59100000000', epoch=Math.floor(now/1000);
const env0={SUPABASE_URL:base,EXPRESS_WA_CHAT_TEST_PHONE:target,EXPRESS_WA_NOTICE_ENABLED:'true',EXPRESS_WA_DIRECT_ENABLED:'true',EXPRESS_WA_CHAT_ENABLED:'true',EXPRESS_WA_DIRECT_UNTIL:String(now+60000),SUPABASE_SERVICE_ROLE_KEY:'synthetic-service',EXPRESS_WA_DIRECT_ACCESS_TOKEN:'synthetic-graph'};
const request=(t='11111111-1111-4111-8111-111111111111',e=epoch)=>new Request(base,{method:'POST',body:JSON.stringify({ticket:t,epoch:e,mac:'12'.repeat(32)})});
function live(over,event){const calls=[];
  return {calls,serve:createNoticeWorker({base,env:k=>({...env0,...over})[k],clock:()=>now,fetcher:async(url,req)=>{
    calls.push([url,JSON.parse(req.body),req.headers.Authorization]);
    return url.startsWith(base)?Response.json(event):new Response(null,{status:200});
  }})};
}
test('el PIN real solo aparece en llegada; nunca se inventa',()=>{
  assert.match(messageFor({kind:'driver_arriving',name:'Joaquín',plate:'MO1',pin:'0123'}).interactive.body.text,/MO1/);
  assert.doesNotMatch(messageFor({kind:'driver_arriving',pin:'0123'}).interactive.body.text,/0123/);
  assert.match(messageFor({kind:'driver_waiting',pin:'0123'}).text.body,/0123/);
  assert.equal(messageFor({kind:'driver_waiting',pin:null}),null);
  assert.doesNotMatch(messageFor({kind:'completed',pin:'0123'}).text.body,/0123/);
});
test('no conecta si el piloto está apagado, vencido o el ticket es inválido',async()=>{
  const off=live({EXPRESS_WA_NOTICE_ENABLED:'false'},null);
  assert.equal((await off.serve(request())).status,503);
  const exp=live({EXPRESS_WA_DIRECT_UNTIL:String(now-1)},null);
  assert.equal((await exp.serve(request())).status,503);
  const bad=live({},null);
  assert.equal((await bad.serve(request('invalid'))).status,400);
  assert.equal((await bad.serve(request(undefined,epoch-100))).status,400);
  assert.equal(off.calls.length+exp.calls.length+bad.calls.length,0);
});
test('solo una adquisición autorizada y una sesión vigente pueden enviar',async()=>{
  const ignored=live({},null);
  assert.equal((await ignored.serve(request())).status,204);
  assert.equal(ignored.calls.length,1);
  const stale=live({},{kind:'completed',deadline:now-1});
  assert.equal((await stale.serve(request())).status,204);
  assert.equal(stale.calls.length,1);
  const f=live({},{kind:'driver_waiting',pin:'0123',name:'Joaquín',deadline:now+30000});
  assert.equal((await f.serve(request())).status,204);
  assert.match(f.calls[1][0],/1582254808296363\/messages$/);
  assert.equal(f.calls[1][1].to,target);
  assert.match(f.calls[1][1].text.body,/0123/);
});
test('el aviso de cierre contiene el botón de consulta, sin PIN',()=>{
  const x=messageFor({kind:'expiry',pin:'0123'});
  assert.equal(x.interactive.action.buttons[0].reply.id,'status');
  assert.doesNotMatch(x.interactive.body.text,/0123/);
});

test('el piloto continuo sigue exigiendo una ventana de WhatsApp abierta',async()=>{
  const settings={EXPRESS_WA_DIRECT_UNTIL:'always-test-only'};
  const pending=live(settings,{kind:'driver_arriving',deadline:now+30000});
  assert.equal((await pending.serve(request())).status,204);
  assert.equal(pending.calls.length,2);
  assert.equal(pending.calls[1][1].to,target);
  assert.equal(pending.calls[1][1].interactive.action.buttons[0].reply.id,'status');
  const stale=live(settings,{kind:'driver_arriving',deadline:now-1});
  assert.equal((await stale.serve(request())).status,204);
  assert.equal(stale.calls.length,1);
});

test('solo el aviso de conductor en camino admite el enlace de seguimiento firmado',()=>{
  const token='a4'.repeat(32);
  const card=messageFor({kind:'driver_arriving',name:'Conductor',share_token:token});
  assert.match(card.interactive.body.text,/Sigue tu viaje en el mapa/);
  assert.ok(card.interactive.body.text.endsWith('https://expressviajes.online/?trip_share='+token));
  assert.equal(card.interactive.action.buttons[0].reply.id,'status');
  assert.doesNotMatch(messageFor({kind:'driver_arriving',share_token:'https://invalid.test'}).interactive.body.text,/https:/);
  assert.doesNotMatch(messageFor({kind:'completed',share_token:token}).text.body,/trip_share/);
});

test('un conductor reasignado reemplaza los datos anteriores y conserva el mapa sin PIN',()=>{
  const token='ab'.repeat(32);
  const item=messageFor({kind:'driver_reassigned',name:'Nuevo conductor',
    vehicle:{brand:'Honda',model:'Wave',color:'Rojo'},plate:'ABC123',share_token:token,pin:'4321'});
  assert.match(item.interactive.body.text,/Cambió tu conductor.*Nuevo conductor/);
  assert.match(item.interactive.body.text,/Honda Wave.*Rojo.*ABC123/);
  assert.doesNotMatch(item.interactive.body.text,/4321/);
  assert.ok(item.interactive.body.text.endsWith('https://expressviajes.online/?trip_share='+token));
  assert.equal(item.interactive.action.buttons[0].reply.id,'status');
  assert.doesNotMatch(messageFor({kind:'driver_reassigned',share_token:'https://example.invalid'}).interactive.body.text,/https:/);
});
