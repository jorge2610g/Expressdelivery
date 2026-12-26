"""Pantalla 13 del conductor (2026-12-26): elegir qué viajes recibe, «Ofertado» y «Precio fijo».

En la app: lib/driver_work_modes.dart (PR #1226). Reutiliza las piezas de siempre: las filas con interruptor de «Métodos de cobro», la recarga con QR,
la solicitud, el detalle del historial y la billetera. Aquí van el aviso del Inicio, las páginas y los pasos;
paginas.py mete PAGES dentro de sus páginas y proto.py inserta JS.
Estado: md (se está en la pantalla 13), mo/mf (interruptores), ms (saldo en Bs), mp (plan vigente), mneed (recarga para encender).
"""
from pedidos import I, IF, BT
from solicitudes import INK, big

# Aviso del Inicio: saldo bajo (discreto) o precio fijo en pausa. Toca el texto para abrir «Qué viajes recibo».
HOME = IF('mdAviso', big('<div style="{{mdSt}}">' + BT('mdOpen', f'flex:1;min-width:{{mdMin}};min-height:44px;border:none;background:transparent;padding:0;display:flex;align-items:center;gap:10px;text-align:left;color:{INK}', '<span class="mi" style="font-size:24px;color:{{mdIcC}}">{{mdIc}}</span><span style="flex:1;min-width:0;display:flex;flex-direction:column;gap:2px"><span style="font-size:14.5px;line-height:1.3;font-weight:900">{{mdT}}</span>' + IF('mdS', '<span style="font-size:13px;line-height:1.3">{{mdS}}</span>') + '</span>')
  + BT('mdTop', 'margin-left:auto;min-height:44px;border:none;border-radius:22px;background:#0B57D0;color:#FFFFFF;padding:0 16px;font-size:14px;font-weight:900', 'Recargar') + '</div>'))

STEPS = [('md_a', '13a. Perfil: la fila nueva'), ('md_b', '13b. Qué viajes recibo'), ('md_c', '13c. Encender precio fijo sin saldo'), ('md_d', '13d. Saldo bajo'), ('md_e', '13e. En pausa: Inicio'), ('md_e2', '13e. En pausa: mi pantalla'), ('md_f', '13f. Ofertado sin plan'), ('md_g', '13g. Solicitud de precio fijo'), ('md_h', '13h. Solicitud ofertada'), ('md_i', '13i. Viaje terminado'), ('md_j', '13j. Billetera')]

# Va dentro de paginas.py, donde viven list, note, kv, btn, seg, page y say2
PAGES = r"""
    const BsN = (n) => 'Bs ' + (Number.isInteger(n) ? n : n.toFixed(2).replace('.', ',')), MIN = 5, mPausa = !!st.mf && st.ms < MIN;
    const mTop = (need) => set({ sh: 'mtop', mneed: !!need, amt: '20' });
    PG.modos = () => {
      // sin plan o sin saldo el interruptor sale apagado y tocarlo lleva a pagar
      const on = { mo: !!st.mo && !!st.mp, mf: !!st.mf && !mPausa }, flip = (k) => () => { const o = k === 'mo' ? 'mf' : 'mo'; if (on[k] && !on[o]) return say2('Elige al menos uno'); if (k === 'mf' && !on.mf && st.ms < MIN) return mTop(true); if (k === 'mo' && !st.mp) return set({ mo: true, toast: null, pg: 'sub', ws: 'nosub' }); set({ [k]: !on[k], toast: null }); };
      return { t: 'Qué viajes recibo', back: 'prof', b: [
        { rows: list([{ t: 'Ofertado', s: 'Pagas tu plan. Sin beneficios.', sw: 1, on: on.mo, go: flip('mo') }, { ic: 'workspace_premium', tone: st.mp ? 'ok' : 'wait', t: st.mp ? 'Plan activo' : 'Sin plan vigente', s: st.mp ? 'Hasta el 28/12' : '', go: page('sub', { ws: st.mp ? null : 'nosub' }) }]) },
        ...(st.mo && !st.mp ? [note('wait', 'info', 'Elige un plan para recibir ofertados', '', 'Ver planes', page('sub', { ws: 'nosub' }), st.mf ? 'Apagar ofertado' : '', () => set({ mo: false, toast: null }))] : []),
        { rows: list([{ t: 'Precio fijo', s: 'Pagas 10 % por viaje, de tu saldo. Con cupones y adicionales.', sw: 1, on: on.mf, go: flip('mf') }, { ic: 'account_balance_wallet', t: 'Saldo ' + BsN(st.ms), chip: 'Recargar', cs: 'blue', noch: true, go: () => mTop(false) }]) },
        ...(mPausa ? [note('wait', 'pause_circle', 'Precio fijo en pausa', 'Recarga Bs 5 o más', '', null, st.mo ? 'Apagar precio fijo' : '', () => set({ mf: false, toast: null }))] : [])] };
    };
    SH.mtop = () => [st.mneed ? 'Recarga para empezar' : 'Recargar saldo', [{ text: 'Mínimo Bs 5. De tu saldo sale el 10\u00a0% de cada viaje.' }, seg([['5', 'Bs 5'], ['10', 'Bs 10'], ['20', 'Bs 20']], String(st.amt), (k) => set({ amt: k })), btn('Recargar', () => set({ sh: 'pay', ws: 'bob' })), btn('Ahora no', () => set({ sh: null }), 'line')]];
    if (st.md) {
      // la recarga con QR de siempre: al confirmarse vuelve a donde estaba, con el precio fijo encendido si era para eso
      const paid = () => set({ sh: 'okp', ms: st.ms + Number(st.amt), mf: st.mneed ? true : st.mf, ws: null });
      SH.pay = () => ['Recarga con VeriPagos', [{ qr: true }, { badge: 'Bs ' + st.amt, s: 'Paga este QR desde la aplicación de tu banco.', ic: 'qr_code_2', bg: '#E6EEFC', fg: '#0B57D0' }, note('wait', 'schedule', 'Esperando confirmación del proveedor', 'El saldo se acredita solo cuando el proveedor confirma el pago.'), btn('Verificar pago', paid), btn('Cerrar', () => set({ sh: null, ws: null }), 'line')]];
      SH.okp = () => ['', [{ badge: '¡Pago confirmado!', s: st.mneed ? 'Precio fijo ya está encendido.' : 'Tu saldo es ' + BsN(st.ms) + '.', ic: 'check', bg: '#ECFDF3', fg: '#0F7A37' }, btn('Finalizar', () => set({ sh: null, mneed: false }))]];
      PG.det = () => ({ t: 'Viaje terminado', back: 'modos', b: [note('ok', 'check_circle', 'Completado', 'Hoy · 17:42 · Precio fijo'), { map: true }, { rows: list([{ ic: 'my_location', plain: 1, t: '18 de Septiembre con Sotomayor', s: 'Origen' }, { ic: 'location_on', plain: 1, t: 'Vivar con Serrano', s: 'Destino' }]) },
        kv([['Valor del viaje', 'Bs 7'], ['El pasajero te paga', 'Bs 5'], ['Express te pone', 'Bs 2'], ['Adicional Centro', '+ Bs 1'], ['Comisión Express 10\u00a0%', '−\u00a0Bs\u00a00,70'], ['Te queda', 'Bs 7,30', 'sum']]), btn('Ver mi billetera', page('wal', { ms: 27.3 }))] });
      PG.wal = () => ({ t: 'Billetera', acts: [['refresh', 'Actualizar', () => {}]], b: [{ hero: BsN(st.ms), heroL: 'Saldo disponible', s: '', btns: 'margin-top:14px;display:flex;gap:10px', top: true, out: st.ms > 0, go: () => mTop(false), go2: () => say2('(Maqueta) Retirar') },
        { h: 'Movimientos' }, { rows: list([['add_circle', 'Adicional Centro', 'Hoy 17:42', 1], ['local_offer', 'Cupón de Express', 'Hoy 17:42', 2], ['percent', 'Comisión Express', 'Hoy 17:42', -0.7], ['add', 'Recarga', 'Hoy 9:10', 20]].map(([ic, t, s, n]) => ({ ic, tone: n > 0 ? 'ok' : 'off', t, s, r: (n > 0 ? '+ ' : '− ') + BsN(Math.abs(n)), plus: n > 0 }))) }] });
    }
"""

