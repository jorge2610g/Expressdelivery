import test from 'node:test';
import assert from 'node:assert/strict';
import {advancePilotEnrollment} from '../../supabase/functions/whatsapp-chat-preview/pilot-onboarding.mjs';

const now=1796961370000, nonce='a'.repeat(32), staleNonce='b'.repeat(32);
const acceptHash='1'.repeat(64), nameHash='2'.repeat(64);
const run=over=>advancePilotEnrollment({authorized:true,disposition:'new',
  now,promptNonce:nonce,event:{text:'Hola'},...over});
const start=run;
const agree=draft=>run({draft,event:{button:'onboard:yes:'+nonce,eventHash:acceptHash}});
const enter=(draft,text='Ana Núñez',eventHash=nameHash)=>run({draft,event:{text,eventHash}});
test('solo el remitente habilitado puede iniciar, y se reutiliza el perfil habilitado',()=>{
  assert.deepEqual(run({authorized:false}),{reply:null,draft:null,command:null});
  assert.equal(run({disposition:'eligible_existing'}).command.type,'delegate_existing');
  const denied=run({disposition:'denied'});
  assert.equal(denied.command,null);
  assert.match(denied.reply.text.body,/No se creó ningún viaje/);
});
test('se requieren términos y privacidad antes de pedir nombre',()=>{
  const first=start();
  assert.equal(first.draft.step,'terms');
  assert.match(first.reply.interactive.body.text,/expressviajes\.online\/terminos\//);
  assert.match(first.reply.interactive.body.text,/expressviajes\.online\/privacidad\//);
  assert.equal(enter(first.draft,'Acepto').draft.step,'terms');
});
test('aceptación explícita, vinculada a la invitación actual y al evento',()=>{
  const {draft}=start();
  assert.equal(run({draft,event:{button:'onboard:yes:'+staleNonce,eventHash:acceptHash}}).draft.step,'terms');
  assert.equal(run({draft,event:{button:'onboard:yes:'+nonce,eventHash:'bad'}}).draft.step,'terms');
  const accepted=agree(draft);
  assert.equal(accepted.draft.step,'name');
  assert.equal(accepted.draft.acceptanceEventHash,acceptHash);
  assert.equal(accepted.command,null);
});
test('rechazo, cancelación y caducidad no crean perfil ni viaje',()=>{
  const {draft}=start();
  assert.equal(run({draft,event:{button:'onboard:no:'+nonce}}).draft,null);
  const accepted=agree(draft);
  assert.equal(enter(accepted.draft,'Cancelar').draft,null);
  const expired=run({draft:accepted.draft,now:accepted.draft.until+1,promptNonce:staleNonce,
    event:{text:'Ana Núñez',eventHash:nameHash}});
  assert.equal(expired.command,null);
  assert.equal(expired.draft.step,'terms');
  assert.equal(expired.draft.nonce,staleNonce);
  assert.equal(enter({...accepted.draft,version:'older'}).draft.step,'terms');
});
test('solo un nombre permitido y evento distinto preparan el alta, sin confirmar todavía',()=>{
  const accepted=agree(start().draft);
  for(const text of ['Hola','<script>','087221','Ana\nNúñez'])
    assert.equal(enter(accepted.draft,text).command,null);
  assert.equal(enter(accepted.draft,'Ana Núñez',acceptHash).command,null);
  const finished=enter(accepted.draft,' Ana  Nu\u0301n\u0303ez ');
  assert.equal(finished.reply,null);
  assert.deepEqual(finished.command,{type:'prepare_preview_provision',name:'Ana Núñez',termsVersion:'2026-12-07',
    privacyVersion:'2026-12-07',acceptedAt:now,acceptanceEventHash:acceptHash,provisionEventHash:nameHash});
});
