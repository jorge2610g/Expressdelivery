"""Pantalla 12 del conductor: adicionales por zona y hora («panal»). APROBADA por el propietario y aplicada en la app (2026-12-24).

El mapa del Inicio cambia de «Calor» a «Adicionales». Cada zona es un polígono que sigue calles y barrios, relleno de cuadritos de panal de 50 m: todos pagan el mismo extra por viaje recogido ahí.
Dos niveles (2026-12-25, como en la app): de lejos solo el polígono relleno; de cerca, además, los bordes de los cuadritos.
Se dibuja en bolivianos (Trinidad). Usa las mismas piezas de inicio.py, solicitudes.py, servicio.py y paginas.py.
"""
from pedidos import B, I, IF, FOR, BT, SIM
INK, MUT, SOFT = '#111827', '#4B5563', '#E6EEFC'
SH = 'box-shadow:0 3px 12px rgba(17,24,39,.18);'
# De lejos, el polígono relleno; de cerca, también los cuadritos. Va sobre las calles y debajo del conductor
PANAL = IF('adiMap', FOR('zons', 'z', '<svg width="2" height="2" viewBox="0 0 2 2" style="position:absolute;left:0;top:0;overflow:visible" stroke-linejoin="round" stroke-linecap="round"><path d="{{z.d}}" fill="{{z.fill}}" fill-opacity="0.45" fill-rule="evenodd" style="cursor:pointer" onClick="{{z.go}}"></path><path d="{{z.cells}}" fill="none" stroke="#FFFFFF" stroke-width="1" style="pointer-events:none"></path><path d="{{z.d}}" fill="none" stroke="{{z.line}}" stroke-width="{{z.lw}}" style="pointer-events:none"></path></svg>' + BT('z.go', '{{z.st}}', '<span style="{{z.pill}}">{{z.t}}</span>', 'aria-label="{{z.a}}" aria-pressed="{{z.on}}"'), 5))
# En la app se acerca con dos dedos; aquí, con este botón de prueba
ZOOM = IF('adiMap', BT('adiZoom', SIM + 'align-self:flex-start;min-height:30px;padding:0 10px;font-size:12px;background:#FFFFFF;', '{{adiZoomTx}}'))
SEG = IF('hasAdi', f'<div role="group" aria-label="Qué ver en el mapa" style="align-self:flex-start;display:inline-flex;gap:4px;padding:4px;border-radius:24px;background:#FFFFFF;{SH}">' + BT('seeHeat', '{{heatSt}}', 'Calor', 'aria-pressed="{{heatOn}}"') + BT('seeAdi', '{{adiSt}}', 'Adicionales', 'aria-pressed="{{adiOn}}"') + '</div>')
HORAS = IF('adiMap', f'<div style="border-radius:24px;background:#FFFFFF;{SH}padding:12px 14px 14px;display:flex;flex-direction:column;gap:10px">'
  f'<div style="display:flex;align-items:center;gap:8px"><span style="flex:1;min-width:0;display:flex;flex-direction:column;gap:2px"><span style="font-size:17px;line-height:1.2;font-weight:900">{{{{adiT}}}}</span><span style="font-size:13px;line-height:1.3;color:{MUT}">{{{{adiS}}}}</span></span>'
  + BT('adiHelp', 'width:44px;height:44px;flex:none;border:none;border-radius:22px;background:transparent;padding:0;display:flex;align-items:center;justify-content:center', I('help_outline', 24, MUT), 'aria-label="Cómo funcionan los adicionales"') + '</div>'
  + '<div role="group" aria-label="Hora" style="display:flex;padding:3px;border-radius:22px;background:#F1F3F6">' + FOR('horas', 'h', BT('h.go', '{{h.st}}', '{{h.t}}', 'aria-pressed="{{h.on}}"'), 5) + '</div></div>')
