"""Pantalla 13 del conductor (2026-12-26): con plan elige «Ofertado» y «Precio fijo» sin comisión; sin plan recibe
precio fijo, paga comisión y puede deber hasta un límite.

En la app: lib/driver_work_modes.dart. Reutiliza las piezas de siempre: las filas con interruptor de «Métodos de cobro», la recarga con QR,
la solicitud, el detalle del historial y la billetera. Aquí van el aviso del Inicio, las páginas y los pasos;
paginas.py mete PAGES dentro de sus páginas y proto.py inserta JS.
Estado: md (se está en la pantalla 13), mo/mf (elección guardada), ms (saldo en Bs; negativo = deuda), mp (plan vigente).
"""
from pedidos import I, IF, BT
from solicitudes import INK, big

# Aviso del Inicio: cerca del límite (discreto) o precio fijo en pausa. Toca el texto para abrir «Qué viajes recibo».
HOME = IF('mdAviso', big('<div style="{{mdSt}}">' + BT('mdOpen', f'flex:1;min-width:{{mdMin}};min-height:44px;border:none;background:transparent;padding:0;display:flex;align-items:center;gap:10px;text-align:left;color:{INK}', '<span class="mi" style="font-size:24px;color:{{mdIcC}}">{{mdIc}}</span><span style="flex:1;min-width:0;display:flex;flex-direction:column;gap:2px"><span style="font-size:14.5px;line-height:1.3;font-weight:900">{{mdT}}</span>' + IF('mdS', '<span style="font-size:13px;line-height:1.3">{{mdS}}</span>') + '</span>')
  + BT('mdTop', 'margin-left:auto;min-height:44px;border:none;border-radius:22px;background:#0B57D0;color:#FFFFFF;padding:0 16px;font-size:14px;font-weight:900', 'Recargar') + '</div>'))

STEPS = [('md_a', '13a. Perfil: la fila'), ('md_b', '13b. Con plan'), ('md_c', '13c. Sin plan'), ('md_d', '13d. Cerca del límite'), ('md_e', '13e. En pausa: Inicio'), ('md_e2', '13e. En pausa: mi pantalla'), ('md_f', '13f. Solicitud sin plan'), ('md_g', '13g. Precio fijo con plan'), ('md_h', '13h. Solicitud ofertada'), ('md_i', '13i. Viaje terminado'), ('md_j', '13j. Billetera con deuda')]

