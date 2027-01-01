"""Pantalla 2 del conductor: llega una solicitud, su oferta, la espera y la lista «Solicitudes».

Fuente de los datos y reglas en la app (lib/video_style_home.dart): _DriverRequestPopup, _RequestActions, _RequestCountdownRing,
_DriverOfferWaitingOverlay, _showDriverRequests, _driverWalletNote; y driverCounterOfferRules (lib/driver_floating_offer_data.dart).
"""
from pedidos import B, I, IF, FOR, BT, SIM
import logos
INK, MUT, LINE, SOFT = '#111827', '#4B5563', '#E5E7EB', '#E6EEFC'
SH = 'box-shadow:0 3px 12px rgba(17,24,39,.18);'
CUT = 'white-space:nowrap;overflow:hidden;text-overflow:ellipsis;'

# ---- Ruta en el mapa: punteada hasta la recogida, llena de A a B ----
def pin(k): return f'<div style="{{{{r{k}}}}}"><div style="{{{{unturn}}}}"><div style="position:absolute;left:-15px;top:-15px;width:30px;height:30px;box-sizing:border-box;border-radius:15px;border:3px solid #FFFFFF;background:{B if k == "A" else "#0B3E91"};box-shadow:0 2px 6px rgba(17,24,39,.35);color:#FFFFFF;font-family:Roboto,sans-serif;font-size:14px;font-weight:900;display:flex;align-items:center;justify-content:center">{IF("pinShop", I("storefront", 17, "#FFFFFF")) + IF("pinTx", "{{tA}}", "true") if k == "A" else "{{tB}}"}</div></div></div>'
ROUTE = IF('onRoute', f'<svg width="2" height="2" viewBox="0 0 2 2" style="position:absolute;left:0;top:0;overflow:visible" fill="none" stroke-linecap="round" stroke-linejoin="round"><path d="{{{{dNext}}}}" stroke="#8E98AA" stroke-width="{{{{w5}}}}"></path><path d="{{{{dTrip}}}}" stroke="#FFFFFF" stroke-width="{{{{w9}}}}"></path><path d="{{{{dGo}}}}" stroke="#0B3E91" stroke-width="{{{{w4}}}}" stroke-dasharray="{{{{wd}}}}"></path><path d="{{{{dTrip}}}}" stroke="{B}" stroke-width="{{{{w5}}}}"></path></svg>' + pin('A') + pin('B'))

def ring(size): return f'<span role="timer" style="{{{{ring}}}}"><span style="width:{size-10}px;height:{size-10}px;border-radius:50%;background:#FFFFFF;display:flex;align-items:center;justify-content:center;font-weight:900;font-variant-numeric:tabular-nums;{{{{ringTx}}}}">{{{{left}}}}</span></span>'
def dots(): return f'<span aria-hidden="true" style="width:20px;display:flex;flex-direction:column;align-items:center;padding:6px 0"><span style="width:10px;height:10px;box-sizing:border-box;border-radius:5px;border:3px solid {B}"></span><span style="flex:1;width:2px;background:#A9C2F0"></span><span style="width:10px;height:10px;border-radius:2px;background:#0B3E91"></span></span>'
def tile(t, v): return f'<span style="flex:1;min-width:0;padding:8px 10px;border-radius:14px;background:#F1F3F6;display:flex;flex-direction:column;gap:2px"><span style="font-size:12px;color:{MUT}">{t}</span><span style="font-size:15px;font-weight:900;{CUT}">{v}</span></span>'

CARD = 'position:absolute;left:12px;right:12px;right:12px;bottom:16px;z-index:6;background:#FFFFFF;border-radius:28px;box-shadow:0 6px 24px rgba(17,24,39,.24);padding:16px;box-sizing:border-box;max-height:{{{{cardMax}}}};{{{{letra}}}};'
def big(h):
    # el tamaño de cada letra sigue al que eligió el conductor en su teléfono
    import re
    return re.sub(r'font-size:([\d.]+)px', r'font-size:calc(var(--f,1)*\1px)', h)
