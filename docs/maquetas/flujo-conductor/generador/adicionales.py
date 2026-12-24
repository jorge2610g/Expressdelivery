"""Pantalla 12 del conductor: adicionales por zona y hora («panal»). PROPUESTA (2026-12-24): falta que el propietario la apruebe; no existe en la app.

El mapa del Inicio cambia de «Calor» a «Adicionales». Cada hexágono con monto paga ese extra por viaje recogido dentro de él en la hora elegida.
Se dibuja en bolivianos (Trinidad). Usa las mismas piezas de inicio.py, solicitudes.py, servicio.py y paginas.py.
"""
from pedidos import B, I, IF, FOR, BT
INK, MUT, SOFT = '#111827', '#4B5563', '#E6EEFC'
SH = 'box-shadow:0 3px 12px rgba(17,24,39,.18);'
# El panal va sobre las calles y debajo del conductor; gira con el mapa y los montos quedan derechos
PANAL = IF('adiMap', FOR('hexs', 'x', BT('x.go', '{{x.st}}', '<span style="{{x.in}}"><span style="{{x.tx}}">{{x.t}}</span></span>', 'aria-label="{{x.a}}" aria-pressed="{{x.on}}"'), 20))
SEG = IF('hasAdi', f'<div role="group" aria-label="Qué ver en el mapa" style="align-self:flex-start;display:inline-flex;gap:4px;padding:4px;border-radius:24px;background:#FFFFFF;{SH}">' + BT('seeHeat', '{{heatSt}}', 'Calor', 'aria-pressed="{{heatOn}}"') + BT('seeAdi', '{{adiSt}}', 'Adicionales', 'aria-pressed="{{adiOn}}"') + '</div>')
HORAS = IF('adiMap', f'<div style="border-radius:24px;background:#FFFFFF;{SH}padding:12px 14px 14px;display:flex;flex-direction:column;gap:10px">'
  f'<div style="display:flex;align-items:center;gap:8px"><span style="flex:1;min-width:0;display:flex;flex-direction:column;gap:2px"><span style="font-size:17px;line-height:1.2;font-weight:900">{{{{adiT}}}}</span><span style="font-size:13px;line-height:1.3;color:{MUT}">{{{{adiS}}}}</span></span>'
  + BT('adiHelp', 'width:44px;height:44px;flex:none;border:none;border-radius:22px;background:transparent;padding:0;display:flex;align-items:center;justify-content:center', I('help_outline', 24, MUT), 'aria-label="Cómo funcionan los adicionales"') + '</div>'
  + '<div role="group" aria-label="Hora" style="display:flex;padding:3px;border-radius:22px;background:#F1F3F6">' + FOR('horas', 'h', BT('h.go', '{{h.st}}', '{{h.t}}', 'aria-pressed="{{h.on}}"'), 5) + '</div></div>')
def paso(icon, t, s): return f'<div style="display:flex;gap:13px;align-items:flex-start"><span style="width:42px;height:42px;flex:none;border-radius:21px;background:{SOFT};display:flex;align-items:center;justify-content:center">{I(icon, 23, B)}</span><span style="display:flex;flex-direction:column;gap:2px"><span style="font-size:16px;font-weight:900">{t}</span><span style="font-size:14px;line-height:1.4;color:{MUT}">{s}</span></span></div>'
INFO = IF('adiInfo', BT('adiNo', 'position:absolute;inset:0;width:100%;border:none;padding:0;background:rgba(17,24,39,.45);z-index:7', '', 'aria-label="Cerrar"') + '<div role="dialog" aria-label="Cómo funcionan los adicionales" style="position:absolute;left:0;right:0;bottom:0;z-index:8;background:#FFFFFF;border-radius:28px 28px 0 0;padding:10px 20px 20px;box-sizing:border-box;display:flex;flex-direction:column;gap:18px"><span style="align-self:center;width:44px;height:5px;border-radius:3px;background:#D1D5DB"></span><span style="font-size:22px;font-weight:900">Cómo funcionan los adicionales</span>'
  + paso('place', 'Cuenta dónde recoges', 'Ganas el adicional de la zona donde sube el pasajero, no el de la zona donde lo dejas.')
  + paso('schedule', 'Cambian con la hora', 'Toca otra hora para ver qué zonas van a pagar más y organizarte.')
  + paso('account_balance_wallet', 'Van a tu billetera', 'Se suman al completar el viaje. No se pueden retirar: los usas en tu suscripción, comisiones y compras en Express.')
  + BT('adiNo', f'min-height:54px;border:none;border-radius:27px;background:{B};color:#FFFFFF;font-size:17px;font-weight:900', 'Entendido') + '</div>')
