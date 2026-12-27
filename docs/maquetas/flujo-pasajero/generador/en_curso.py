"""Inicio: «En curso». Viajes, envíos y pedidos que siguen activos, en un carrusel, y la hoja con todos.

proto.py inserta home(), SHEET, BACK y JS. Aquí las llaves van normales, sin doblar.
"""
from pedidos import B, I, IF, FOR, BT, ELL

def ico(VEH, TILE_D, a):
    svg = lambda k: f'<svg aria-hidden="true" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="{B}" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="{TILE_D[k]}"></path></svg>'
    return ('<span style="width:48px;height:44px;border-radius:12px;background:#F1F3F6;display:flex;align-items:center;justify-content:center;flex:none">'
      + IF(a + '.i_moto', f'<span style="display:block;width:40px;line-height:0">{VEH[0]}</span>', 'true')
      + ''.join(IF(f'{a}.i_{k}', svg(k)) for k in ('delivery', 'restaurants', 'markets')) + '</span>')

TXT = lambda a: f'<span style="flex:1;min-width:0;display:flex;flex-direction:column;gap:2px"><span style="{{{{{a}.tSt}}}}">{{{{{a}.title}}}}</span><span style="font-size:12.5px;color:#4B5563;{ELL}">{{{{{a}.sub}}}}</span></span>'
END = lambda a: IF(a + '.end', f'<span style="{{{{{a}.endSt}}}}">{{{{{a}.end}}}}</span>', 'true')

def home(VEH, TILE_D):
    return IF('ecHas', f'<section aria-label="En curso" style="flex:none;padding:12px 0 0;display:flex;flex-direction:column;gap:8px"><div style="display:flex;align-items:center;gap:8px;padding:0 18px;min-height:32px"><span class="nbl" style="flex:none"></span><p style="margin:0;flex:1;font-size:15px;font-weight:800;line-height:1.25">{{{{ecTitle}}}}</p>'
      + IF('ecMany', BT('ecOpen', f'min-height:44px;margin:-6px -6px -6px 0;padding:0 6px;border:none;background:transparent;color:{B};font-size:14px;font-weight:700;white-space:nowrap', 'Ver todos')) + '</div>'
      + '<div class="nosb" style="display:flex;gap:10px;overflow-x:auto;scroll-snap-type:x mandatory;scroll-padding-left:18px;padding:0 18px 4px">'
      + FOR('ecCards', 'c', BT('c.go', '{{c.box}}', '<span style="display:flex;align-items:center;gap:11px;width:100%">' + ico(VEH, TILE_D, 'c') + TXT('c') + END('c') + '</span><span aria-hidden="true" style="display:flex;gap:4px;width:100%">' + FOR('c.steps', 's', '<span style="{{s.st}}"></span>', 4) + '</span>', 'aria-label="{{c.aria}}"'), 2)
      + '</div></section>')

def sheet(VEH, TILE_D):
    return IF('ecAll', BT('ecClose', 'position:absolute;inset:0;z-index:8;width:100%;border:none;padding:0;background:rgba(17,24,39,0.45)', '', 'aria-label="Cerrar"')
      + '<div role="dialog" aria-label="En curso" style="position:absolute;left:0;right:0;bottom:0;z-index:9;max-height:82%;background:#FFFFFF;border-radius:28px 28px 0 0;display:flex;flex-direction:column;font-family:Roboto,sans-serif;color:#111827">'
      + BT('ecClose', 'flex:none;height:26px;border:none;background:transparent;padding:0;display:flex;align-items:center;justify-content:center', '<span style="width:40px;height:4px;border-radius:2px;background:#D1D5DB"></span>', 'aria-label="Cerrar"')
      + '<span style="flex:none;padding:2px 18px 10px;font-size:20px;font-weight:800">{{ecTitle}}</span><div class="nosb" style="flex:1;min-height:0;overflow-y:auto;padding:0 18px 22px;display:flex;flex-direction:column">'
      + FOR('ecGroups', 'g', '<span style="font-size:15px;font-weight:900;margin:8px 0 2px">{{g.name}}</span>' + FOR('g.rows', 'c', BT('c.go', '{{c.row}}', ico(VEH, TILE_D, 'c') + TXT('c') + END('c') + I('chevron_right', 22, '#4B5563')), 3), 2)
      + '</div></div>')

BACK = lambda backbtn: IF('ecCanOut', backbtn('ecOut', 'Ir al inicio; tu servicio sigue'))

