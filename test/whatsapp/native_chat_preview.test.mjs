import assert from 'node:assert/strict';
import {test} from 'node:test';
import {advance} from '../../supabase/functions/whatsapp-chat-preview/conversation.mjs';
const from={lat:-20.24,lng:-70.13},to={lat:-20.25,lng:-70.14};
const start=1000000000;
function harness(extra={}) {
  let draft=null,ride=null,now=start,confirmed=0,quoteCount=0,statuses=0;
  return {delay(n){now+=n}, get confirmCount(){return confirmed},get quoteCount(){return quoteCount},get statusCount(){return statuses},
    async work(event){
      const next=await advance({draft,lastRide:ride,event,now,api:{
        covered:async p=>p.lat<0,
        quote:async(p,d)=>{quoteCount++;return {id:'sample'+quoteCount,amount:1600,currency:'CLP',mode:'fixed',pickup:p,destination:d}},
        confirm:async()=>{confirmed++;return {state:'created',id:'ride1'}},
        status:async()=>{statuses++;return 'driver_arriving'},
        ...extra,
      }});
      draft=next.draft;ride=next.ride;return next;
    },
  };
}
const buttonIds=(message)=>message.interactive.action.buttons.map(b=>b.reply.id);
async function quote(h) {
  await h.work({button:'order'});
  await h.work({pin:from});
  return await h.work({pin:to});
}
test('two pins, fixed quote, explicit confirmation, and status on request',async()=>{
  const h=harness();const hi=await h.work({text:'Hola'});
  assert.deepEqual(buttonIds(hi.reply),['order','status']);
  const ask=await h.work({button:'order'});
  assert.equal(ask.reply.interactive.type,'location_request_message');
  const dest=await h.work({pin:from});
  assert.equal(dest.reply.type,'text');
  assert.match(dest.reply.text.body,/mueve el pin hasta tu destino/);
  const offer=await h.work({pin:to});
  assert.match(offer.reply.interactive.body.text,/1\.600 CLP/);
  assert.deepEqual(buttonIds(offer.reply),['yes:sample1','edit:sample1','cancel:sample1']);
  assert.equal(h.confirmCount,0);
  assert.equal((await h.work({button:'yes:sample1'})).ride,'ride1');
  await h.work({button:'yes:sample1'});
  assert.equal(h.confirmCount,1);
  assert.equal(h.statusCount,0);
  assert.match((await h.work({text:'Ver mi viaje'})).reply.text.body,/recogida/);
  assert.equal(h.statusCount,1);
});
test('stale, expired and edited confirmation cannot dispatch',async()=>{
  const h=harness();await quote(h);
  h.delay(121000);
  await h.work({button:'yes:sample1'});
  assert.equal(h.confirmCount,0);
  await h.work({pin:to});
  await h.work({button:'yes:sample1'});
  assert.equal(h.confirmCount,0);
  await h.work({button:'edit:sample2'});
  await h.work({pin:{lat:-20.24,lng:-70.16}});
  assert.equal((await h.work({button:'yes:sample3'})).ride,'ride1');
});
test('nonfixed quote and bad coverage stop; cancellation makes no booking',async()=>{
  const h=harness({quote:async()=>({id:'bad',mode:'offer',currency:'CLP',amount:1})});
  await h.work({button:'order'});
  assert.match((await h.work({pin:{lat:21,lng:-70}})).reply.interactive.body.text,/fuera/);
  await h.work({pin:from});
  assert.match((await h.work({pin:to})).reply.text.body,/No hay una tarifa fija/);
  assert.equal((await h.work({text:'cancelar'})).draft,null);
  assert.equal(h.confirmCount,0);
});
test('price change requires fresh confirmation',async()=>{
  let confirms=0;
  const h=harness({confirm:async()=>{confirms++;return {state:'price_changed'}}});
  await quote(h);
  const next=await h.work({button:'yes:sample1'});
  assert.equal(next.draft.step,'destination');
  assert.match(next.reply.text.body,/no se pidió/);
  await h.work({button:'yes:sample1'});
  assert.equal(confirms,1);
});

test('repeated or uncovered destination cannot quote; a valid pin can',async()=>{
  const h=harness();
  await h.work({button:'order'});await h.work({pin:from});
  for(const [pin,reason] of [[{...from,label:'Otro nombre'},/Enviaste el mismo punto de recogida/],[{lat:21,lng:-70},/fuera de nuestra zona/]]){
    const result=await h.work({pin});
    assert.equal(result.draft.step,'destination');
    assert.deepEqual(result.draft.pickup,from);
    assert.equal(result.reply.type,'text');
    assert.match(result.reply.text.body,reason);
    assert.match(result.reply.text.body,/mueve el pin hasta tu destino/);
  }
  assert.equal(h.quoteCount,0);
  assert.equal(h.confirmCount,0);
  const result=await h.work({pin:to});
  assert.equal(result.draft.step,'confirm');
  assert.equal(h.quoteCount,1);
  assert.equal(h.confirmCount,0);
});


test('Ver mi viaje reconoce conductor asignado y ofrece cancelar en simulación',async()=>{
  const h=harness({status:async()=> 'driver_assigned',cancel:async()=>({state:'quote',amount:0})});
  const offer=await quote(h);
  await h.work({button:buttonIds(offer.reply)[0]});
  const info=await h.work({text:'Ver mi viaje'});
  assert.match(info.reply.interactive.body.text,/aceptó el viaje/);
  assert.deepEqual(buttonIds(info.reply),['cquote:ride1']);
});
test('GPS casi igual se queda en destino, sin cotizar ni despachar',async()=>{
  const h=harness(); await h.work({button:'order'});await h.work({pin:from});
  const close=await h.work({pin:{lat:from.lat+0.00005,lng:from.lng+0.00002}});
  assert.equal(close.draft.step,'destination');assert.match(close.reply.text.body,/uno muy cercano/);
  assert.equal(h.quoteCount,0);assert.equal(h.confirmCount,0);
  const distinct=await h.work({pin:{lat:from.lat+0.0002,lng:from.lng}});
  assert.equal(distinct.draft.step,'confirm');assert.equal(h.quoteCount,1);
});
test('si el simulador está desactivado cancelar no devuelve al menú ni cobra',async()=>{
  const h=harness();const offer=await quote(h);await h.work({button:buttonIds(offer.reply)[0]});
  const result=await h.work({text:'Cancelar viaje'});
  assert.match(result.reply.interactive.body.text,/Tu viaje no se canceló/);
  assert.deepEqual(buttonIds(result.reply),['status']);
});
