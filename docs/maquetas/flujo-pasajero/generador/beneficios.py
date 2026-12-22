"""Cupones y beneficios: una sola pantalla, sin pestañas.

Reemplaza la pantalla de hoy («Beneficios Express», lib/benefits_page.dart) solo para el pasajero.
proto.py inserta HTML y JS en la maqueta. Aquí las llaves van normales, sin doblar.
"""
from pedidos import B, I, IF, FOR, BT, MAIN, FIELD, PAGE, SCRIM, ELL, bar
from soporte import BODY, LIST, H2, sim, err

DARK = '#0B3E91'
# ---- Viaje gratis: una casilla por viaje y el regalo al final ----
STAMP = ('<span style="{{s.style}}">' + IF('s.on', f'<span class="mi" style="font-size:22px;color:{DARK}">check</span>') + IF('s.off', '<span style="font-size:15px;font-weight:800;color:#DCE6FA">{{s.n}}</span>')
  + IF('s.gift', '<span class="mi" style="font-size:22px;color:{{s.color}}">card_giftcard</span>') + '</span>')
FREE = (f'<section aria-label="Viaje gratis" style="flex:none;border-radius:20px;background:{DARK};color:#FFFFFF;padding:18px;display:flex;flex-direction:column;gap:14px"><div style="display:flex;flex-direction:column;gap:4px"><span style="font-size:20px;line-height:1.2;font-weight:900">{{{{bfFreeT}}}}</span><span style="font-size:14px;line-height:1.4;color:#DCE6FA">{{{{bfFreeS}}}}</span></div>'
  '<div role="img" aria-label="{{bfStampA}}" style="display:flex;justify-content:space-between;gap:6px">' + FOR('bfStamps','s',STAMP,6) + '</div>'
  + IF('bfReady', BT('bfUseFree', f'min-height:48px;border:none;border-radius:24px;background:#FFFFFF;color:{DARK};font-size:16px;font-weight:800', 'Usar mi viaje gratis'))
  + '<span style="font-size:12.5px;color:#DCE6FA">En mototaxi · hasta $ 2.000 · válido hasta el 31 dic</span></section>')
# ---- Cupón con forma de boleto ----
NOTCH = '<span aria-hidden="true" style="position:absolute;left:97px;{}:-8px;width:14px;height:14px;border-radius:8px;background:#F6F7F9;border:1px solid #E5E7EB"></span>'
TICKET = ('<div style="position:relative;overflow:hidden;flex:none;border:1px solid #E5E7EB;border-radius:18px;background:#FFFFFF;display:flex;min-height:112px">'
  + BT('c.open', 'flex:1;min-width:0;border:none;background:transparent;padding:0;display:flex;text-align:left;color:#111827',
    f'<span style="width:104px;flex:none;background:#E6EEFC;border-right:2px dashed #A9C2F0;box-sizing:border-box;display:flex;flex-direction:column;align-items:center;justify-content:center;gap:4px;padding:8px;text-align:center;color:{DARK}"><span style="{{{{c.bigSt}}}}">{{{{c.big}}}}</span><span style="font-size:12px;font-weight:700">{{{{c.small}}}}</span></span>'
    '<span style="flex:1;min-width:0;padding:14px 6px 14px 16px;display:flex;flex-direction:column;justify-content:center;gap:4px"><span style="font-size:16px;line-height:1.2;font-weight:800">{{c.name}}</span><span style="font-size:13px;line-height:1.35;color:#4B5563">{{c.where}}</span><span style="{{c.endSt}}">{{c.end}}</span></span>', 'aria-label="Ver {{c.name}}"')
  + '<span style="flex:none;display:flex;align-items:center;padding-right:12px">' + BT('c.use', f'min-height:44px;padding:0 18px;border:none;border-radius:22px;background:{B};color:#FFFFFF;font-size:14px;font-weight:800', 'Usar', 'aria-label="Usar {{c.name}}"') + '</span>'
  + NOTCH.format('top') + NOTCH.format('bottom') + '</div>')
