"""«Pedir sin destino» (propuesta): Express solo conecta; el destino y el precio los acuerdan ellos, sin escribirlos en la app.

Usa las pantallas de hoy (punto de encuentro, buscando, tarjeta del viaje y fin) con st.sd puesto.
proto.py inserta BOTON, hoja_recogida(), AVISO, STEPS y JS. Aquí las llaves van normales, sin doblar.
"""
from pedidos import B, I, IF, BT

BOTON = IF('sdHome', '<div style="padding:2px 18px 8px;flex:none">' + BT('sdStart', 'width:100%;min-height:60px;box-sizing:border-box;display:flex;align-items:center;gap:14px;padding:8px 14px;border:1px solid #E5E7EB;border-radius:16px;background:#FFFFFF;color:#111827;text-align:left',
    f'<span style="width:38px;height:38px;flex:none;border-radius:19px;background:#E6EEFC;display:flex;align-items:center;justify-content:center">{I("two_wheeler", 20, B)}</span>'
    '<span style="flex:1;min-width:0;display:flex;flex-direction:column;gap:2px"><span style="font-size:15px;font-weight:800">Pedir sin destino</span><span style="font-size:12.5px;color:#4B5563;line-height:1.35">Un conductor cercano te recoge y acuerdan el viaje</span></span>'
    + I('chevron_right', 20, '#4B5563')) + '</div>', 'true')

def hoja_recogida(veh):
    """La hoja de «Fija el punto de encuentro» de la app, más el carrusel de servicios de la tarjeta de ruta."""
    tab = lambda n: BT(f'svcPick_{n}', '{{svcTabStyle_%d}}' % n, f'<span style="{{{{svcImgStyle_{n}}}}}">{veh[n]}</span><span style="line-height:1.15">{{{{svcLab_{n}}}}}</span>', 'role="tab" aria-selected="{{svcSel_%d}}"' % n)
    return ('<div style="position:absolute;left:0;right:0;bottom:0;background:#FFFFFF;border-radius:28px 28px 0 0;box-shadow:0 -6px 24px rgba(17,24,39,0.14);padding:10px 22px 18px;display:flex;flex-direction:column;z-index:3;color:#111827">'
        + '<span aria-hidden="true" style="width:44px;height:5px;border-radius:3px;background:#D1D5DB;align-self:center"></span>'
        + '<p style="margin:18px 0 0;font-size:20px;font-weight:700">Fija el punto de encuentro</p>'
        + '<p style="margin:4px 0 16px;font-size:14px;color:#4B5563">Arrastra el mapa para mover el marcador</p>'
        + BT('typePickup', 'min-height:52px;border:1px solid #D1D5DB;border-radius:8px;background:#FFFFFF;display:flex;align-items:center;gap:14px;padding:0 14px;font-size:16px;font-weight:600;color:#111827;text-align:left',
             f'<span style="width:14px;height:14px;flex:none;border-radius:2px;background:{B}"></span><span style="flex:1;min-width:0;white-space:nowrap;overflow:hidden;text-overflow:ellipsis">{{{{pickupStreet}}}}</span>' + I('search', 24), 'aria-label="Buscar dirección"')
        + '<div role="tablist" aria-label="Servicios" style="display:flex;gap:8px;overflow-x:auto;padding:12px 2px 0;scrollbar-width:none">' + tab(0) + tab(1) + tab(2) + '</div>'
        + '<p style="margin:12px 0 0;text-align:center;font-size:13px;color:#4B5563;line-height:1.4">Destino y precio: los acuerdas con el conductor. Le pagas directo.</p>'
        + BT('confirmPickup', f'margin-top:12px;min-height:56px;flex:none;border:none;border-radius:28px;background:{B};color:#FFFFFF;font-size:18px;font-weight:600;width:100%', 'Pedir ahora')
        + '</div>')

# una línea dentro de la tarjeta del viaje de hoy
AVISO = IF('sdTalk', '<p style="margin:10px 0 0;text-align:center;font-size:11.5px;font-weight:700;color:#4B5563;white-space:nowrap">Ya están conectados. Acuerden el destino y el precio.</p>')

STEPS = [('sd1', 'Sin destino 1. Fija el punto de encuentro'), ('sd2', 'Sin destino 2. Buscando'), ('sd3', 'Sin destino 3. Conductor en camino'), ('sd4', 'Sin destino 4. Llegó'),
         ('sd5', 'Sin destino 5. En viaje'), ('sd6', 'Sin destino 6. Terminado')]

JS = r"""
    // ---- Pedir sin destino (propuesta) ----
    const sd = !!st.sd && !delivery && ['pickup', 'searching', 'assigned', 'arrived', 'ontrip', 'done'].includes(st.screen);
    const sdZ = { sd: false };
    const sdBase = { ...sdZ, sd: true, service: 'ride', plan: false, sched: false, coupon: false, mixW: false, pm: null, fare: null, svc: 0, when: 'Ahora', back: null, drv: 1, dest: '', plus: !st.night, umb: null, tripOpen: false, ack: false, qrOpen: false };
    for (const k of Object.keys(jumps)) jumps[k] = { ...sdZ, ...jumps[k] };
    jumps.sd1 = { ...sdBase, screen: 'pickup', pk: null, pcam: null, pLimit: false };
    jumps.sd2 = { ...sdBase, screen: 'searching' };
    jumps.sd3 = { ...sdBase, screen: 'assigned' };
    jumps.sd4 = { ...sdBase, screen: 'arrived' };
    jumps.sd5 = { ...sdBase, screen: 'ontrip' };
    jumps.sd6 = { ...sdBase, screen: 'done', rating: 0 };
    const request = v.request, pkgNext = v.pkgNext;
    Object.assign(v, {
      sdHome: v.ncHay && v.svcOn_ride,
      sdStart: () => set({ ...sdBase, screen: 'pickup', pk: null, pcam: null, pLimit: false }),
      request: () => { set({ sd: false }); request(); }, pkgNext: () => { set({ sd: false }); pkgNext(); },
      pickupPlain: !sd, pickupSd: sd && st.screen === 'pickup', pkLocBottom: sd ? '410px' : '262px',
      routeKnown: !sd, sdTalk: sd && ['assigned', 'arrived', 'ontrip'].includes(st.screen),
      showQr: !sd, donePay: !sd,
    });
    if (sd) {
      const finish = v.finish;
      Object.assign(v, {
        pickupBack: () => set({ ...sdZ, screen: 'home' }),
        confirmPickup: () => { set({ screen: 'searching', origin: pkSel.name }); clearTimeout(this.t); this.t = setTimeout(() => { if (this.state.screen === 'searching' && this.state.sd) this.setState({ screen: 'assigned', drv: 1, plus: (st.svc || 0) === 0 && !st.night, umb: null, tripStart: true, tripOpen: false, ack: false }); }, 3000); },
        cancelSearch: () => set({ screen: 'pickup' }), cxYes: () => set({ ...sdZ, cxO: false, screen: 'home' }),
        srchTitle: 'Buscando conductor', showAuto: false, srchFixed: false,
        showPin: false, showFarePill: false, showTripFare: false,
        doneTitle: 'Viaje finalizado', finish: () => { finish(); if (st.rating > 0 && (st.plus === false || st.umb)) set(sdZ); },
      });
      current = { pickup: 'sd1', searching: 'sd2', assigned: 'sd3', arrived: 'sd4', ontrip: 'sd5', done: 'sd6' }[st.screen];
    }
"""