JS = r"""
    // ---- Ofertado y precio fijo ----
    const M0 = { md: true, on: true }, MJ = { md_a: { pg: 'prof', dw: 'md' }, md_b: { pg: 'modos' }, md_c: { pg: 'modos', sh: 'mtop', mneed: true, mf: false, ms: 0, amt: '20' }, md_d: { ms: 6 }, md_e: { ms: 3 }, md_e2: { pg: 'modos', ms: 3 }, md_f: { pg: 'modos', mp: false }, md_g: { job: 'mdfix' }, md_h: { job: 'mdof' }, md_i: { pg: 'det' }, md_j: { pg: 'wal', ms: 27.3 } };
    for (const k of Object.keys(MJ)) jumps[k] = { ...M0, ...MJ[k] };
    const mLow = !!st.mf && st.ms < 10, mStop = !!st.mf && st.ms < 5;
    const mdCur = !st.md ? null : st.job ? (st.job === 'mdfix' ? 'md_g' : 'md_h') : st.pg === 'prof' ? 'md_a' : st.pg === 'modos' ? (st.sh ? 'md_c' : mStop ? 'md_e2' : st.mo && !st.mp ? 'md_f' : 'md_b') : st.pg === 'det' ? 'md_i' : st.pg === 'wal' ? 'md_j' : !st.pg && mStop ? 'md_e' : !st.pg && mLow ? 'md_d' : null;
    if (st.md) Object.assign(v, { amount: st.hid ? '••••' : 'Bs 46', mdAviso: mLow && !st.pend && !st.job,
      mdT: mStop ? 'Precio fijo en pausa' : 'Te quedan Bs ' + String(st.ms).replace('.', ',') + ' para comisiones', mdS: mStop ? 'Recarga Bs 5 o más' : '', mdIc: mStop ? 'pause_circle' : 'account_balance_wallet', mdIcC: mStop ? '#92400E' : '#0B57D0',
      mdMin: st.big ? '230px' : '150px', mdSt: '--f:' + (st.big ? 1.45 : 1) + ';border-radius:24px;padding:8px 8px 8px 14px;display:flex;flex-wrap:wrap;align-items:center;gap:8px;box-shadow:0 3px 12px rgba(17,24,39,.18);background:' + (mStop ? '#FEF3C7' : '#FFFFFF'),
      mdOpen: () => set({ pg: 'modos' }), mdTop: () => set({ sh: 'mtop', mneed: false, amt: '20' }) });
    else v.mdAviso = false;
    // Etiqueta del Inicio: qué viajes recibe; abre 13b
    Object.assign(v, { mdPill: !!st.md && !st.pend && !st.job, mdPillTx: st.mo && st.mp && st.mf && !mStop ? 'Ofertado y precio fijo' : st.mf && !mStop ? 'Precio fijo' : st.mo && st.mp ? 'Ofertado' : 'Elige qué viajes recibir', mdPillSt: pill('#FFFFFF', '#111827') });
"""