STEPS = [('ec_uno', '1c. Inicio con un viaje en curso'), ('ec_mix', '1d. Inicio con viaje, envío y pedido en curso'), ('ec_varios', '1e. Inicio con 5 viajes y 2 pedidos en curso'), ('ec_todos', '1f. Todo lo que está en curso'), ('ec_mk', '1n. Solo Restaurante y Súper, con un pedido en curso')]

JS = r"""
    // ---- Inicio: «En curso» ----
    // estado: [título, fin de la fila, avance de 4, prioridad (menos = primero), color del aviso]
    const EC = {
      arrived: ['Tu conductor llegó', 'Te espera', 3, 0, 'ok'], offers: ['Tienes 2 ofertas', 'Elige', 1, 1, 'hi'], ontrip: ['Viaje en curso', '8 min', 4, 2], assigned: ['Conductor en camino', '4 min', 2, 2], searching: ['Buscando conductor', '', 1, 4], scheduled: ['Viaje programado', '', 1, 5],
      e_arrived: ['Repartidor en la recogida', 'Te espera', 3, 0, 'ok'], e_offers: ['Tienes 2 ofertas', 'Elige', 1, 1, 'hi'], e_ontrip: ['Paquete en camino', '9 min', 4, 2], e_assigned: ['Repartidor camino a recoger', '5 min', 2, 2], e_searching: ['Buscando repartidor', '', 1, 4],
      o_way: ['Pedido en camino', '12 min', 4, 2], o_drv: ['Repartidor camino al local', '', 3, 3], o_find: ['Buscando repartidor', '', 3, 4], o_prep: ['Preparando tu pedido', '', 2, 3], o_wait: ['Esperando al local', '', 1, 4], o_trans: ['Falta pagar tu pedido', 'Pagar', 1, 1, 'hi'] };
    // x: lo propio de un viaje «sin destino» (sd), que sigue igual al volver a entrar
    const ecT = (k, to, x = {}) => ({ k, ty: 'moto', g: 0, sub: 'Mototaxi' + (to ? ' · A ' + to : ''), open: () => ({ ...jumps[k], dest: to, ...x }) });
    const ecE = (k, to) => ({ k: 'e_' + k, ty: 'delivery', g: 1, sub: 'Envío · A ' + to, open: () => ({ ...jumps['e_' + k], dest: to }) });
    const ecP = (k, shop, ord) => { const sup = OSH[shop][0] === 'markets' || shop.startsWith('Súper'); return { k, ty: sup ? 'markets' : 'restaurants', g: 2, sub: shop, open: () => ({ ...jumps[k], ord: ord || { ...jumps[k].ord, shop, ...(sup ? { lines: [{ q: 2, name: 'Yogur natural', total: money(3200) }, { q: 1, name: 'Queso laminado', total: money(3900) }], total: money(9100) } : {}) } }) }; };
    const ecSet = { mk: [ecP('o_wait', 'Sabores del Puerto')], uno: [ecT('assigned', 'Mall Zofri')], mix: [ecT('assigned', 'Mall Zofri'), ecE('ontrip', 'Tarapacá 1320'), ecP('o_prep', 'Sabores del Puerto')],
      varios: [ecT('arrived', 'Mall Zofri'), ecT('ontrip', 'Playa Cavancha'), ecT('assigned', 'Hospital Regional'), ecT('offers', 'Plaza Prat'), ecT('searching', 'Terminal Agropecuario'), ecP('o_way', 'Sabores del Puerto'), ecP('o_prep', 'Súper Central')] };
    // sin ejemplo elegido: lo que la persona dejó en marcha en esta misma maqueta
    const ecOrd = st.ord && !['delivered', 'cancelled'].includes(st.ord.s) && st.ord.shop ? [ecP({ pending: st.ord.pay === 'Mercado Pago' && st.ord.ps !== 'Pagado' ? 'o_trans' : 'o_wait', preparing: 'o_prep', searching_driver: 'o_find', driver_assigned: 'o_drv', delivering: 'o_way' }[st.ord.s] || 'o_trans', st.ord.shop, st.ord)] : [];
    const ecLive = st.ecLive ? [(st.ecLive.e ? ecE : ecT)(st.ecLive.k, st.ecLive.to, st.ecLive.x)] : [];
    // ciudad sin Viajes ni Envíos: la portada hace de inicio y muestra solo los pedidos
    const ecOn = st.screen === 'home' || (st.screen === 'market' && duo);
    const ecL = (st.ecN ? ecSet[st.ecN] : [...ecLive, ...ecOrd]).filter((c) => !duo || c.g === 2).sort((a, b) => EC[a.k][3] - EC[b.k][3] || (parseInt(EC[a.k][1]) || 99) - (parseInt(EC[b.k][1]) || 99));
    const ecW = [['viaje', 'viajes'], ['envío', 'envíos'], ['pedido', 'pedidos']], ecC = [0, 1, 2].map((g) => ecL.filter((c) => c.g === g).length);
    const ecTx = ecC.map((n, g) => n ? n + ' ' + ecW[g][n > 1 ? 1 : 0] : '').filter(Boolean);
    const ecV = ecL.map((c) => { const e = EC[c.k], tone = e[4], col = tone === 'ok' ? '#15803D' : '#0B57D0';
      return { ...hIco(c.ty), g: c.g, title: e[0], sub: c.sub, end: e[1], aria: e[0] + '. ' + c.sub + (e[1] ? '. ' + e[1] : ''), go: () => set({ ...c.open(), ecAll: false, ecLive: null, ...(duo ? { homeSet: 5 } : {}) }),
        tSt: 'font-size: 15px; font-weight: 900; color: #111827; line-height: 1.2; ' + (ecL.length === 1 ? '' : 'white-space: nowrap; overflow: hidden; text-overflow: ellipsis;'),
        endSt: 'flex: none; white-space: nowrap; font-size: 13px; font-weight: 900; ' + (tone ? 'padding: 5px 7px; font-size: 12px; border-radius: 9px; color: #FFFFFF; background: ' + col : 'color: ' + col),
        box: 'scroll-snap-align: start; flex: none; box-sizing: border-box; width: ' + (ecL.length === 1 ? '100%' : '302px') + '; padding: 12px; border-radius: 18px; background: #FFFFFF; border: 1.5px solid ' + (tone ? col : '#E5E7EB') + '; color: #111827; text-align: left; display: flex; flex-direction: column; gap: 11px',
        row: 'display: flex; align-items: center; gap: 11px; width: 100%; min-height: 66px; padding: 8px 0; border: none; border-bottom: 1px solid #F0F1F3; background: transparent; color: #111827; text-align: left',
        steps: [1, 2, 3, 4].map((n) => ({ st: 'flex: 1; height: 4px; border-radius: 2px; background: ' + (n <= e[2] ? col : '#E5E7EB') })) }; });
    const ecTrip = ['searching', 'offers', 'assigned', 'arrived', 'ontrip'].includes(st.screen);
    Object.assign(v, { ecHas: ecOn && ecL.length > 0, ecMany: ecL.length > 1, ecCards: ecV, ecTitle: (ecTx.length > 1 ? ecTx.slice(0, -1).join(', ') + ' y ' : '') + (ecTx[ecTx.length - 1] || '') + ' en curso',
      ecGroups: [0, 1, 2].filter((g) => ecC[g]).map((g) => ({ name: ['Viajes', 'Envíos', 'Pedidos'][g] + ' · ' + ecC[g], rows: ecV.filter((c) => c.g === g) })),
      ecAll: ecOn && !!st.ecAll && ecL.length > 0, ecOpen: () => set({ ecAll: true }), ecClose: () => set({ ecAll: false }),
      ecCanOut: ecTrip && st.screen !== 'offers' && !st.qrOpen && !st.plan && !st.sched, ecOut: () => set({ screen: 'home', plan: false, sched: false, tripOpen: false, ...(st.ecN ? {} : { ecLive: { k: st.screen, e: delivery, to: st.sd ? '' : st.dest || 'Mall Zofri', x: st.sd ? { sd: true, drv: st.drv, plus: st.plus } : {} } }) }) });
    const ecZ = { ecN: '', ecAll: false, ecLive: null, ord: null };
    for (const k of ['home', 'homeone', 'open', 'schedule']) if (jumps[k]) jumps[k] = { ...jumps[k], ...ecZ };
    for (const [k, n] of [['ec_uno', 'uno'], ['ec_mix', 'mix'], ['ec_varios', 'varios'], ['ec_todos', 'varios']]) jumps[k] = { ...jumps.home, ecN: n, ecAll: k === 'ec_todos' };
    jumps.marketduo = { ...jumps.marketduo, ...ecZ };
    jumps.ec_mk = { ...jumps.marketduo, ecN: 'mk' };
    if (current === 'marketduo' && st.ecN === 'mk') current = 'ec_mk';
    if (current === 'home' && st.ecN) current = st.ecAll ? 'ec_todos' : 'ec_' + st.ecN;
"""
