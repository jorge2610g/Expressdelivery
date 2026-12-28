"""Formas de pedir (propuesta): «Tarifa propuesta por el conductor» y aviso bajo lo sugerido.

proto.py inserta stepper(), WARN, fila_conductor(), STEPS_* y JS. Aquí las llaves van normales, sin doblar.
"""
from pedidos import B, IF, BT

def stepper():
    """− monto +. Tocar el monto deja escribirlo. El círculo se ve chico, pero se toca en 44 px."""
    def boton(h, label, icon, estilo):
        return BT(h, 'width:44px;height:44px;margin:0 -8px;flex:none;border:none;background:transparent;padding:0;display:flex;align-items:center;justify-content:center',
                  f'<span style="{estilo}"><span class="mi" style="font-size:18px">{icon}</span></span>', f'aria-label="{label}"')
    redondo = 'width:28px;height:28px;border-radius:14px;display:flex;align-items:center;justify-content:center;'
    return (boton('fareDown', 'Bajar 100', 'remove', redondo + '{{minusColor}}')
        + IF('fareShown', BT('fareEdit', f'min-height:44px;border:none;background:transparent;padding:0 2px;font-size:18px;font-weight:900;color:{B};white-space:nowrap', '{{fareText}}', 'aria-label="Escribir el monto"'), 'true')
        + IF('fareTyping', f'<input data-fare="1" aria-label="Monto que ofreces" inputmode="numeric" value="{{{{fareTyped}}}}" onChange="{{{{fareType}}}}" onBlur="{{{{fareDone}}}}" style="width:74px;height:44px;box-sizing:border-box;border:1.5px solid #A9C2F0;border-radius:12px;background:#FFFFFF;text-align:center;font-family:inherit;font-size:18px;font-weight:900;color:{B};padding:0">')
        + boton('fareUp', 'Subir 100', 'add', redondo + f'background:#E6EEFC;color:{B};'))

# aviso ámbar: avisa, no bloquea
AVISO = ('<div role="status" style="display:flex;align-items:center;gap:10px;box-sizing:border-box;width:100%;padding:8px 10px 8px 12px;border-radius:14px;background:rgba(247,144,9,0.10);border:1px solid rgba(247,144,9,0.45);text-align:left">'
    '<span style="flex:1;font-size:12px;line-height:1.35;font-weight:600;color:#B54708">Está por debajo de lo sugerido. Súbelo si quieres que más conductores se animen.</span>'
    + BT('useSuggested', 'flex:none;min-height:44px;padding:0 12px;border-radius:12px;border:1px solid rgba(247,144,9,0.45);background:#FFFFFF;color:#B54708;font-size:12.5px;font-weight:800;white-space:nowrap', 'Usar {{offerText}}')
    + '</div>')
WARN = IF('lowRow', '<div style="margin:0 0 6px;flex:none">' + AVISO + '</div>')

def fila_conductor(veh):
    tile = IF('svcIs_0', f'<span style="display:block;width:44px;line-height:0">{veh[0]}</span>', 'true') + ''.join(IF(f'svcIs_{n}', f'<span style="display:block;width:44px;line-height:0">{veh[n]}</span>') for n in (1, 2))
    return IF('showDriverRow', '<div role="button" tabindex="0" aria-label="Tarifa propuesta por el conductor" onClick="{{pickDriver}}" style="{{rowDriver}};cursor:pointer"><span style="{{tileDriver}}">' + tile + '</span>'
        + '<span style="flex:1;min-width:0;display:flex;flex-direction:column;gap:1px"><span style="display:flex;align-items:center;gap:6px;font-size:15.5px;font-weight:800;white-space:nowrap;overflow:hidden;text-overflow:ellipsis">{{svcName}}<span style="display:flex;align-items:center;font-size:11px;font-weight:700;color:#4B5563"><span class="mi" style="font-size:12px">person</span>1</span></span><span style="font-size:12.5px;font-weight:500;color:#4B5563;line-height:1.4">Tarifa propuesta por el conductor</span></span></div>', 'true')

STEPS_PRECIO = [('routebelow', '4f. Tu precio por debajo de lo sugerido'), ('routedrv', '4g. Tarifa propuesta por el conductor')]
STEPS_OFERTAS = [('offersdrv', '7b. Ofertas: tarifa propuesta por el conductor')]

