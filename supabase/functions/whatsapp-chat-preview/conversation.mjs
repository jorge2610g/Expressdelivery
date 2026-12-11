const MIN = 60_000;
const draftLife = 10 * MIN;
const quoteLife = 2 * MIN;
export const replyText = text => ({type:'text',text:{body:text}});

export function replyButtons(text, actions) {
  return {type:'interactive', interactive:{type:'button',body:{text},
    action:{buttons: actions.map(([id,title])=>({type:'reply',reply:{id,title}}))}}};
}
export function requestPin(text) {
  return {type:'interactive', interactive:{type:'location_request_message',
    body:{text}, action:{name:'send_location'}}};
}
const validPin = p => typeof p?.lat === 'number' && typeof p?.lng === 'number' &&
  Number.isFinite(p.lat) && Number.isFinite(p.lng) &&
  Math.abs(p.lat) <= 90 && Math.abs(p.lng) <= 180;
// GPS jitter can make the current-location pin arrive a few meters away from pickup.
const samePlace = (a,b) => {
  if (!validPin(a) || !validPin(b)) return false;
  const rad=Math.PI/180;
  const lat=(b.lat-a.lat)*rad, lng=(b.lng-a.lng)*rad;
  const hav=Math.sin(lat/2)**2+Math.cos(a.lat*rad)*Math.cos(b.lat*rad)*Math.sin(lng/2)**2;
  return 12_742_000*Math.asin(Math.sqrt(Math.min(1,hav)))<=15;
};
const hello = () => replyButtons('Express Mototaxi · Prueba en Iquique',[
  ['order','Pedir mototaxi'], ['status','Ver mi viaje'],
]);
const origin = () => requestPin('Comparte el punto de recogida. Si no estás allí, mueve el pin antes de enviarlo.');
const destination = (reason='') => replyText((reason ? reason+'\n\n' : '') +
  '📍 ¿A dónde vas? Toca 📎 (o +) → Ubicación, mueve el pin hasta tu destino y envía ese punto. No toques «Enviar mi ubicación actual».');
const fareText = amount => '$' + String(amount).replace(/\B(?=(\d{3})+(?!\d))/g,'.') + ' CLP';
const statusText = {
  searching:'Estamos buscando un conductor de Prueba.',
  assigned:'Un conductor de Prueba aceptó el viaje.',
  driver_assigned:'Un conductor de Prueba aceptó el viaje.',
  driver_arriving:'Tu conductor de Prueba va hacia el punto de recogida.',
  driver_waiting:'Tu conductor de Prueba está esperando en el punto de recogida.',
  in_progress:'El viaje de Prueba está en curso.',
  completed:'El viaje de Prueba terminó.',
  cancelled:'El viaje de Prueba se canceló.',
  expired:'La búsqueda venció sin conductor.',
};
const quoteMessage = s => replyButtons(
  'Precio fijo: ' + fareText(s.quote.amount) + '. Pago en efectivo. Confirma solo si quieres pedir el mototaxi.',
  [['yes:'+s.quote.id,'Confirmar viaje'],['edit:'+s.quote.id,'Cambiar destino'],['cancel:'+s.quote.id,'Cancelar']],
);
const newDraft = now => ({step:'pickup',until:now+draftLife});
const current = (s, now) => s && Number.isFinite(s.until) && s.until>now;

const debtCopy = d => 'Tienes Bs '+d.amount+' pendientes de Prueba por la cancelación del viaje del '+d.when
  +', de '+(d.from||'origen registrado')+' a '+(d.to||'destino registrado')+'. Paga por QR para confirmar el nuevo viaje.';
const debtOffer = d => replyButtons(debtCopy(d),[['qr:'+d.invoice,'Pagar por QR']]);
const statusButton = text => replyButtons(text,[['status','Ver mi viaje']]);
const cancelOffer = (id,r) => replyButtons(r.amount===2
  ? 'Tu conductor ya va en camino. Si cancelas, quedarán Bs 2 pendientes (simulación de Prueba, sin cobro real).'
  : 'Puedes cancelar este viaje sin costo. ¿Quieres cancelarlo?',
  [['cx'+r.amount+':'+id,'Confirmar cancelar'],['keep','Seguir con el viaje']]);