def paso(icon, t, s): return f'<div style="display:flex;gap:13px;align-items:flex-start"><span style="width:42px;height:42px;flex:none;border-radius:21px;background:{SOFT};display:flex;align-items:center;justify-content:center">{I(icon, 23, B)}</span><span style="display:flex;flex-direction:column;gap:2px"><span style="font-size:16px;font-weight:900">{t}</span><span style="font-size:14px;line-height:1.4;color:{MUT}">{s}</span></span></div>'
INFO = IF('adiInfo', BT('adiNo', 'position:absolute;inset:0;width:100%;border:none;padding:0;background:rgba(17,24,39,.45);z-index:7', '', 'aria-label="Cerrar"') + '<div role="dialog" aria-label="Cómo funcionan los adicionales" style="position:absolute;left:0;right:0;bottom:0;z-index:8;background:#FFFFFF;border-radius:28px 28px 0 0;padding:10px 20px 20px;box-sizing:border-box;display:flex;flex-direction:column;gap:18px"><span style="align-self:center;width:44px;height:5px;border-radius:3px;background:#D1D5DB"></span><span style="font-size:22px;font-weight:900">Cómo funcionan los adicionales</span>'
  + paso('sell', 'Solo viajes a precio fijo', 'Los viajes con oferta no suman adicional.')
  + paso('place', 'Cuenta dónde recoges', 'Ganas el adicional de la zona donde sube el pasajero, no el de la zona donde lo dejas.')
  + paso('schedule', 'Cambian con la hora', 'Toca otra hora para ver qué zonas van a pagar más y organizarte.')
  + paso('account_balance_wallet', 'Van a tu billetera', 'Se suman al completar el viaje. No se pueden retirar: los usas en tu suscripción, comisiones y compras en Express.')
  + BT('adiNo', f'min-height:54px;border:none;border-radius:27px;background:{B};color:#FFFFFF;font-size:17px;font-weight:900', 'Entendido') + '</div>')