PHOTO = f'<span role="img" aria-label="Foto del pasajero" style="width:44px;height:44px;flex:none;border-radius:22px;background:{SOFT};color:#0B3E91;font-size:15px;font-weight:900;display:flex;align-items:center;justify-content:center">{{{{j.ini}}}}</span>'
HEAD = f'''<div style="flex:none;display:flex;flex-wrap:wrap;align-items:center;gap:8px 10px">{ring(56)}{IF('j.ok', PHOTO, 'true')}{IF('j.local', logos.HTML)}<div style="flex:1;min-width:{{{{nameW}}}};display:flex;flex-direction:column;gap:3px"><span style="display:flex;align-items:center;gap:5px;font-size:18px;font-weight:900"><span style="{CUT}">{{{{j.name}}}}</span>{IF('j.ok', I('verified', 18, B), 'true')}</span><span style="font-size:13px;color:{MUT};{CUT}">{{{{j.sub}}}}</span></div><div style="{{{{priceBox}}}}"><span style="font-size:12px;font-weight:700;color:{MUT}">{{{{j.priceL}}}}</span><span style="{{{{j.priceSt}}}}">{{{{j.price}}}}</span></div></div>'''
MID = f'''<div data-mid="1" class="nosb" tabindex="0" aria-label="Detalle de la solicitud" style="flex:0 1 auto;min-height:0;overflow-y:auto;display:flex;flex-direction:column;gap:12px;{{{{fade}}}}">
{IF('j.under', '<span style="flex:none;font-size:14.5px;line-height:1.35;font-weight:800;color:#14522C;text-align:center;text-wrap:balance">{{{{j.under}}}}</span>'.replace('{{{{', '{{').replace('}}}}', '}}'))}
{IF('j.hasTag', '<div style="flex:none;display:flex;flex-wrap:wrap;gap:6px">' + FOR('j.tags', 't', '<span style="{{t.st}}">{{t.t}}</span>', 1) + '</div>')}
{FOR('j.notes', 'n', '<div style="{{n.st}}"><span class="mi" style="font-size:19px">{{n.ic}}</span><span>{{n.t}}</span></div>', 1)}
<div style="flex:none;display:flex;gap:8px">{dots()}<div style="flex:1;min-width:0;display:flex;flex-direction:column;gap:8px"><span style="display:flex;flex-direction:column"><span style="font-size:12px;color:{MUT}">{{{{j.fromL}}}}</span><span style="font-size:15px;font-weight:800">{{{{j.from}}}}</span></span><span style="display:flex;flex-direction:column"><span style="font-size:12px;color:{MUT}">{{{{j.toL}}}}</span><span style="font-size:15px;font-weight:800">{{{{j.to}}}}</span></span></div></div>
<div style="flex:none;display:flex;gap:8px">{tile('A recoger', '{{j.pick}}')}{IF('j.hasDest', tile('Viaje', '{{j.km}}') + tile('Pago', '{{j.pay}}'), 'true')}</div></div>'''
ACTS = f'''<div style="flex:none;display:flex;flex-direction:column;gap:10px">{IF('j.free', '<div role="group" aria-label="Pedir más por este viaje" style="display:flex;gap:8px">' + FOR('steps', 's', BT('s.pick', '{{s.st}}', '{{s.t}}', 'aria-pressed="{{s.on}}"'), 3) + '</div>', 'true')}
<div style="display:flex;align-items:center;gap:10px">{BT('reject', 'width:56px;height:56px;flex:none;border:none;border-radius:28px;background:#FEF2F2;padding:0;display:flex;align-items:center;justify-content:center', I('close', 26, '#D92D20'), 'aria-label="{{j.noTx}}"')}{BT('accept', f'flex:1;min-width:0;min-height:56px;border:none;border-radius:28px;background:{B};color:#FFFFFF;padding:4px 8px;font-size:17px;line-height:1.15;font-weight:900', '{{go}}')}</div></div>'''
POP = IF('isJob', f'''<div style="position:absolute;left:12px;right:12px;top:26px;z-index:6;display:flex;align-items:center;justify-content:center">{BT('reject', f'position:absolute;left:0;width:48px;height:48px;border:none;border-radius:24px;background:#FFFFFF;padding:0;display:flex;align-items:center;justify-content:center;{SH}', I('close', 24, INK), 'aria-label="Cerrar la solicitud"')}<span style="height:44px;padding:0 20px;border-radius:22px;background:#0B3E91;color:#FFFFFF;font-size:16px;font-weight:900;display:flex;align-items:center;{SH}">{{{{j.title}}}}</span></div>
<section data-card="1" aria-label="Solicitud" style="{CARD.replace('{{{{', '{{').replace('}}}}', '}}')}display:flex;flex-direction:column;gap:12px">{big(HEAD + MID + ACTS)}</section>''')