# Va dentro de paginas.py, donde viven list, note, kv, btn, seg, inp, page y say2
PAGES = r"""
    // Sin plan puede deber hasta Bs 10; en pausa cuando ya no alcanza ni la comisión más chica (Bs 0,50)
    const BsN = (n) => 'Bs ' + (Number.isInteger(n) ? n : n.toFixed(2).replace('.', ',')), LIM = 10, COMMIN = .5, mPausa = !st.mp && st.ms + LIM < COMMIN;
    const mTop = () => set({ sh: 'mtop', amt: '20' });
    PG.modos = () => {
      // efectivo: sin plan solo precio fijo, encendido solo; en pausa sale apagado
      const on = { mo: !!st.mp && !!st.mo, mf: st.mp ? !!st.mf : !mPausa }, toPlans = page('sub', { ws: 'nosub' });
      const flip = (k) => () => { if (!st.mp) return k === 'mo' ? toPlans() : mPausa ? mTop() : set({ sh: null, toast: ['Sin plan recibes solo precio fijo', '', 'Ver planes', toPlans] }); const o = k === 'mo' ? 'mf' : 'mo'; if (on[k] && !on[o]) return say2('Elige al menos uno'); set({ [k]: !on[k], toast: null }); };
      const saldo = { ic: 'account_balance_wallet', t: st.ms < 0 ? 'Debes ' + BsN(-st.ms) : 'Saldo ' + BsN(st.ms), s: st.mp ? '' : 'Puedes deber hasta ' + BsN(LIM), chip: 'Recargar', cs: 'blue', noch: true, go: mTop };
      const ofertado = { rows: list([{ t: 'Ofertado', s: st.mp ? 'Con tu plan. Sin beneficios.' : 'Con un plan recibes también ofertados, sin comisión.', sw: 1, on: on.mo, go: flip('mo') },
        st.mp ? { ic: 'workspace_premium', tone: 'ok', t: 'Plan activo', s: 'Hasta el 28/12', go: page('sub', { ws: null }) } : { ic: 'workspace_premium', tone: 'wait', t: 'Sin plan vigente', chip: 'Ver planes', cs: 'blue', noch: true, go: toPlans }]) };
      const fijo = { rows: list([{ t: 'Precio fijo', s: st.mp ? 'Sin comisión con tu plan. Con cupones y adicionales.' : 'Pagas 10 % por viaje. Con cupones y adicionales.', sw: 1, on: on.mf, go: flip('mf') }, ...(!st.mp || st.ms < 0 ? [saldo] : [])]) };
      return { t: 'Qué viajes recibo', back: 'prof', b: st.mp ? [ofertado, fijo] : [fijo, ...(mPausa ? [note('wait', 'pause_circle', 'Precio fijo en pausa', 'Llegaste al límite de ' + BsN(LIM) + '. Recarga o compra un plan.', 'Recargar', mTop)] : []), ofertado] };
    };
    SH.mtop = () => ['Recargar billetera', [inp('Monto', 'amt', 'numeric', 1), seg([['20', 'Bs 20'], ['50', 'Bs 50'], ['100', 'Bs 100']], String(st.amt), (k) => set({ amt: k })), { text: 'Ingresa el monto que deseas agregar a tu billetera.' }, btn('Continuar al pago', () => set({ sh: 'pay', ws: 'bob' }))]];
    if (st.md) {
      // la recarga con QR de siempre: al confirmarse vuelve a donde estaba
      const paid = () => set({ sh: 'okp', ms: st.ms + Number(st.amt), ws: null });
      SH.pay = () => ['Recarga con VeriPagos', [{ qr: true }, { badge: 'Bs ' + st.amt, s: 'Paga este QR desde la aplicación de tu banco.', ic: 'qr_code_2', bg: '#E6EEFC', fg: '#0B57D0' }, note('wait', 'schedule', 'Esperando confirmación del proveedor', 'El saldo se acredita solo cuando el proveedor confirma el pago.'), btn('Verificar pago', paid), btn('Cerrar', () => set({ sh: null, ws: null }), 'line')]];
      SH.okp = () => ['', [{ badge: '¡Pago confirmado!', s: st.ms < 0 ? 'Debes ' + BsN(-st.ms) + '.' : 'Tu saldo es ' + BsN(st.ms) + '.', ic: 'check', bg: '#ECFDF3', fg: '#0F7A37' }, btn('Finalizar', () => set({ sh: null }))]];
      PG.det = () => ({ t: 'Viaje terminado', back: 'modos', b: [note('ok', 'check_circle', 'Completado', 'Hoy · 17:42 · Precio fijo'), { map: true }, { rows: list([{ ic: 'my_location', plain: 1, t: '18 de Septiembre con Sotomayor', s: 'Origen' }, { ic: 'location_on', plain: 1, t: 'Vivar con Serrano', s: 'Destino' }]) },
        kv([['Valor del viaje', 'Bs 7'], ['El pasajero te paga', 'Bs 5'], ['Express te pone', 'Bs 2'], ['Adicional Centro', '+ Bs 1'], ['Comisión Express 10\u00a0%', '−\u00a0Bs\u00a00,70'], ['Te queda', 'Bs 7,30', 'sum']]), btn('Ver mi billetera', page('wal', { ms: st.ms + 2.3 }))] });
      PG.wal = () => ({ t: 'Billetera', acts: [['refresh', 'Actualizar', () => {}]], b: [{ hero: (st.ms < 0 ? '− ' : '') + BsN(Math.abs(st.ms)), heroL: st.ms < 0 ? 'Saldo por regularizar' : 'Saldo disponible', s: '', btns: 'margin-top:14px;display:flex;gap:10px', top: true, out: st.ms > 0, go: mTop, go2: () => say2('(Maqueta) Retirar') },
        { h: 'Movimientos' }, { rows: list((st.ms < 0 ? [['percent', 'Comisión Express', 'Hoy 17:42', -0.7], ['percent', 'Comisión Express', 'Hoy 15:05', -0.8], ['percent', 'Comisión Express', 'Ayer 19:20', -1.2]] : [['add_circle', 'Adicional Centro', 'Hoy 17:42', 1], ['local_offer', 'Cupón de Express', 'Hoy 17:42', 2], ['percent', 'Comisión Express', 'Hoy 17:42', -0.7], ['add', 'Recarga', 'Hoy 9:10', 20]]).map(([ic, t, s, n]) => ({ ic, tone: n > 0 ? 'ok' : 'off', t, s, r: (n > 0 ? '+ ' : '− ') + BsN(Math.abs(n)), plus: n > 0 }))) }] });
    }
"""

