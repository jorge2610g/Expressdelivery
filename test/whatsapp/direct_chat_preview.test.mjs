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