WAIT = IF('isWait', f'''<section data-card="1" aria-label="Oferta enviada" style="{CARD.replace('{{{{', '{{').replace('}}}}', '}}')}display:flex;flex-direction:column;align-items:center;gap:12px;padding:22px 20px;text-align:center">{ring(72)}<span style="font-size:20px;line-height:1.2;font-weight:900">Esperando confirmación del pasajero</span><span style="padding:7px 14px;border-radius:16px;background:{SOFT};color:#0B3E91;font-size:15px;font-weight:800">Tu oferta: {{{{sent}}}}</span><span style="font-size:14px;line-height:1.4;color:{MUT}">Mientras esperas no te llegará otra solicitud.</span>{BT('simYes', SIM, 'Simular: el pasajero acepta')}</section>''')

DTX = f'min-height:44px;border:none;border-radius:22px;padding:0 18px;font-size:14.5px;font-weight:800'
OFFER = IF('isOffer', BT('offerNo', 'position:absolute;inset:0;width:100%;border:none;padding:0;background:rgba(17,24,39,.45);z-index:10', '', 'aria-label="Cerrar"') + f'''<div role="dialog" aria-label="Enviar oferta" style="position:absolute;left:40px;right:40px;top:250px;z-index:11;background:#FFFFFF;border-radius:28px;padding:24px 24px 16px;box-sizing:border-box;display:flex;flex-direction:column;gap:16px;{{{{letra}}}}">''' + big(f'''<span style="font-size:22px;font-weight:700">Enviar oferta</span>
<label style="display:flex;flex-direction:column;gap:2px;border-bottom:2px solid {B};padding-bottom:4px"><span style="font-size:12.5px;color:{B}">Tu tarifa</span><input value="{{{{qp}}}}" onInput="{{{{qType}}}}" onChange="{{{{qType}}}}" inputmode="decimal" aria-label="Tu tarifa" style="width:100%;height:32px;border:none;outline:none;background:transparent;padding:0;font-family:inherit;font-size:18px;color:{INK}"></label>
<div style="display:flex;justify-content:flex-end;gap:8px">{BT('offerNo', DTX + f';background:transparent;color:{B}', 'Cancelar')}{BT('offerSend', DTX + f';background:{B};color:#FFFFFF', 'Enviar')}</div>''') + '</div>')
ROW = BT('q.open', f'width:100%;border:1px solid {LINE};border-radius:22px;background:#FFFFFF;padding:14px;display:flex;flex-direction:column;gap:10px;text-align:left;color:{INK}',
  f'<span style="display:flex;align-items:center;gap:10px"><span style="width:42px;height:42px;flex:none;border-radius:21px;background:{SOFT};display:flex;align-items:center;justify-content:center"><span class="mi" style="font-size:23px;color:{B}">{{{{q.icon}}}}</span></span><span style="flex:1;min-width:0;display:flex;flex-direction:column;gap:2px"><span style="font-size:16px;font-weight:900;{CUT}">{{{{q.kind}}}}</span><span style="font-size:13px;color:{MUT};{CUT}">{{{{q.near}}}}</span></span><span style="font-size:20px;font-weight:900;color:{B};white-space:nowrap">{{{{q.price}}}}</span></span>'
  + f'<span style="display:flex;gap:6px">{dots()}<span style="flex:1;min-width:0;display:flex;flex-direction:column;gap:6px"><span style="font-size:14.5px;font-weight:800;{CUT}">{{{{q.from}}}}</span><span style="font-size:14.5px;color:{MUT};{CUT}">{{{{q.to}}}}</span></span></span>'
  + '<span style="display:flex;flex-wrap:wrap;gap:6px">' + FOR('q.chips', 'c', f'<span style="height:28px;padding:0 10px;border-radius:14px;background:#F1F3F6;font-size:12.5px;font-weight:700;display:flex;align-items:center;gap:5px"><span class="mi" style="font-size:15px;color:{MUT}">{{{{c.i}}}}</span>{{{{c.t}}}}</span>', 3) + '</span>')
