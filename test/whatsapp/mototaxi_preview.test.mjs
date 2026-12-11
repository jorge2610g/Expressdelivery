import assert from 'node:assert/strict';
import {test} from 'node:test';
import {webcrypto} from 'node:crypto';
import {createHandler} from '../../supabase/functions/whatsapp-mototaxi-preview/handler.mjs';

if (!globalThis.crypto) globalThis.crypto = webcrypto;
const now = 1750000000000;
const receiver = '59100000000';
const expectedPhone = '1582254808296363';
const secret = 'unit-test-secret';
const env = {
  META_APP_SECRET:secret, EXPRESS_WA_RIDE_VERIFY_TOKEN:'test-handshake-only',
  EXPRESS_WA_RIDE_TEST_PHONE:receiver, EXPRESS_WA_RIDE_ACCESS_TOKEN:'fake',
  EXPRESS_WA_RIDE_END_EPOCH:String(now/1000+300), EXPRESS_WA_RIDE_ENABLED:'true',
};

function event(overrides={}, sender=expectedPhone, account='1823862745472643') {
  return {object:'whatsapp_business_account',entry:[{id:account,changes:[{
    field:'messages',value:{metadata:{phone_number_id:sender},messages:[{
      type:'text',from:receiver,id:'wamid.test',timestamp:String(now/1000),
      text:{body:'  Hola  '},...overrides,
    }]},
  }]}]};
}

async function request(payload, key=secret) {
  const bytes = new TextEncoder().encode(JSON.stringify(payload));
  const signer = await crypto.subtle.importKey('raw', new TextEncoder().encode(key),
    {name:'HMAC',hash:'SHA-256'},false,['sign']);
  const sig = Buffer.from(await crypto.subtle.sign('HMAC',signer,bytes)).toString('hex');
  return new Request('https://example.org/',{
    method:'POST',body:bytes,headers:{'x-hub-signature-256':'sha256='+sig},
  });
}

function harness(extra={}) {
  const sent=[], forwarded=[], seen=new Set();
  const handle=createHandler({
    now:()=>now, env:k=>env[k],
    forward:async(raw)=>{forwarded.push(new TextDecoder().decode(raw));return true;},
    claim:async(hash)=>{const fresh=!seen.has(hash);seen.add(hash);return fresh;},
    send:async(message)=>sent.push(message), ...extra,
  });
  return {handle,sent,forwarded};
}

test('Meta GET handshake returns the challenge only with the dedicated secret', async()=>{
  const {handle}=harness();
  const uri='https://example.org/?hub.mode=subscribe&hub.challenge=42&hub.verify_token=';
  assert.equal(await (await handle(new Request(uri+'test-handshake-only'))).text(),'42');
  assert.equal((await handle(new Request(uri+'wrong'))).status,403);
});

test('duplicate inbound Hola sends one official link and preserves signed payloads', async()=>{
  const {handle,sent,forwarded}=harness();
  const p=event();
  await Promise.all([handle(await request(p)),handle(await request(p))]);
  assert.equal(sent.length,1);
  assert.equal(forwarded.length,2);
  assert.deepEqual(JSON.parse(forwarded[0]),p);
  assert.equal(sent[0].recipient,receiver);
  const actual=new URL(sent[0].url);
  assert.equal(actual.origin,'https://expressviajes.online');
  assert.deepEqual([...actual.searchParams.keys()],['mototaxi_prueba']);
  assert.match(actual.searchParams.get('mototaxi_prueba'),/^[a-f0-9-]{36}$/);
});

test('does not answer unknown, stale, wrong-number, status or forged events', async()=>{
  const {handle,sent,forwarded}=harness();
  for (const p of [event({from:'other'}),event({text:{body:'adiós'}}),
    event({timestamp:String(now/1000-301)}),event({},'other'),event({},expectedPhone,'other'),
    event({type:'status',text:null})]) {
    assert.equal((await handle(await request(p))).status,200);
  }
  assert.equal((await handle(await request(event(),'wrong'))).status,403);
  assert.equal(forwarded.length,6);
  assert.equal(sent.length,0);
});

test('disabled or expired pilot preserves original webhook without sending', async()=>{
  const h=harness({env:k=>k==='EXPRESS_WA_RIDE_END_EPOCH'?String(now/1000-1):env[k]});
  await h.handle(await request(event()));
  assert.equal(h.forwarded.length,1);
  assert.equal(h.sent.length,0);
  const failed=harness({forward:async()=>false});
  assert.equal((await failed.handle(await request(event()))).status,503);
  assert.equal(failed.sent.length,0);
});

test('preserves one-send limit when the Graph result is uncertain', async()=>{
  let attempts=0;
  const {handle}=harness({send:async()=>{attempts++;throw Error('test timeout');}});
  await handle(await request(event()));
  await handle(await request(event()));
  assert.equal(attempts,1);
});