export async function advance({draft, lastRide, event, now, api}) {
  const s = current(draft,now) ? draft : null;
  const text = typeof event.text === 'string' ? event.text.normalize('NFD')
    .replace(/\p{Diacritic}/gu,'').trim().toLowerCase() : '';
  const button = event.button;
  const response = (reply, draft=s, ride=lastRide) => ({reply,draft,ride});
  if (button==='status' || text==='ver mi viaje') {
    if (!lastRide) return response(replyText('Todavía no tienes un viaje pedido por este chat.'));
    const status = await api.status(lastRide);
    const label=statusText[status] ?? 'No hay un estado disponible para ese viaje.';
    if (api.cancel && ['searching','assigned','driver_assigned','driver_arriving'].includes(status)) {
      const q=await api.cancel(lastRide,null);
      if(q?.state==='quote')return response(replyButtons(label,[['cquote:'+lastRide,'Cancelar viaje']]));
    }
    return response(replyText(label));
  }
  if (button==='keep') return response(statusButton('Sigues con tu viaje. No se canceló ni se generó ningún cargo.'));
  if (!api.cancel && (text==='cancelar viaje'||(typeof button==='string'&&/^(cquote|cx0|cx2):/.test(button)))) {
    return response(statusButton('La cancelación por WhatsApp no está disponible ahora. Tu viaje no se canceló ni se hizo ningún cobro.'));
  }
  if (api.cancel && ((typeof button==='string'&&/^(cquote|cx0|cx2):/.test(button))||text==='cancelar viaje')) {
    const [operation,id]=text==='cancelar viaje'&&!button?['cquote',lastRide]:button.split(':');
    if (!lastRide || id!==lastRide) return response(statusButton('Ese botón no corresponde a tu viaje actual.'));
    const r=await api.cancel(id,operation==='cquote'?null:Number(operation.slice(2)));
    if(r?.state==='quote')return response(cancelOffer(id,r));
    if(r?.state==='cancelled')return response(replyText(r.amount===2?'Viaje cancelado. Quedaron Bs 2 pendientes de Prueba.':'Tu viaje fue cancelado sin costo.'),null);
    return response(statusButton('El viaje ya no se puede cancelar desde este chat en este estado.'));
  }
  if (api.debt && typeof button==='string' && /^(qr|paytest):[0-9a-f-]{36}$/.test(button)) {
    const [act,id]=button.split(':');
    const r=await api.debt(act==='qr'?'qr':'pay',id);
    if(act==='qr'&&r?.state==='due'){
      return response({...replyButtons('QR de Prueba. No hagas ninguna transferencia. Para comprobar el flujo, toca «Simular pago».',[['paytest:'+id,'Simular pago']]),simQr:true});
    }
    if(act==='paytest'&&r?.state==='paid'){
      if(s?.step==='confirm'&&s.quote.until>now)
        return response(replyButtons('Pago de Prueba confirmado. '+quoteMessage(s).interactive.body.text,
          [['yes:'+s.quote.id,'Confirmar viaje'],['edit:'+s.quote.id,'Cambiar destino']]));
      if(s?.step==='confirm')return response(destination('Pago de Prueba confirmado. La tarifa venció.'),{step:'destination',pickup:s.pickup,until:now+draftLife});
      return response(hello());
    }
    return response(replyText('Ese pago de Prueba no está disponible. Vuelve a confirmar tu solicitud para consultar el saldo.'));
  }
  if (button==='order' || text==='pedir mototaxi') {
    return response(origin(),newDraft(now));
  }
  if (text==='hola') {
    if (s?.step==='pickup') return response(origin());
    if (s?.step==='destination') return response(destination());
    if (s?.step==='confirm' && s.quote.until>now) return response(quoteMessage(s));
    return response(hello(),null);
  }
  if (text==='cancelar') return response(lastRide && !s ? statusButton('Para revisar o cancelar un viaje enviado, toca «Ver mi viaje».') : replyText('Cancelé este pedido sin enviarlo al conductor.'),null);
  if (typeof button==='string' && /^(yes|edit|cancel):/.test(button)) {
    const [action,id]=button.split(':');
    if (!s || s.step!=='confirm' || id!==s.quote.id) {
      return response(replyText('Ese botón pertenece a una cotización anterior. Escribe «Hola» para continuar.'));
    }
    if (action==='cancel') return response(replyText('Cancelé este pedido sin enviarlo al conductor.'),null);
    if (action==='edit' || s.quote.until<=now) {
      const reason=action==='edit'?'':'La tarifa venció.';
      return response(destination(reason),
        {step:'destination',pickup:s.pickup,until:now+draftLife});
    }
    const result=await api.confirm(s.quote);
    if (result?.state==='debt' && result.debt) return response(debtOffer(result.debt));
    if (result?.state==='price_changed') {
      return response(destination('El precio cambió y no se pidió ningún viaje.'),
        {step:'destination',pickup:s.pickup,until:now+draftLife});
    }
    if (result?.state==='existing_active') {
      return response(replyText('Ya hay un viaje de Prueba activo. Escribe «Ver mi viaje» para revisar su estado.'),null,result.id);
    }
    if (result?.state!=='created' || typeof result.id!=='string') {
      return response(replyText('No pude comprobar la confirmación. Vuelve a tocar el mismo botón; no se creará un pedido duplicado.'));
    }
    return response(statusButton('Listo, envié tu solicitud a los conductores disponibles en tu zona.'),null,result.id);
  }
  if (validPin(event.pin)) {
    if (s?.step!=='pickup' && s?.step!=='destination') return response(hello(),null);
    if (s.step==='pickup') {
      if (!await api.covered(event.pin)) return response(requestPin('Ese origen queda fuera de Iquique. Envía otro pin.'));
      return response(destination(),{step:'destination',pickup:event.pin,until:now+draftLife});
    }
    if (samePlace(s.pickup,event.pin)) {
      return response(destination('Enviaste el mismo punto de recogida o uno muy cercano. Tu recogida quedó guardada. Para enviar el destino, sigue estos pasos:'));
    }
    if (!await api.covered(event.pin)) return response(destination('Ese destino está fuera de nuestra zona de servicio. Envía otro pin.'));
    const q=await api.quote(s.pickup,event.pin);
    if (!q || q.currency!=='CLP' || q.mode!=='fixed' ||
        !Number.isSafeInteger(q.amount) || q.amount<=0 || typeof q.id!=='string') {
      return response(destination('No hay una tarifa fija válida para ese destino. Revisa la ubicación y envía otro pin.'));
    }
    const quote={...q,until:now+quoteLife};
    const next={step:'confirm',pickup:s.pickup,quote,until:now+draftLife};
    return response(quoteMessage(next),next);
  }
  if (s?.step==='pickup') return response(origin());
  if (s?.step==='destination') return response(destination());
  if (s?.step==='confirm' && s.quote.until>now) return response(quoteMessage(s));
  return response(hello(),null);
}