LIST = IF('isList', BT('closeList', 'position:absolute;inset:0;width:100%;border:none;padding:0;background:rgba(17,24,39,.35);z-index:7', '', 'aria-label="Cerrar solicitudes"') + f'''<div role="dialog" aria-label="Solicitudes activas" style="position:absolute;left:0;right:0;bottom:0;height:78%;z-index:8;background:#FFFFFF;border-radius:28px 28px 0 0;display:flex;flex-direction:column">
<div style="height:26px;flex:none;display:flex;align-items:center;justify-content:center"><span style="width:44px;height:5px;border-radius:3px;background:#D1D5DB"></span></div>
<div style="flex:none;padding:2px 8px 10px 18px;display:flex;align-items:center;gap:10px"><span style="font-size:22px;font-weight:900">Solicitudes activas</span><span style="min-width:32px;height:30px;box-sizing:border-box;padding:0 9px;border-radius:15px;background:{{{{cntBg}}}};color:{{{{cntFg}}}};font-size:15px;font-weight:900;display:flex;align-items:center;justify-content:center">{{{{count}}}}</span><span style="flex:1"></span>{BT('closeList', 'width:48px;height:48px;border:none;background:transparent;padding:0;display:flex;align-items:center;justify-content:center', I('close', 24, INK), 'aria-label="Cerrar"')}</div>
<div class="nosb" style="flex:1;min-height:0;overflow-y:auto;padding:4px 14px 20px;display:flex;flex-direction:column;gap:10px">{FOR('reqs', 'q', ROW, 3)}{IF('noReq', f'<div style="flex:1;display:flex;flex-direction:column;align-items:center;justify-content:center;gap:10px;text-align:center;padding-bottom:60px"><span style="width:72px;height:72px;border-radius:36px;background:{SOFT};display:flex;align-items:center;justify-content:center">{I("radar", 36, B)}</span><span style="font-size:18px;font-weight:900">No hay solicitudes activas</span><span style="max-width:260px;font-size:14px;line-height:1.4;color:{MUT}">Cuando llegue una, aparecerá aquí y también te avisaremos en Inicio.</span></div>')}</div></div>''')

WAIT = big(WAIT)
HTML = POP + WAIT + LIST + OFFER
STEPS = [('list', '2. Solicitudes activas (solo ofertados)'), ('empty', '2b. No hay solicitudes'), ('offer', '2c. Llega un viaje ofertado'), ('counter', '2d. El conductor pide más'), ('wait', '2e. Esperando al pasajero'), ('fixed', '2f. Llega un viaje a precio fijo'), ('coupon', '2g. Precio fijo con cupón'), ('gratis', '2h. Viaje gratis con cupón'), ('wallet', '2i. Pagado con billetera'), ('sched', '2j. Viaje programado'), ('wet', '2k. Con adicional por lluvia'), ('queued', '2l. Viaje en espera'), ('parcel', '2m. Llega un envío ofertado'), ('parcelfix', '2n. Llega un envío a precio fijo'), ('market', '2o. Llega un pedido de restaurante'), ('nologo', '2o2. Restaurante sin logo'), ('super', '2p. Llega un pedido de supermercado'), ('parcelshop', '2q. Llega un envío de un local'), ('quote', '2r. Llega un viaje sin precio'), ('qtype', '2s. Pon tu precio'), ('qwait', '2t. Esperando al pasajero'), ('low', '2u. Ofrece menos de lo sugerido'), ('nodest', '2v. Llega un viaje sin destino')]