CODE = (H2('¿Tienes un código?') + f'<div style="display:flex;gap:8px;flex:none"><input value="{{{{bfCode}}}}" onInput="{{{{bfType}}}}" onChange="{{{{bfType}}}}" placeholder="Escribe tu código" aria-label="Código del cupón" style="{FIELD}flex:1;min-width:0;height:50px;font-family:inherit;text-transform:uppercase">'
  + BT('bfAdd', '{{bfAddSt}}', 'Agregar') + '</div>' + IF('bfErr', '<span role="alert" style="font-size:14px;line-height:1.4;color:#D92D20;flex:none">{{bfErr}}</span>') + '<span style="display:flex;justify-content:flex-start;flex:none">' + sim('bfCodeSim','{{bfCodeSimL}}') + '</span>')
def how(icon, tx): return f'<span style="display:flex;align-items:center;gap:14px;padding:11px 14px;font-size:14px;line-height:1.4;color:#111827"><span class="mi" style="font-size:22px;color:{B}">{icon}</span>{tx}</span>'
HOW = H2('Cómo funcionan') + f'<div style="{LIST}">' + how('sell','Los cupones de viaje valen solo con precio fijo.') + how('confirmation_number','Se usa un cupón por viaje.') + how('payments','Paga lo que quede en efectivo o con QR.') + '</div>'
USED = (BT('bfTog', 'flex:none;min-height:48px;border:none;background:transparent;padding:0;display:flex;align-items:center;justify-content:space-between;font-size:16px;font-weight:800;color:#111827', 'Cupones usados<span class="mi" style="font-size:24px;color:#4B5563">{{bfArrow}}</span>', 'aria-expanded="{{bfOpenTx}}"')
  + IF('bfUsedO', f'<div style="{LIST}">' + FOR('bfUsed','u','<span style="{{u.style}}"><span style="flex:1;min-width:0;display:flex;flex-direction:column;gap:2px"><span style="font-size:14px;font-weight:700">{{u.name}}</span><span style="font-size:12.5px;color:#4B5563">{{u.date}}</span></span><span style="font-size:14px;font-weight:700;color:#16A34A">{{u.save}}</span></span>',2) + '</div>'))