STEPS = [('x_map', '12. Zonas de lejos'), ('x_near', '12a. De cerca: cuadritos'), ('x_hour', '12b. Mirar otra hora'), ('x_zone', '12c. Tocar una zona'), ('x_heat', '12d. Cambiar al mapa de calor'), ('x_info', '12e. Cómo funcionan'), ('x_req', '12f. Llega un viaje a precio fijo con adicional'), ('x_trip', '12g. Viaje en curso'), ('x_pay', '12h. Cobrar el viaje'), ('x_win', '12i. Adicional ganado'), ('x_wal', '12j. Billetera')]
JS = r"""
    // ---- Adicionales ---- zonas: polígonos por esquinas de calles [cuadra i, cuadra j]; se rellenan con cuadritos de 50 m (HX px). Montos en Bs por franja
    const ZN = {
      norte: ['Zona Norte', [[-3, -11], [2, -11], [2, -8], [1, -8], [1, -5], [-2, -5], [-2, -7], [-3, -7]]],
      term: ['Terminal', [[3, -8], [7, -8], [7, -4], [6, -4], [6, -2], [3, -2], [3, -5], [2, -5], [2, -7], [3, -7]]],
      centro: ['Centro', [[-1, -3], [2, -3], [2, -1], [3, -1], [3, 1], [1, 1], [1, 2], [-1, 2], [-1, 0], [-2, 0], [-2, -2], [-1, -2]]],
      merc: ['Mercado', [[-8, -3], [-4, -3], [-4, -1], [-3, -1], [-3, 3], [-6, 3], [-6, 2], [-8, 2]]],
      hosp: ['Hospital', [[-8, -10], [-5, -10], [-5, -7], [-6, -7], [-6, -5], [-8, -5]]],
      uni: ['Universidad', [[3, 2], [6, 2], [6, 1], [8, 1], [8, 6], [4, 6], [4, 4], [3, 4]]] };
    const HR = [['7 a 9', '7:00 a 9:00', { uni: 3, merc: 2, centro: 1 }], ['12 a 14', '12:00 a 14:00', { merc: 3, centro: 2, uni: 1 }], ['17 a 19', '17:00 a 19:00', { centro: 2, term: 3, norte: 1, merc: 1 }], ['19 a 21', '19:00 a 21:00', { norte: 3, term: 2, centro: 1, hosp: 1 }], ['21 a 23', '21:00 a 23:00', { term: 3, centro: 2, hosp: 1 }]];
    const HX = 18, HW = HX * Math.sqrt(3), inP = (P, x, y) => { let r = false; for (let i = 0, j = P.length - 1; i < P.length; j = i++) { const [a, b] = P[i], [c, d] = P[j]; if ((b > y) !== (d > y) && x < (c - a) * (y - b) / (d - b) + a) r = !r; } return r; };
    // vértices en una malla entera (x en HW/2, y en HX/2), como en la app: los vecinos comparten lados exactos
    const VT = [[0, -2], [1, -1], [1, 1], [0, 2], [-1, 1], [-1, -1]], AR = [[1, -1], [1, 0], [0, 1], [-1, 1], [-1, 0], [0, -1]];
    const pt = (x, y) => (x * HW / 2).toFixed(1) + ' ' + (y * HX / 2).toFixed(1);
    const zone = (blocks, smooth) => {
      const P = blocks.map(([i, j]) => [(-70 + 120 * i) * .36, (-45 + 120 * j) * .36]), cs = [], has = new Set(), E = new Map(); let cells = '';
      for (let r = -20; r < 14; r++) for (let q = -30; q < 30; q++) { const x = HW * (q + r / 2), y = HX * 1.5 * r; if (!inP(P, x, y)) continue; cs.push([q, r, x, y]); has.add(q + ',' + r); }
      cs.forEach(([q, r]) => { const v = VT.map(([a, b]) => [2 * q + r + a, 3 * r + b]); cells += 'M' + v.map((p) => pt(p[0], p[1])).join('L') + 'Z'; v.forEach((a, i) => { const b = v[(i + 1) % 6], back = b + '>' + a; if (E.has(back)) E.delete(back); else E.set(a + '>' + b, [a, b]); }); });
      const next = new Map(); E.forEach(([a, b]) => next.set(String(a), [a, b]));
      let d = '';
      while (next.size) { const first = next.keys().next().value, loop = []; let at = first; while (next.has(at)) { const [a, b] = next.get(at); next.delete(at); loop.push(a); at = String(b); }
        const n = loop.length; d += 'M' + loop.map((p, i) => { const a = loop[(i + n - 1) % n], b = loop[(i + 1) % n]; return pt(p[0] + smooth * ((a[0] + b[0]) / 2 - p[0]) / 2, p[1] + smooth * ((a[1] + b[1]) / 2 - p[1]) / 2); }).join('L') + 'Z'; }
      // el monto va en el cuadrito más interior que no tape al conductor (que está en 0,0)
      const deep = new Map(); let edge = cs.filter(([q, r]) => !AR.every(([a, b]) => has.has((q + a) + ',' + (r + b)))).map(([q, r]) => q + ',' + r); edge.forEach((k) => deep.set(k, 0));
      while (edge.length) { const more = []; edge.forEach((k) => { const [q, r] = k.split(',').map(Number); AR.forEach(([a, b]) => { const w = (q + a) + ',' + (r + b); if (has.has(w) && !deep.has(w)) { deep.set(w, deep.get(k) + 1); more.push(w); } }); }); edge = more; }
      const mx = cs.reduce((a, c) => a + c[2], 0) / cs.length, my = cs.reduce((a, c) => a + c[3], 0) / cs.length;
      const spots = cs.slice().sort((a, b) => deep.get(b[0] + ',' + b[1]) - deep.get(a[0] + ',' + a[1]) || Math.hypot(a[2] - mx, a[3] - my) - Math.hypot(b[2] - mx, b[3] - my));
      return { n: cs.length, d, cells, spots }; };
    const hi_ = st.h == null ? 2 : st.h, slot = HR[hi_], bsOn = !!st.bs, adiMap = bsOn && !!st.adi && !st.job && !st.sv && !st.pg, here = slot[2].centro || 0, sel = st.hex && slot[2][st.hex] ? st.hex : null;
    const near = !!st.adiCerca, K = adiMap && !near ? .36 : 1;
    const segSt = (o) => 'min-height:40px;border:none;border-radius:20px;padding:0 15px;font-size:14px;font-weight:800;background:' + (o ? '#0B57D0' : 'transparent') + ';color:' + (o ? '#FFFFFF' : '#111827');
    Object.assign(v, { hasAdi: bsOn, adiMap, adiK: K, adiZoom: () => set({ adiCerca: !near }), adiZoomTx: near ? 'Simular: alejar el mapa' : 'Simular: acercar el mapa',
      zons: Object.entries(adiMap ? slot[2] : {}).map(([k, m]) => { const q = zone(ZN[k][1], near ? 0 : 1), on = sel === k; const c = q.spots.find((c) => Math.abs(c[2] * K) > 52 || Math.abs(c[3] * K) > 32) || q.spots[0];
        return { t: '+ Bs ' + m, on, d: q.d, cells: near ? q.cells : '', fill: ['', '#C3D7F8', '#6FA0F0', '#0B57D0'][m], line: on ? '#111827' : ['', '#6FA0F0', '#0B57D0', '#0B3E91'][m], lw: ((on ? 4 : near ? 2.5 : 1.5) / K).toFixed(2), a: ZN[k][0] + ', ' + q.n + ' cuadritos, adicional de Bs ' + m, go: () => set({ hex: on ? null : k }),
          st: 'position:absolute;left:' + (c[2] - 34).toFixed(1) + 'px;top:' + (c[3] - 22).toFixed(1) + 'px;width:68px;height:44px;border:none;background:transparent;padding:0;display:flex;align-items:center;justify-content:center;transform:rotate(' + (st.north ? 0 : 8) + 'deg) scale(' + (1 / K).toFixed(3) + ')',
          pill: 'height:30px;box-sizing:border-box;padding:0 9px;border-radius:15px;background:#FFFFFF;box-shadow:0 2px 6px rgba(17,24,39,.28);display:flex;align-items:center;white-space:nowrap;font-size:13.5px;font-weight:900;color:#0B2A5B' }; }),
      seeHeat: () => set({ adi: false, hex: null }), seeAdi: () => set({ adi: true }), heatOn: !st.adi, adiOn: !!st.adi, heatSt: segSt(!st.adi), adiSt: segSt(!!st.adi),
      adiT: sel ? ZN[sel][0] + ': + Bs ' + slot[2][sel] + ' por viaje' : hi_ === 2 ? (here ? 'Estás en + Bs ' + here + ' por viaje' : 'Aquí no hay adicional ahora') : 'Aquí pagará ' + (here ? '+ Bs ' + here + ' por viaje' : 'sin adicional'), adiS: (hi_ === 2 ? 'Ahora' : 'Hoy') + ', de ' + slot[1] + ' · Solo precio fijo',
      horas: HR.map((h, i) => ({ t: h[0], on: i === hi_, go: () => set({ h: i, hex: null }), st: 'flex:1;min-width:0;min-height:44px;border:none;border-radius:20px;padding:0;white-space:nowrap;font-size:13px;font-weight:800;background:' + (i === hi_ ? '#0B57D0' : 'transparent') + ';color:' + (i === hi_ ? '#FFFFFF' : '#111827') })),
      adiInfo: !!st.ai, adiHelp: () => set({ ai: true }), adiNo: () => set({ ai: false }) });
    if (bsOn) v.amount = st.hid ? '••••' : 'Bs 46';
    if (adiMap) { v.busy = false; v.quiet = false; }
    const adiCur = !bsOn ? null : st.pg === 'wal' ? 'x_wal' : st.job ? 'x_req' : st.sv ? (st.dl === 'pay' ? 'x_pay' : 'x_trip') : st.dl ? 'x_pay' : st.toast ? 'x_win' : st.ai ? 'x_info' : !st.adi ? 'x_heat' : sel ? 'x_zone' : hi_ !== 2 ? 'x_hour' : near ? 'x_near' : 'x_map';
    const X0 = { on: true, bs: true, adi: true, adiCerca: false }, XT = { ...X0, sv: 'ride', n: 1, jb: 'adi', fare: 5 };
    Object.assign(jumps, { x_map: X0, x_near: { ...X0, adiCerca: true }, x_hour: { ...X0, h: 3 }, x_zone: { ...X0, hex: 'term' }, x_heat: { ...X0, adi: false }, x_info: { ...X0, ai: true }, x_req: { ...X0, job: 'adi' }, x_trip: { ...XT, n: 3 }, x_pay: { ...XT, n: 3, dl: 'pay' }, x_win: { ...X0, toast: ['+ Bs 2 en tu billetera', 'Adicional de la zona Centro'] }, x_wal: { ...X0, pg: 'wal' } });
"""