JS = r"""
    // ---- Ofertado y precio fijo ----
    const M0 = { md: true, on: true }, MJ = { md_a: { pg: 'prof', dw: 'md' }, md_b: { pg: 'modos' }, md_c: { pg: 'modos', mp: false, ms: 0 }, md_d: { mp: false, ms: -8 }, md_e: { mp: false, ms: -10 }, md_e2: { pg: 'modos', mp: false, ms: -10 }, md_f: { job: 'mdfix', mp: false }, md_g: { job: 'mdfixp' }, md_h: { job: 'mdof' }, md_i: { pg: 'det', mp: false }, md_j: { pg: 'wal', mp: false, ms: -8 } };
    for (const k of Object.keys(MJ)) jumps[k] = { ...M0, ...MJ[k] };
    const mStop = !st.mp && st.ms + 10 < .5, mLow = !st.mp && !mStop && st.ms <= -7, mOff = !!st.mp && !!st.mo, mFix = st.mp ? !!st.mf : !mStop;
    const mdCur = !st.md ? null : st.job ? ({ mdfix: 'md_f', mdfixp: 'md_g' }[st.job] || 'md_h') : st.pg === 'prof' ? 'md_a' : st.pg === 'modos' ? (mStop ? 'md_e2' : st.mp ? 'md_b' : 'md_c') : st.pg === 'det' ? 'md_i' : st.pg === 'wal' ? 'md_j' : !st.pg && mStop ? 'md_e' : !st.pg && mLow ? 'md_d' : null;
    if (st.md) Object.assign(v, { amount: st.hid ? '••••' : 'Bs 46', mdAviso: (mStop || mLow) && !st.pend && !st.job,
      mdT: mStop ? 'Precio fijo en pausa' : 'Debes Bs ' + String(-st.ms).replace('.', ',') + ' de comisiones', mdS: mStop ? 'Recarga o compra un plan' : 'Al llegar a Bs 10 se pausa', mdIc: mStop ? 'pause_circle' : 'account_balance_wallet', mdIcC: mStop ? '#92400E' : '#0B57D0',
      mdMin: st.big ? '230px' : '150px', mdSt: '--f:' + (st.big ? 1.45 : 1) + ';border-radius:24px;padding:8px 8px 8px 14px;display:flex;flex-wrap:wrap;align-items:center;gap:8px;box-shadow:0 3px 12px rgba(17,24,39,.18);background:' + (mStop ? '#FEF3C7' : '#FFFFFF'),
      mdOpen: () => set({ pg: 'modos' }), mdTop: () => set({ sh: 'mtop', amt: '20' }) });
    else v.mdAviso = false;
    // Etiqueta del Inicio: qué viajes recibe; abre la pantalla
    Object.assign(v, { mdPill: !!st.md && !st.pend && !st.job, mdPillTx: mOff && mFix ? 'Ofertado y precio fijo' : mFix ? 'Precio fijo' : mOff ? 'Ofertado' : 'Precio fijo en pausa', mdPillSt: pill('#FFFFFF', '#111827') });
"""