JS = logos.JS + r"""
    // ---- Solicitudes ---- metros en el mapa; go: del conductor a la recogida, trip: de A a B
    const M = (n) => (st.bs || st.md ? 'Bs ' : '$ ') + String(n).replace(/\B(?=(\d{3})+$)/g, '.');
    const R = { a: { go: [[0, 0], [0, -45], [-310, -45], [-310, -165]], trip: [[-310, -165], [290, -165], [290, -525]], from: '18 de Septiembre con Sotomayor', to: 'Vivar con Serrano', pick: '350 m', km: '1,0 km', min: '3 min' },
      b: { go: [[0, 0], [0, -45], [50, -45], [50, 315]], trip: [[50, 315], [-430, 315], [-430, 75]], from: 'Obispo Labbé con O’Higgins', to: 'Juan Martínez con Zegers', pick: '320 m', km: '0,7 km', min: '2 min' },
      c: { go: [[0, 0], [0, -45], [170, -45], [170, 195]], trip: [[170, 195], [530, 195], [530, -285]], from: 'Ramírez con Orella', to: 'Amunátegui con Bolívar', pick: '260 m', km: '0,8 km', min: '3 min' },
      d: { go: [[0, 0], [0, -45], [-190, -45], [-190, 75]], trip: [[-190, 75], [50, 75], [50, -525]], from: 'Arturo Fernández con Zegers', to: 'Obispo Labbé con Serrano', pick: '200 m', km: '0,8 km', min: '3 min' } };
    const P = { r: 'a', title: 'Solicitud de viaje', name: 'Camila R.', ok: true, ini: 'CR', sub: '★ 4.9 (37)', kind: 'Mototaxi', fare: 1500, pay: 'Efectivo', priceL: 'Ofrece', secs: 30, free: true };
    const F = { ...P, free: false, priceL: 'Precio fijo', secs: 15, fixed: true };
    const J = { offer: P, counter: P, fixed: F,
      coupon: { ...F, priceL: 'Paga el pasajero', note: ['confirmation_number', 'Cobras $ 1.500 y $ 500 del cupón van a tu billetera. Total $ 2.000.', 1] },
      gratis: { ...F, priceL: 'Express te paga', pay: 'Express', note: ['card_giftcard', 'Viaje gratis con cupón: no cobres. $ 1.500 van a tu billetera.', 1] },
      wallet: { ...F, pay: 'Billetera', note: ['account_balance_wallet', 'No cobres: pagó con su billetera Express. $ 1.500 van a tu billetera.', 1] },
      sched: { ...P, r: 'c', name: 'Luis M.', ini: 'LM', sub: '★ 4.7 (12)', kind: 'Mototaxi', fare: 2800, at: '18:30', note: ['event', 'Viaje programado: sale a las 18:30.', 0] },
      wet: { ...P, extra: 200, note: ['water_drop', 'Adicional por lluvia + $ 200', 0] },
      adi: { ...F, fare: 5, plus: 2, note: ['add_circle', 'Adicional de la zona: + Bs 2 a tu billetera. Ganas Bs 7 en total.', 1] },
      queued: { ...P, title: 'Viaje en espera', r: 'c', name: 'Rosa T.', ok: false, sub: 'Sin calificaciones aún', note: ['hourglass_top', 'Empieza cuando dejes a tu pasajero actual. Si rechazas, sigues con tu viaje.', 2] },
      parcel: { ...P, r: 'b', title: 'Solicitud de envío', name: 'Envíos', ok: false, sub: 'Llevar un paquete', kind: 'Envíos', drop: true, fare: 1200, priceL: 'Tarifa del envío' },
      market: { ...F, r: 'd', title: 'Solicitud de restaurante', name: 'La Caleta', ok: false, sub: 'Recoger pedido', kind: 'Restaurante', fare: 1800, priceL: 'Tarifa del pedido', shop: true, local: true } };
    J.super = { ...J.market, r: 'b', title: 'Solicitud de supermercado', name: 'Súper Norte', kind: 'Supermercado', fare: 1600 };
    J.parcelfix = { ...J.parcel, free: false, fixed: true };
    J.nologo = { ...J.market, name: 'Donde Marta' };
    J.parcelshop = { ...J.parcelfix, name: 'La Caleta', local: true, secs: 15, note: ['payments', 'Adelantas $ 9.500 al local al recoger. Al entregar cobras $ 10.700.', 1] };
    // formas de pedir nuevas: sin precio (cada conductor dice el suyo), por debajo de lo sugerido y sin destino
    J.quote = { ...P, free: false, quote: true, fare: 0, priceL: '' };
    J.low = { ...P, fare: 1000 };
    J.nodest = { ...P, free: false, nodest: true, fare: 0, priceL: 'Precio:' };
    J.offer2 = { ...P, r: 'c', name: 'Rosa T.', ok: false, sub: 'Sin calificaciones aún', kind: 'Mototaxi', fare: 3200 };
    J.sched.r = 'd';
    J.mdfix = { ...F, fare: 7, priceL: 'Viaje', under: 'El pasajero te paga Bs\u00a05\u00a0· Express te pone Bs\u00a02', pill: '+ Bs 1 adicional Centro', note: ['percent', 'Comisión Bs 0,70 · Te quedan Bs 7,30', 0] };
    // con plan no hay comisión: con cupón o adicional solo se dice cuánto queda
    J.mdfixp = { ...J.mdfix, note: ['account_balance_wallet', 'Te quedan Bs 8', 0] };
    // ofertado sin plan: la comisión sigue al monto que se ofrece
    const mdAsk = 7 + (st.ask == null ? 0 : [1, 2, 3][st.ask]), mdBs = (n) => 'Bs ' + n.toFixed(2).replace('.', ',');
    J.mdof = { ...P, fare: 7, note: st.mp ? null : ['percent', 'Comisión ' + mdBs(mdAsk * .1) + ' · Te quedan ' + mdBs(mdAsk * .9), 0] };
    const job = J[st.job], r = job && R[job.r], tot = job ? job.fare + (job.extra || 0) : 0, up = st.bs || st.md ? [1, 2, 3] : [250, 500, 750], ask = st.ask == null ? tot : tot + up[st.ask];
    const mine = Number(st.qp) || 0, quote = !!job && !!job.quote;
    Object.assign(v, { isOffer: quote && !!st.od, qp: st.qp || '', qType: (e) => set({ qp: e.target.value.replace(/\D/g, '').replace(/^0+/, '').slice(0, 6) }), offerNo: () => set({ od: null, qp: '' }), offerSend: () => { if (mine) set({ od: null, wait: true, sec: 30, on: true }); } });
    const green = '#16A34A', full = st.wait ? 30 : job ? job.secs : 30, sec = st.sec == null ? full : st.sec, red = sec <= 5 || (job && job.fixed && !st.wait);
    // desde la lista no hay aviso de segundos: se ve lo que le queda a la solicitud. Un programado a más de una hora dice «Abierta»
    const open = job && job.at, slow = !st.wait && st.manual && !open, mm = 180 + sec;
    const f = st.big ? 1.45 : 1, px = (n) => (n * f).toFixed(1) + 'px';
    const tag = (t, hot) => ({ t, st: 'min-height:26px;padding:1px 11px;border-radius:14px;display:flex;align-items:center;font-size:' + px(12.5) + ';font-weight:800;' + (hot ? 'background:#0B3E91;color:#FFFFFF' : 'background:#E6EEFC;color:#0B3E91') });
    const D = (p) => 'M' + p.map(([x, y]) => (x * .36).toFixed(1) + ' ' + (y * .36).toFixed(1)).join('L'), at = ([x, y]) => 'position:absolute;width:0;height:0;left:' + x * .36 + 'px;top:' + y * .36 + 'px';
    // el servicio aceptado sigue en servicio.py con el mismo pasajero, ruta y precio
    const enter = (fare) => set({ ...base, sd: job.nodest ? true : null, bs: st.bs, adi: st.adi, on: true, tripStart: true, sv: job.shop ? (job.kind === 'Restaurante' ? 'food' : 'market') : job.drop ? 'parcel' : 'ride', n: 1, jb: st.job, fare, vr: { gratis: 'free', wallet: 'wallet', coupon: 'coupon', parcelshop: 'shop' }[st.job] || null, toast: job.shop ? null : ['¡Viaje confirmado!', ''] });
    // sin destino queda asignado al aceptar; destino y precio se acuerdan fuera de la app
    Object.assign(v, { letra: '--f:' + f, cardMax: '644px', nameW: st.big ? '120px' : '0', priceBox: st.big ? 'width:100%;display:flex;align-items:baseline;justify-content:space-between' : 'flex:none;display:flex;flex-direction:column;align-items:flex-end;gap:1px', fade: st.more ? '-webkit-mask-image:linear-gradient(#000 82%,transparent);mask-image:linear-gradient(#000 82%,transparent)' : '', w9: '9', w5: '5', w4: '4', wd: '1 8', isJob: !!job && !st.wait, isWait: !!job && st.wait, isList: st.list, onRoute: !!job, dGo: '', dTrip: '', rA: '', rB: '', tA: 'A', tB: 'B', unturn: 'transform:rotate(' + (st.north ? 0 : 8) + 'deg)',
      j: { tags: [], notes: [] }, steps: [], left: slow ? Math.floor(mm / 60) + ':' + String(mm % 60).padStart(2, '0') : open && !st.wait ? 'Abierta' : String(sec), ringTx: 'color:#111827;font-size:' + (st.wait ? 24 : slow ? 15 : open ? 12 : 20) + 'px',
      ring: 'flex:none;border-radius:50%;display:flex;align-items:center;justify-content:center;width:' + (st.wait ? 72 : 56) + 'px;height:' + (st.wait ? 72 : 56) + 'px;background:conic-gradient(' + (slow || (open && !st.wait) ? '#0B57D0 100%' : (red ? '#D92D20 ' : '#0B57D0 ') + (sec / full * 100).toFixed(1) + '%') + ',#E5E7EB 0)',
      sent: M(quote ? mine : ask), go: '', reject: () => set({ job: null, ask: null, qp: '', od: null, wait: false, list: !!st.manual, manual: false, sec: null }),
      // ofertado: espera al pasajero. Precio fijo: queda asignado al aceptar
      // 13f a 13h: el fijo con comisión salta al viaje terminado; los demás vuelven al Inicio
      accept: () => st.md && job.fixed ? set(st.job === 'mdfixp' ? { job: null, sec: null, toast: ['¡Viaje confirmado!', ''] } : { job: null, pg: 'det', sec: null }) : job.nodest ? enter(null) : job.quote ? set({ od: true, qp: '' }) : job.fixed ? enter(tot) : set({ wait: true, sec: 30, out: null, dl: null, on: true }), simYes: () => st.md ? set({ job: null, wait: false, ask: null, sec: null, toast: ['¡Viaje confirmado!', ''] }) : enter(quote ? mine : ask),
      openList: () => set({ list: true }), closeList: () => set({ list: false }), cntBg: st.req ? '#0B57D0' : '#F1F3F6', cntFg: st.req ? '#FFFFFF' : '#4B5563' });
    if (job) {
      const shown = job.fare;
      Object.assign(v, { busy: false, quiet: false, dGo: D(r.go), dTrip: D(r.trip), rA: at(r.trip[0]), rB: at(r.trip[2]),
        j: { ...job, logoSt: logoSt(job.name), logoIni: logoIni(job.name), hasDest: !job.nodest, from: r.from, to: job.nodest ? 'Sin destino' : r.to, pick: r.pick, km: r.km, fromL: job.shop ? 'Recoger en el local' : 'Recogida', toL: job.shop || job.drop ? 'Entrega' : 'Destino', price: job.quote ? 'Pon tu precio' : job.nodest ? 'lo acuerdan ustedes' : M(shown), priceSt: 'font-size:' + px(job.quote ? 17 : job.nodest ? 12.5 : 26) + ';line-height:1.1;font-weight:900;white-space:nowrap;color:' + (job.fixed ? green : '#0B57D0').replace(green, '#0F7A37') + (job.quote || job.nodest ? ';white-space:normal;text-align:right;max-width:' + (job.quote ? 76 : 82) + 'px' : ''),
          hasTag: !job.shop && !job.drop, tags: [tag(job.kind), ...(job.pill ? [tag('Precio fijo'), tag(job.pill, 1)] : [])], noTx: job.fixed || job.nodest ? 'Rechazar' : 'Ignorar oferta',
          notes: job.note ? [{ ic: job.note[0], t: job.note[1], st: 'padding:9px 12px;border-radius:14px;display:flex;align-items:center;gap:9px;flex:none;font-size:' + px(13) + ';line-height:1.35;font-weight:700;' + ['background:#E6EEFC;color:#0B3E91', 'background:#ECFDF3;color:#14522C', 'background:#FEF3C7;color:#92400E'][job.note[2]] }] : [] },
        steps: up.map((n, i) => ({ t: '+ ' + M(n), on: st.ask === i, pick: () => set({ ask: st.ask === i ? null : i }), st: 'flex:1;min-width:0;min-height:44px;border-radius:22px;padding:0;white-space:nowrap;font-size:' + px(14.5) + ';font-weight:800;color:' + (st.ask === i ? '#0B57D0' : '#111827') + ';background:' + (st.ask === i ? '#E6EEFC' : '#FFFFFF') + ';border:' + (st.ask === i ? '2px solid #0B57D0' : '1px solid #D1D5DB') })),
        go: job.quote ? 'Ofrecer mi precio' : job.nodest ? 'Aceptar' : (st.ask == null ? 'Aceptar · ' : 'Contraofertar · ') + M(ask) + (job.at && st.ask == null ? ' · ' + job.at : '') });
      // sin destino solo se ve el camino a la recogida
      if (job.nodest) Object.assign(v, { dTrip: '', rB: 'display:none' });
      // Encuadre: el conductor, A, B y toda la ruta entran en lo que deja libre la tarjeta, medida de verdad (fitCard en proto.py).
      const a = (st.north ? 0 : -8) * Math.PI / 180, pts = r.go.concat(job.nodest ? [] : r.trip).map(([x, y]) => [(x * Math.cos(a) - y * Math.sin(a)) * .36, (x * Math.sin(a) + y * Math.cos(a)) * .36]);
      const lo = (k) => Math.min(...pts.map((p) => p[k])), hi = (k) => Math.max(...pts.map((p) => p[k])), cardTop = 844 - 16 - (st.cardH || 440), T = st.wait ? 60 : 104, Bo = cardTop - 32, L = 38, Rg = 352;
      const z = Math.max(.3, Math.min(1.25, (Rg - L) / (hi(0) - lo(0)), (Bo - T) / (hi(1) - lo(1)))), n1 = (n) => (n / z).toFixed(2);
      v.center = 'position:absolute;width:0;height:0;transition:left .35s ease,top .35s ease,transform .35s ease;left:' + ((L + Rg) / 2 - z * (lo(0) + hi(0)) / 2).toFixed(1) + 'px;top:' + ((T + Bo) / 2 - z * (lo(1) + hi(1)) / 2).toFixed(1) + 'px;transform:scale(' + z.toFixed(4) + ')';
      Object.assign(v, { w9: n1(9), w5: n1(5), w4: n1(4), wd: n1(1) + ' ' + n1(8), unturn: v.unturn + ' scale(' + n1(1) + ')', meTurn: v.meTurn + ' scale(' + n1(1) + ')', fit: { z, top: T, bottom: Bo, cardTop, ys: pts.map((p) => (T + Bo) / 2 + z * (p[1] - (lo(1) + hi(1)) / 2)) } });
    }
    // todo lo ofertado (viajes y envíos): se puede volver a ver y volver a ofertar. Lo de precio fijo llega solo como aviso
    v.reqs = !st.req ? [] : ['offer', 'parcel', 'offer2', 'sched'].map((k) => { const q = J[k], w = R[q.r]; return { icon: k === 'parcel' ? 'local_shipping' : 'two_wheeler', kind: q.kind + (q.at ? ' · ' + q.at : ''), near: 'A ' + w.pick + ' de ti', price: M(q.fare), from: w.from, to: w.to, chips: [{ i: 'route', t: w.km }, { i: 'schedule', t: w.min }, { i: 'payments', t: q.pay }], open: () => set({ job: k, list: false, manual: true, ask: null, sec: null, wait: false }) }; });
    for (const [k, b] of [['n', false], ['g', true]]) { v['big_' + k] = () => set({ big: b }); v['bigSt_' + k] = 'min-height:36px;border:none;border-radius:10px;padding:0 12px;font-size:13px;font-weight:700;cursor:pointer;background:' + (!!st.big === b ? '#0B57D0' : 'transparent') + ';color:' + (!!st.big === b ? '#FFFFFF' : '#111827'); }
    v.count = String(v.reqs.length); v.isHome = !job;
    Object.assign(jumps, { list: { on: true, req: 4, list: true }, empty: { on: true, list: true }, counter: { on: true, req: 4, job: 'counter', ask: 1 }, wait: { on: true, req: 4, job: 'offer', wait: true, ask: 1 }, qtype: { on: true, req: 4, job: 'quote', od: true }, qwait: { on: true, req: 4, job: 'quote', wait: true, qp: '2800' } });
    for (const k of Object.keys(J)) if (k !== 'offer2' && k !== 'adi' && !k.startsWith('md') && !jumps[k]) jumps[k] = { on: true, req: 4, job: k };
"""
