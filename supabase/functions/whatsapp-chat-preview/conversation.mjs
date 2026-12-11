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
const hello = () => replyButtons('Express Mototaxi · Prueba en Iquique',[
  ['order','Pedir mototaxi'], ['status','Ver mi viaje'],
]);
const origin = () => requestPin('Comparte el punto de recogida. Si no estás allí, mueve el pin antes de enviarlo.');
const destination = () => requestPin('Ahora envía el pin del destino. No envíes tu ubicación actual si no es el destino.');
const fareText = amount => '$' + String(amount).replace(/\B(?=(\d{3})+(?!\d))/g,'.') + ' CLP';
const statusText = {
  searching:'Estamos buscando un conductor de Prueba.',
  assigned:'Un conductor de Prueba aceptó el viaje.',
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

export async function advance({draft, lastRide, event, now, api}) {
  const s = current(draft,now) ? draft : null;
  const text = typeof event.text === 'string' ? event.text.normalize('NFD')
    .replace(/\p{Diacritic}/gu,'').trim().toLowerCase() : '';
  const button = event.button;
  const response = (reply, draft=s, ride=lastRide) => ({reply,draft,ride});
  if (button==='status' || text==='ver mi viaje') {
    if (!lastRide) return response(replyText('Todavía no tienes un viaje pedido por este chat.'));
    const status = await api.status(lastRide);
    return response(replyText(statusText[status] ?? 'No hay un estado disponible para ese viaje.'));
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
  if (text==='cancelar') return response(replyText('Cancelé este pedido sin enviarlo al conductor.'),null);
  if (typeof button==='string' && /^(yes|edit|cancel):/.test(button)) {
    const [action,id]=button.split(':');
    if (!s || s.step!=='confirm' || id!==s.quote.id) {
      return response(replyText('Ese botón pertenece a una cotización anterior. Escribe «Hola» para continuar.'));
    }
    if (action==='cancel') return response(replyText('Cancelé este pedido sin enviarlo al conductor.'),null);
    if (action==='edit' || s.quote.until<=now) {
      const prefix=action==='edit'?'':'La tarifa venció. ';
      return response(requestPin(prefix+'Envía el pin del destino para calcular el precio de nuevo.'),
        {step:'destination',pickup:s.pickup,until:now+draftLife});
    }
    const result=await api.confirm(s.quote);
    if (result?.state==='price_changed') {
      return response(requestPin('El precio cambió y no se pidió ningún viaje. Envía de nuevo el destino para ver el precio actualizado.'),
        {step:'destination',pickup:s.pickup,until:now+draftLife});
    }
    if (result?.state==='existing_active') {
      return response(replyText('Ya hay un viaje de Prueba activo. Escribe «Ver mi viaje» para revisar su estado.'),null,result.id);
    }
    if (result?.state!=='created' || typeof result.id!=='string') {
      return response(replyText('No pude comprobar la confirmación. Vuelve a tocar el mismo botón; no se creará un pedido duplicado.'));
    }
    return response(replyText('Listo. Envié el pedido a conductores de Prueba. Escribe «Ver mi viaje» cuando quieras revisar si aceptaron.'),null,result.id);
  }
  if (validPin(event.pin)) {
    if (s?.step!=='pickup' && s?.step!=='destination') return response(hello(),null);
    if (s.step==='pickup') {
      if (!await api.covered(event.pin)) return response(requestPin('Ese origen queda fuera de Iquique. Envía otro pin.'));
      return response(destination(),{step:'destination',pickup:event.pin,until:now+draftLife});
    }
    if (s.pickup.lat===event.pin.lat && s.pickup.lng===event.pin.lng) {
      return response(requestPin('El destino coincide con el origen. Envía otro pin.'));
    }
    const q=await api.quote(s.pickup,event.pin);
    if (!q || q.currency!=='CLP' || q.mode!=='fixed' ||
        !Number.isSafeInteger(q.amount) || q.amount<=0 || typeof q.id!=='string') {
      return response(requestPin('No hay una tarifa fija válida para ese destino. Revisa la ubicación y envía otro pin.'));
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