NONE = f'<div style="flex:none;border:1px solid #E5E7EB;border-radius:18px;background:#FFFFFF;padding:22px 18px;display:flex;flex-direction:column;align-items:center;gap:6px;text-align:center"><span class="mi" style="font-size:36px;color:#A9C2F0">confirmation_number</span><span style="font-size:16px;font-weight:800">Ahora no tienes cupones</span><span style="font-size:13.5px;line-height:1.45;color:#4B5563">Cuando ganes uno o agregues un código, aparecerá aquí.</span></div>'
def drow(icon, k, val): return f'<span style="display:flex;gap:14px;padding:9px 0"><span class="mi" style="font-size:22px;color:{B}">{icon}</span><span style="display:flex;flex-direction:column;gap:1px"><span style="font-size:12.5px;color:#4B5563">{k}</span><span style="font-size:15px;line-height:1.35;font-weight:700">{val}</span></span></span>'
SHEET = IF('bfSheet', f'''<div onClick="{{{{bfClose}}}}" style="{SCRIM}align-items:flex-end;z-index:9"><div role="dialog" aria-label="Detalle del cupón" onClick="{{{{mkStop}}}}" style="width:100%;box-sizing:border-box;background:#FFFFFF;color:#111827;border-radius:26px 26px 0 0;padding:10px 20px 24px;display:flex;flex-direction:column"><span style="width:36px;height:4px;border-radius:2px;background:#D1D5DB;align-self:center;margin-bottom:14px"></span>
<span style="font-size:22px;line-height:1.2;font-weight:900">{{{{bfCur.name}}}}</span><span style="height:8px"></span>{drow('sell','Descuento','{{bfCur.what}}')}{drow('place','Dónde vale','{{bfCur.where}}')}{drow('event','Vence','{{bfCur.until}}')}
<div style="margin:8px 0 16px;padding:4px 4px 4px 16px;border:1px dashed #A9C2F0;border-radius:14px;background:#F1F5FE;display:flex;align-items:center"><span style="flex:1;font-size:15px;font-weight:800;letter-spacing:.5px">{{{{bfCur.code}}}}</span>{BT('bfCopy', f'min-height:44px;padding:0 14px;border:none;background:transparent;font-size:14px;font-weight:800;color:{B}', 'Copiar')}</div>
{BT('bfCur.use', MAIN, '{{bfCur.cta}}')}</div></div>''')
HTML = IF('bfIs', f'''<div style="{PAGE}">{bar('spBack','Cupones y beneficios', sim('bfSim','{{bfSimL}}'))}
{BODY}{err('bfFail','No se pudieron cargar tus beneficios.','bfRetry')}{IF('bfOk', IF('bfHasF', FREE) + H2('{{bfCount}}') + IF('bfHas', FOR('bfList','c',TICKET,3)) + IF('bfNone', NONE) + CODE + HOW + IF('bfHas', USED))}</div></div>''') + '\n' + SHEET
STEPS = [('benefits','Cupones y beneficios'),('benefitsfree','Cupones y beneficios: viaje gratis listo'),('benefitsnone','Cupones y beneficios: sin cupones')]
JS = r'''
    // ---- Cupones y beneficios (datos de ejemplo) ----
    const bfS = st.bfSim || 0, bfOn = st.screen === 'benefits', bfK = st.bfCS || 0, bfDone = bfS === 1 ? 5 : 3;
    const BF0 = [
      { id: 'nav', big: money(1000), small: 'de descuento', name: 'Regalo de Navidad', where: 'Viajes con precio fijo', what: money(1000) + ' en tu viaje', end: 'Vence en 9 días', until: '31 de diciembre de 2026', code: 'EXP-4H8T-2WPC', go: true },
      { id: 'food', big: money(2000), small: 'de descuento', name: 'Regalo para comer', where: 'Restaurantes', what: money(2000) + ' en tu pedido', end: 'Vence mañana', soon: true, until: '23 de diciembre de 2026', code: 'SABOR2000', food: true }];
    const BFG = { id: 'gift', big: 'GRATIS', small: 'hasta ' + money(3000), name: 'Viaje de regalo', where: 'Viajes con precio fijo', what: 'Viaje gratis, hasta ' + money(3000), end: 'Vence en 16 días', until: '7 de enero de 2027', code: 'EXP-7K2M-9QXA', go: 'free' };
    const bfGo = (c) => { if (c.food) { set({ bfId: '' }); return v.go_restaurants(); } set({ screen: 'map', bfId: '', plan: false, sched: false, service: 'ride', back: null, dest: '', query: '', pinMoved: false, mx: 0, my: 0, offerOnly: false, mode: 'fixed', coupon: c.go, ...oToast('Cupón listo. Elige tu destino.') }); };
    const bfL = (bfS === 2 ? [] : BF0.filter((c) => !c.food || mkR)).concat(st.bfNew ? [BFG] : []).map((c) => ({ ...c, open: () => set({ bfId: c.id }), use: () => bfGo(c), cta: c.food ? 'Ver restaurantes' : 'Usar en un viaje',
      bigSt: 'line-height: 1.1; font-weight: 900; font-size: ' + (c.big.length > 5 ? 19 : 27) + 'px', endSt: 'font-size: 12.5px; font-weight: 700; color: ' + (c.soon ? '#B26A00' : '#4B5563') }));
    Object.assign(v, {
      bfIs: bfOn, bfOpen: () => spGo('benefits'), bfSim: () => set({ bfSim: (bfS + 1) % 4, bfNew: false, bfEr: '' }), bfSimL: ['Simular: normal ›', 'Simular: gratis listo ›', 'Simular: vacío ›', 'Simular: error ›'][bfS],
      bfFail: bfS === 3, bfOk: bfS !== 3, bfRetry: () => set({ bfSim: 0 }), bfHasF: bfS !== 2, bfReady: bfS === 1,
      bfFreeT: bfS === 1 ? '¡Tu próximo viaje es gratis!' : 'Te faltan ' + (5 - bfDone) + ' viajes para uno gratis', bfFreeS: bfS === 1 ? 'Completaste 5 viajes. Después de usarlo, la cuenta empieza de nuevo.' : 'Haz 5 viajes pagados y el sexto es gratis.',
      bfStampA: bfDone + ' de 5 viajes hechos', bfUseFree: () => bfGo({ go: 'free' }),
      bfStamps: [1, 2, 3, 4, 5, 6].map((n) => { const on = n <= bfDone, g = n === 6; return { n, on: on && !g, off: !on && !g, gift: g, color: bfS === 1 ? '#0B3E91' : '#FFFFFF',
        style: 'width: 44px; height: 44px; box-sizing: border-box; border-radius: 22px; display: flex; align-items: center; justify-content: center; border: 2px ' + (g && bfS !== 1 ? 'dashed' : 'solid') + ' ' + (on || (g && bfS === 1) ? '#FFFFFF' : 'rgba(255,255,255,.45)') + '; background: ' + (on || (g && bfS === 1) ? '#FFFFFF' : 'transparent') }; }),
      bfList: bfL, bfHas: bfL.length > 0, bfNone: !bfL.length, bfCount: bfL.length ? 'Tus cupones (' + bfL.length + ')' : 'Tus cupones',
      bfCode: st.bfC || '', bfType: (e) => set({ bfC: e.target.value.toUpperCase().slice(0, 20), bfEr: '' }), bfErr: st.bfEr || '', bfCodeSim: () => set({ bfCS: (bfK + 1) % 4, bfEr: '' }), bfCodeSimL: ['Simular: código bueno ›', 'Simular: ya es de otra cuenta ›', 'Simular: vencido ›', 'Simular: no existe ›'][bfK],
      bfAddSt: 'flex: none; height: 50px; padding: 0 20px; border: none; border-radius: 25px; font-family: inherit; font-size: 15px; font-weight: 800; cursor: pointer; background: ' + ((st.bfC || '').trim() ? '#0B57D0' : '#E5E7EB') + '; color: ' + ((st.bfC || '').trim() ? '#FFFFFF' : '#6B7280'),
      bfAdd: () => { if (!(st.bfC || '').trim()) return; if (bfK) return set({ bfEr: ['', 'Este cupón ya fue cargado en otra cuenta.', 'Este cupón ya venció.', 'Ese código no existe. Revísalo e inténtalo de nuevo.'][bfK] }); if (st.bfNew) return set({ bfEr: 'Este cupón ya está en tu cuenta.' }); set({ bfNew: true, bfC: '', bfEr: '', ...oToast('Cupón de regalo guardado en tu cuenta.') }); },
      bfTog: () => set({ bfU: !st.bfU }), bfUsedO: !!st.bfU, bfOpenTx: st.bfU ? 'true' : 'false', bfArrow: st.bfU ? 'keyboard_arrow_up' : 'keyboard_arrow_down',
      bfUsed: [['Viaje gratis', '12 dic 2026', 1800], ['Regalo para comer', '3 dic 2026', 1500]].map(([name, date, n], i) => ({ name, date, save: 'Ahorraste ' + money(n), style: 'display: flex; align-items: center; gap: 10px; padding: 12px 14px; border-top: ' + (i ? '1px solid #E5E7EB' : 'none') })),
      bfSheet: bfOn && !!st.bfId, bfCur: bfL.find((c) => c.id === st.bfId) || {}, bfClose: () => set({ bfId: '' }), bfCopy: () => set(oToast('Código copiado.')),
    });
    const bfJ = { ...spZ, screen: 'benefits', back: null, bfSim: 0, bfNew: false, bfId: '', bfC: '', bfEr: '', bfCS: 0, bfU: false };
    Object.assign(jumps, { benefits: bfJ, benefitsfree: { ...bfJ, bfSim: 1 }, benefitsnone: { ...bfJ, bfSim: 2 } });
    if (bfOn) current = ['benefits', 'benefitsfree', 'benefitsnone', 'benefits'][bfS];
'''