JS = r"""
    // ---- Formas de pedir (propuesta): quién pone el precio ----
    const open = st.routeOpen !== false;
    const lowPrice = !delivery && !fixedMode && !driverMode && fare < SV.base;
    const toOffer = () => set({ pm: 'offer', coupon: false, mixW: false, pay: pay === 'wallet' ? 'cash' : pay, fare: null, fareTyping: false });
    const toDriver = () => set({ pm: 'driver', coupon: false, mixW: false, pay: pay === 'wallet' ? 'cash' : pay, fare: null, fareTyping: false });
    Object.assign(v, {
      // el precio fijo no sale solo: aparece, y sin las otras filas, con cupón, billetera o viaje gratis
      showOfferRow: !fixedMode && (!driverMode || open),
      showDriverRow: !delivery && !fixedMode && (driverMode || open),
      showFixedRow: fixedMode,
      offerOn: !fixedMode && !driverMode, offerOff: fixedMode || driverMode,
      pickOffer: () => { if ((both && fixedMode) || driverMode) toOffer(); },
      pickDriver: () => { if (!driverMode) toDriver(); },
      pickFixed: () => {},
      rowOffer: rowSt(!fixedMode && !driverMode), tileOffer: tileSt(!fixedMode && !driverMode), rowDriver: rowSt(driverMode), tileDriver: tileSt(driverMode),
      // el «−» ya no para en el mínimo: solo en un paso ($ 100)
      fareDown: () => set({ fare: Math.max(100, fare - 100), fareTyping: false }), fareUp: () => set({ fare: fare + 100, fareTyping: false }),
      minusColor: fare <= 100 ? 'background:#F1F3F6;color:#D1D5DB;' : 'background:#E6EEFC;color:#0B57D0;',
      fareShown: !st.fareTyping, fareTyping: !!st.fareTyping, fareTyped: st.fareTxt || '',
      fareEdit: () => { set({ fareTyping: true, fareTxt: String(fare) }); setTimeout(() => { const el = document.querySelector('input[data-fare]'); if (el) { el.focus(); el.select(); } }, 60); },
      fareType: (e) => { const d = e.target.value.replace(/\D/g, '').slice(0, 6); set({ fareTxt: d, fare: +d ? Math.max(100, +d) : null }); },
      fareDone: () => set({ fareTyping: false }),
      lowPrice, lowRow: lowPrice, suggestText: SV.name + ' · sugerido ' + money(SV.base), useSuggested: () => set({ fare: null, fareTyping: false }),
      showCouponBar: !delivery && !offerOnly && !driverMode, mixShow: v.mixShow && !driverMode,
      requestLabel: driverMode ? 'Pedir viaje' : v.requestLabel,
      // sin tarifa propia no hay «Ofreciendo tu tarifa» ni aceptar solo al más cercano
      showDemand: !driverMode, showAuto: !driverMode && !fixedMode && !delivery,
      // a precio fijo no se ofrece nada: se dice el monto y a quién se busca
      srchTitle: delivery ? 'Buscando repartidor cerca de ti' : fixedMode ? 'Buscando conductor cerca de ti' : driverMode ? 'Buscando conductor' : 'Ofreciendo tu tarifa',
      srchFixed: fixedMode || delivery, srchFixedText: 'Precio fijo · ' + money(delivery ? FIXED : Math.max(0, FIXED - DISC)), srchCancel: delivery ? 'Cancelar envío' : 'Cancelar búsqueda',
      doneFree: fixedMode && DISC > 0 && !delivery, doneCutName: FIXED - DISC <= 0 ? 'Viaje gratis' : 'Cupón', doneCut: '− ' + money(DISC),
    });
    for (const k of ['searching', 'offers']) jumps[k] = { ...jumps[k], pm: null, fare: null };
    const rutaPrecio = { ...jumps.route, coupon: false, routeOpen: true, fareTyping: false, pay: 'cash' };
    jumps.routebelow = { ...rutaPrecio, pm: 'offer', fare: 2100 };
    jumps.routedrv = { ...rutaPrecio, pm: 'driver' };
    jumps.offersdrv = { ...jumps.offers, pm: 'driver', coupon: false, mixW: false, pay: 'cash', service: 'ride' };
    if (current === 'route' && driverMode) current = 'routedrv';
    else if (current === 'route' && lowPrice) current = 'routebelow';
    else if (current === 'offers' && driverMode) current = 'offersdrv';
"""
