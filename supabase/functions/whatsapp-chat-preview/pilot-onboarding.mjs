// Pure WhatsApp pilot enrollment; this file does not provision accounts or authenticate senders.
const VERSION='2026-12-07';
const TERMS='https://expressviajes.online/terminos/';
const PRIVACY='https://expressviajes.online/privacidad/';
const LIFE=15*60*1000;
const hash=value=>typeof value==='string'&&/^[a-f0-9]{64}$/.test(value);
const nonce=value=>typeof value==='string'&&/^[a-f0-9]{32}$/.test(value);
const say=body=>({type:'text',text:{body}});
const menu=(body,actions)=>({type:'interactive',interactive:{type:'button',body:{text:body},
  action:{buttons:actions.map(([id,title])=>({type:'reply',reply:{id,title}}))}}});
export const notEnabled=()=>say('Este número todavía no tiene un perfil de pasajero habilitado para la Prueba de Express. No se creó ningún viaje.');
const askName=()=>say('¿Cómo te llamas? Escribe el nombre con el que quieres que te identifiquemos. No envíes tu carnet ni otros documentos por este chat.');
const termsMenu=id=>menu('Para crear tu perfil de pasajero de Prueba, revisa los términos y el aviso de privacidad.\nTérminos: '+TERMS+'\nPrivacidad: '+PRIVACY,
  [['onboard:yes:'+id,'Acepto los términos'],['onboard:no:'+id,'No aceptar']]);
function nameIn(text){
  if(typeof text!=='string'||/[\u0000-\u001f\u007f-\u009f]/u.test(text))return null;
  const name=text.normalize('NFC').trim().replace(/ +/g,' ');
  if([...name].length<2||[...name].length>65||!/^[\p{L}\p{M}][\p{L}\p{M} .’'\-]*$/u.test(name))return null;
  if(/^(hola|ver mi viaje|pedir mototaxi|cancelar|acepto|no)$/iu.test(name))return null;
  return name;
}
// Caller MUST authenticate/rate-limit/deduplicate first, then determine disposition on the server.
// disposition 'new' means no existing auth identity/profile matches the independently verified sender.
// Clock/nonce/event hash originate on the server. Onboarding/customer identity rules stay separate.
export function advancePilotEnrollment({authorized=false,disposition='denied',draft=null,event={},now,promptNonce}={}){
  const result=(reply=null,next=null,command=null)=>({reply,draft:next,command});
  if(!authorized)return result();
  if(disposition==='eligible_existing')return result(null,null,{type:'delegate_existing'});
  if(disposition!=='new'||!Number.isSafeInteger(now)||now<=0)return result(notEnabled());
  const live=draft&&Number.isSafeInteger(draft.until)&&draft.until>now&&draft.version===VERSION&&nonce(draft.nonce)?draft:null;
  const text=typeof event.text==='string'?event.text.trim():'';
  if(/^cancelar$/iu.test(text)||(live&&event.button==='onboard:no:'+live.nonce))
    return result(say('Cancelamos el registro. No se creó ningún perfil ni viaje.'));
  if(live?.step==='terms'){
    if(event.button==='onboard:yes:'+live.nonce&&hash(event.eventHash)){
      return result(askName(),{...live,step:'name',until:now+LIFE,acceptedAt:now,acceptanceEventHash:event.eventHash});
    }
    return result(termsMenu(live.nonce),live);
  }
  if(live?.step==='name'&&Number.isSafeInteger(live.acceptedAt)&&live.acceptedAt<=now&&hash(live.acceptanceEventHash)){
    const name=nameIn(text);
    if(!name||!hash(event.eventHash)||event.eventHash===live.acceptanceEventHash)return result(askName(),live);
    // Persist a durable, server-only provision job; do not acknowledge profile creation here.
    return result(null,null,{type:'prepare_preview_provision',name,termsVersion:VERSION,privacyVersion:VERSION,
      acceptedAt:live.acceptedAt,acceptanceEventHash:live.acceptanceEventHash,provisionEventHash:event.eventHash});
  }
  return nonce(promptNonce)?result(termsMenu(promptNonce),{step:'terms',version:VERSION,nonce:promptNonce,until:now+LIFE}):result(notEnabled());
}