STEPS = [('x_map', '12. Panal de adicionales'), ('x_hour', '12b. Mirar otra hora'), ('x_zone', '12c. Tocar una zona'), ('x_heat', '12d. Cambiar al mapa de calor'), ('x_info', '12e. Cómo funcionan'), ('x_req', '12f. Llega un viaje con adicional'), ('x_trip', '12g. Viaje en curso'), ('x_pay', '12h. Cobrar el viaje'), ('x_win', '12i. Adicional ganado'), ('x_wal', '12j. Billetera')]
JS = r"""
    // ---- Adicionales ---- hexágonos [columna, fila]; montos en Bs por franja horaria
    const ZN = { '-1,-2': 'Zona Norte', '0,-2': 'Zona Norte', '1,-2': 'Zona Norte', '0,-1': 'Zona Norte', '1,-1': 'Terminal', '2,-1': 'Terminal', '1,0': 'Terminal', '0,0': 'Centro', '-1,0': 'Centro', '0,1': 'Centro', '-1,1': 'Mercado', '-2,1': 'Mercado', '-1,-1': 'Hospital', '-2,0': 'Hospital', '-2,-1': 'Hospital', '1,1': 'Universidad', '2,1': 'Universidad' };
    const HR = [['7 a 9', '7:00 a 9:00', { '1,1': 3, '2,1': 2, '0,1': 1, '-1,1': 2, '-2,1': 1, '0,0': 1 }], ['12 a 14', '12:00 a 14:00', { '0,0': 2, '-1,0': 2, '0,1': 1, '-1,1': 3, '-2,1': 1, '1,1': 1 }], ['17 a 19', '17:00 a 19:00', { '0,0': 2, '-1,0': 1, '0,-1': 2, '1,-1': 3, '2,-1': 2, '1,0': 1, '1,-2': 2, '0,-2': 1, '-1,1': 1, '-1,-1': 1, '-2,0': 1 }], ['19 a 21', '19:00 a 21:00', { '0,-1': 3, '0,-2': 3, '1,-2': 2, '-1,-2': 1, '1,-1': 2, '0,0': 1, '-1,-1': 1 }], ['21 a 23', '21:00 a 23:00', { '1,-1': 3, '2,-1': 3, '1,0': 2, '0,0': 2, '-1,0': 1, '0,1': 1, '-2,0': 1 }]];
    const hi_ = st.h == null ? 2 : st.h, slot = HR[hi_], RX = 56, HW = RX * Math.sqrt(3), poly = 'clip-path:polygon(50% 0,100% 25%,100% 75%,50% 100%,0 75%,0 25%)', bsOn = !!st.bs, adiMap = bsOn && !!st.adi && !st.job && !st.sv && !st.pg, here = slot[2]['0,0'] || 0, sel = st.hex && slot[2][st.hex] ? st.hex : null;
    const segSt = (o) => 'min-height:40px;border:none;border-radius:20px;padding:0 15px;font-size:14px;font-weight:800;background:' + (o ? '#0B57D0' : 'transparent') + ';color:' + (o ? '#FFFFFF' : '#111827');
    Object.assign(v, { hasAdi: bsOn, adiMap, hexs: Object.entries(adiMap ? slot[2] : {}).map(([k, m]) => { const [c, r] = k.split(',').map(Number), x = (c + (r % 2 ? .5 : 0)) * HW - 14, y = r * RX * 1.5 + 8, on = sel === k, w = on ? 4 : 1.5; return { t: '+' + m, on, a: ZN[k] + ', adicional de Bs ' + m, go: () => set({ hex: on ? null : k }),
        st: 'position:absolute;border:none;padding:0;left:' + (x - HW / 2).toFixed(1) + 'px;top:' + (y - RX).toFixed(1) + 'px;width:' + HW.toFixed(1) + 'px;height:' + 2 * RX + 'px;opacity:' + (on ? 1 : .8) + ';' + poly + ';background:' + (on ? '#111827' : '#FFFFFF'),
        in: 'position:absolute;inset:' + w + 'px;display:flex;align-items:center;justify-content:center;' + poly + ';background:' + ['', '#C3D7F8', '#6FA0F0', '#0B57D0'][m],
        tx: 'transform:rotate(' + (st.north ? 0 : 8) + 'deg)' + (k === '0,0' ? ' translate(0,-32px)' : '') + ';font-size:19px;font-weight:900;color:' + (m === 3 ? '#FFFFFF' : '#0B2A5B') }; }),
      seeHeat: () => set({ adi: false, hex: null }), seeAdi: () => set({ adi: true }), heatOn: !st.adi, adiOn: !!st.adi, heatSt: segSt(!st.adi), adiSt: segSt(!!st.adi),
      adiT: sel ? ZN[sel] + ': + Bs ' + slot[2][sel] + ' por viaje' : hi_ === 2 ? (here ? 'Estás en + Bs ' + here + ' por viaje' : 'Aquí no hay adicional ahora') : 'Aquí pagará ' + (here ? '+ Bs ' + here + ' por viaje' : 'sin adicional'), adiS: (hi_ === 2 ? 'Ahora' : 'Hoy') + ', de ' + slot[1],
      horas: HR.map((h, i) => ({ t: h[0], on: i === hi_, go: () => set({ h: i, hex: null }), st: 'flex:1;min-width:0;min-height:44px;border:none;border-radius:20px;padding:0;white-space:nowrap;font-size:13px;font-weight:800;background:' + (i === hi_ ? '#0B57D0' : 'transparent') + ';color:' + (i === hi_ ? '#FFFFFF' : '#111827') })),
      adiInfo: !!st.ai, adiHelp: () => set({ ai: true }), adiNo: () => set({ ai: false }) });
    if (bsOn) v.amount = st.hid ? '••••' : 'Bs 46';
    if (adiMap) { v.busy = false; v.quiet = false; }
    const adiCur = !bsOn ? null : st.pg === 'wal' ? 'x_wal' : st.job ? 'x_req' : st.sv ? (st.dl === 'pay' ? 'x_pay' : 'x_trip') : st.dl ? 'x_pay' : st.toast ? 'x_win' : st.ai ? 'x_info' : !st.adi ? 'x_heat' : sel ? 'x_zone' : hi_ !== 2 ? 'x_hour' : 'x_map';
    const X0 = { on: true, bs: true, adi: true }, XT = { ...X0, sv: 'ride', n: 1, jb: 'adi', fare: 5 };
    Object.assign(jumps, { x_map: X0, x_hour: { ...X0, h: 3 }, x_zone: { ...X0, hex: '1,-1' }, x_heat: { ...X0, adi: false }, x_info: { ...X0, ai: true }, x_req: { ...X0, job: 'adi' }, x_trip: { ...XT, n: 3 }, x_pay: { ...XT, n: 3, dl: 'pay' }, x_win: { ...X0, toast: ['+ Bs 2 en tu billetera', 'Adicional de la zona Centro'] }, x_wal: { ...X0, pg: 'wal' } });
"""
