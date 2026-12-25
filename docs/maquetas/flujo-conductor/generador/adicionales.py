"""Pantalla 12 del conductor: adicionales por zona y hora («panal»). APROBADA por el propietario y aplicada en la app (2026-12-24).

El mapa del Inicio cambia de «Calor» a «Adicionales». La ciudad se reparte en zonas grandes pegadas, cada una un polígono de lados rectos que sigue calles: todos pagan el mismo extra por viaje recogido ahí (propietario, 2026-12-25).
De lejos solo los polígonos; al acercar aparece dentro un panal de abeja pequeño, recortado por el borde de la zona (un patrón, no miles de piezas).
El mapa se acerca y se aleja de verdad (pellizco, rueda, botones + y −) y se arrastra: ver CLASS, al final.
La app y el panel todavía usan cuadritos de 50 m como borde y para decidir el pago: falta pasarlos a polígono.
Se dibuja en bolivianos (Trinidad). Usa las mismas piezas de inicio.py, solicitudes.py, servicio.py y paginas.py.
"""
from pedidos import B, I, IF, FOR, BT, SIM
INK, MUT, SOFT = '#111827', '#4B5563', '#E6EEFC'
SH = 'box-shadow:0 3px 12px rgba(17,24,39,.18);'
# Cada zona: relleno translúcido, el panal (dos tamaños que se funden) y un borde limpio. Va sobre las calles y debajo del conductor.
# Los patrones del panal (#zhA y #zhB) los crea zPaint(); las líneas miden siempre lo mismo en pantalla (--iz = 1 / acercamiento)
PANAL = IF('adiMap', FOR('zons', 'z', '<svg width="2" height="2" viewBox="0 0 2 2" style="position:absolute;left:0;top:0;overflow:visible"><path d="{{z.d}}" fill="{{z.fill}}" fill-opacity="{{z.fo}}" style="cursor:pointer" onClick="{{z.go}}"></path><path class="zha" d="{{z.d}}" fill="url(#zhA)" style="pointer-events:none"></path><path class="zhb" d="{{z.d}}" fill="url(#zhB)" style="pointer-events:none"></path><path class="{{z.cl}}" d="{{z.d}}" fill="none" stroke="{{z.line}}" style="pointer-events:none"></path></svg>' + BT('z.go', '{{z.st}}', '<span style="{{z.pill}}">{{z.t}}</span>', 'aria-label="{{z.a}}" aria-pressed="{{z.on}}"'), 7))
# Acercar y alejar: botones pequeños sobre el mapa (también con el teclado)
def _z(h, t, label, x=''): return BT(h, f'width:44px;height:44px;border:none;background:transparent;padding:0;display:flex;align-items:center;justify-content:center;{x}', I(t, 24, INK), f'aria-label="{label}"')
ZOOM = IF('zOn', f'<div role="group" aria-label="Acercar o alejar el mapa" style="align-self:center;display:flex;flex-direction:column;border-radius:22px;background:#FFFFFF;{SH}">' + _z('zIn', 'add', 'Acercar el mapa', 'border-bottom:1px solid #E5E7EB;border-radius:22px 22px 0 0') + _z('zOut', 'remove', 'Alejar el mapa', 'border-radius:0 0 22px 22px') + '</div>')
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
STEPS = [('x_map', '12. Zonas de lejos'), ('x_near', '12a. De cerca: panal'), ('x_hour', '12b. Mirar otra hora'), ('x_zone', '12c. Tocar una zona'), ('x_heat', '12d. Cambiar al mapa de calor'), ('x_info', '12e. Cómo funcionan'), ('x_req', '12f. Llega un viaje a precio fijo con adicional'), ('x_trip', '12g. Viaje en curso'), ('x_pay', '12h. Cobrar el viaje'), ('x_win', '12i. Adicional ganado'), ('x_wal', '12j. Billetera')]
JS = r"""
    // ---- Adicionales ---- zonas: polígonos por esquinas de calles [cuadra i, cuadra j]; las vecinas comparten el mismo borde. Montos en Bs por franja
    // bordes compartidos (cada tramo una sola vez, así dos zonas vecinas calzan exacto)
    const ZN = (() => { const A = [-10, -16], B = [-3, -18], C = [4, -17], D = [11, -15], E = [-12, -8], F = [-3, -9], G = [3, -7], H = [12, -8], I = [-11, 3], J = [-4, 1], K_ = [3, 2], L = [11, 1];
    const AB = [A, [-3, -16], B], BC = [B, [4, -18], C], CD = [C, [7, -17], [7, -15], D], AE = [A, [-10, -11], [-12, -11], E], BF = [B, F], CG = [C, [4, -12], [3, -12], G], DH = [D, [11, -11], [12, -11], H],
      EF = [E, [-7, -8], [-7, -9], F], FG = [F, [0, -9], [0, -7], G], GH = [G, [8, -7], [8, -8], H], EI = [E, [-12, -2], [-11, -2], I], FJ = [F, [-3, -4], [-4, -4], J], GK = [G, K_], HL = [H, [12, -3], [11, -3], L],
      IJ = [I, [-7, 3], [-7, 1], J], JK = [J, [-4, 2], K_], KL = [K_, [8, 2], [8, 1], L], SUR = [L, [11, 5], [9, 5], [9, 9], [2, 9], [2, 8], [-8, 8], [-8, 7], [-11, 7], I];
    const rev = (t) => [...t].reverse(), ring = (...t) => t.flatMap((x) => x.slice(0, -1));
      return { hosp: ['Hospital', ring(AB, BF, rev(EF), rev(AE))], norte: ['Zona Norte', ring(BC, CG, rev(FG), rev(BF))], term: ['Terminal', ring(CD, DH, rev(GH), rev(CG))],
      merc: ['Mercado', ring(EF, FJ, rev(IJ), rev(EI))], centro: ['Centro', ring(FG, GK, rev(JK), rev(FJ))], uni: ['Universidad', ring(GH, HL, rev(KL), rev(GK))], sur: ['Zona Sur', ring(IJ, JK, KL, SUR)] }; })();
    const HR = [['7 a 9', '7:00 a 9:00', { uni: 3, merc: 2, hosp: 2, centro: 1, norte: 1, term: 1, sur: 1 }], ['12 a 14', '12:00 a 14:00', { merc: 3, centro: 2, term: 2, uni: 1, hosp: 1, norte: 1, sur: 1 }],
      ['17 a 19', '17:00 a 19:00', { centro: 2, term: 3, uni: 2, norte: 1, merc: 1, hosp: 1, sur: 1 }], ['19 a 21', '19:00 a 21:00', { norte: 3, term: 2, merc: 2, centro: 1, hosp: 1, uni: 1, sur: 1 }], ['21 a 23', '21:00 a 23:00', { term: 3, centro: 2, hosp: 1, norte: 1, merc: 1, uni: 1, sur: 1 }]];
    const ZMIN = .32, inP = (P, x, y) => { let r = false; for (let i = 0, j = P.length - 1; i < P.length; j = i++) { const [a, b] = P[i], [c, d] = P[j]; if ((b > y) !== (d > y) && x < (c - a) * (y - b) / (d - b) + a) r = !r; } return r; };
    const far = (P, x, y) => Math.min(...P.map(([a, b], i) => { const [c, d] = P[(i + 1) % P.length], u = c - a, w = d - b, t = Math.max(0, Math.min(1, ((x - a) * u + (y - b) * w) / (u * u + w * w || 1))); return Math.hypot(x - a - t * u, y - b - t * w); }));
    const zone = (blocks) => {
      const P = blocks.map(([i, j]) => [(-70 + 120 * i) * .36, (-45 + 120 * j) * .36]);
      // área en km² (1 px del mapa de cerca = 1/.36 m)
      const km2 = Math.abs(P.reduce((t, [a, b], i) => { const [c, d] = P[(i + 1) % P.length]; return t + a * d - c * b; }, 0)) / 2 / (.36 * .36) / 1e6;
      // el monto va en el punto más interior que no tape al conductor (que está en 0,0), medido con el mapa lo más lejos posible: así no salta al acercar
      const xs = P.map((p) => p[0]), ys = P.map((p) => p[1]), spots = [];
      for (let y = Math.min(...ys) + 8; y < Math.max(...ys); y += 16) for (let x = Math.min(...xs) + 8; x < Math.max(...xs); x += 16) if (inP(P, x, y)) spots.push([x, y, far(P, x, y)]);
      spots.sort((a, b) => b[2] - a[2]);
      const c = spots.find(([x, y]) => Math.abs(x * ZMIN) > 52 || Math.abs(y * ZMIN) > 32) || spots[0];
      return { d: 'M' + P.map((p) => p[0].toFixed(1) + ' ' + p[1].toFixed(1)).join('L') + 'Z', c, km2: km2.toFixed(1).replace('.', ',') }; };
    const hi_ = st.h == null ? 2 : st.h, slot = HR[hi_], bsOn = !!st.bs, adiMap = bsOn && !!st.adi && !st.job && !st.sv && !st.pg, here = slot[2].centro || 0, sel = st.hex && slot[2][st.hex] ? st.hex : null;
    const near = !!st.zgo && st.zgo.z >= 1, zOn = bsOn && !st.job && !st.sv && !st.pg;
    const segSt = (o) => 'min-height:40px;border:none;border-radius:20px;padding:0 15px;font-size:14px;font-weight:800;background:' + (o ? '#0B57D0' : 'transparent') + ';color:' + (o ? '#FFFFFF' : '#111827');
    Object.assign(v, { hasAdi: bsOn, adiMap, zOn, zmap: zOn ? '1' : '0', zta: zOn ? 'none' : 'auto', zIn: () => this.zStep(1.5), zOut: () => this.zStep(1 / 1.5),
      zons: Object.entries(adiMap ? slot[2] : {}).map(([k, m]) => { const q = zone(ZN[k][1]), on = sel === k, c = q.c;
        return { t: '+ Bs ' + m, on, d: q.d, fill: ['', '#A9C6F6', '#6A9BEF', '#2F6FE0'][m], fo: ['', .34, .4, .46][m], line: on ? '#0B1F4D' : '#1D5FD6', cl: on ? 'zl zs' : 'zl', a: ZN[k][0] + ', ' + q.km2 + ' km², adicional de Bs ' + m, go: () => set({ hex: on ? null : k }),
          st: 'position:absolute;left:' + (c[0] - 34).toFixed(1) + 'px;top:' + (c[1] - 22).toFixed(1) + 'px;width:68px;height:44px;border:none;background:transparent;padding:0;display:flex;align-items:center;justify-content:center;transform:rotate(' + (st.north ? 0 : 8) + 'deg) scale(var(--iz,1))',
          pill: 'height:30px;box-sizing:border-box;padding:0 9px;border-radius:15px;background:#FFFFFF;box-shadow:0 2px 6px rgba(17,24,39,.28);display:flex;align-items:center;white-space:nowrap;font-size:13.5px;font-weight:900;color:#0B2A5B' }; }),
      seeHeat: () => set({ adi: false, hex: null }), seeAdi: () => set({ adi: true }), heatOn: !st.adi, adiOn: !!st.adi, heatSt: segSt(!st.adi), adiSt: segSt(!!st.adi),
      adiT: sel ? ZN[sel][0] + ': + Bs ' + slot[2][sel] + ' por viaje' : hi_ === 2 ? (here ? 'Estás en + Bs ' + here + ' por viaje' : 'Aquí no hay adicional ahora') : 'Aquí pagará ' + (here ? '+ Bs ' + here + ' por viaje' : 'sin adicional'), adiS: (hi_ === 2 ? 'Ahora' : 'Hoy') + ', de ' + slot[1] + ' · Solo precio fijo',
      horas: HR.map((h, i) => ({ t: h[0], on: i === hi_, go: () => set({ h: i, hex: null }), st: 'flex:1;min-width:0;min-height:44px;border:none;border-radius:20px;padding:0;white-space:nowrap;font-size:13px;font-weight:800;background:' + (i === hi_ ? '#0B57D0' : 'transparent') + ';color:' + (i === hi_ ? '#FFFFFF' : '#111827') })),
      adiInfo: !!st.ai, adiHelp: () => set({ ai: true }), adiNo: () => set({ ai: false }) });
    if (bsOn) v.amount = st.hid ? '••••' : 'Bs 46';
    if (adiMap) { v.busy = false; v.quiet = false; }
    const adiCur = !bsOn ? null : st.pg === 'wal' ? 'x_wal' : st.job ? 'x_req' : st.sv ? (st.dl === 'pay' ? 'x_pay' : 'x_trip') : st.dl ? 'x_pay' : st.toast ? 'x_win' : st.ai ? 'x_info' : !st.adi ? 'x_heat' : sel ? 'x_zone' : hi_ !== 2 ? 'x_hour' : near ? 'x_near' : 'x_map';
    // cada paso lleva el mapa a su acercamiento (zgo), con una animación suave
    const X0 = { on: true, bs: true, adi: true, zgo: { z: .36 } }, XT = { ...X0, sv: 'ride', n: 1, jb: 'adi', fare: 5 };
    Object.assign(jumps, { x_map: X0, x_near: { ...X0, zgo: { z: 1 } }, x_hour: { ...X0, h: 3 }, x_zone: { ...X0, hex: 'term' }, x_heat: { ...X0, adi: false, zgo: { z: 1 } }, x_info: { ...X0, ai: true }, x_req: { ...X0, job: 'adi' }, x_trip: { ...XT, n: 3 }, x_pay: { ...XT, n: 3, dl: 'pay' }, x_win: { ...X0, toast: ['+ Bs 2 en tu billetera', 'Adicional de la zona Centro'] }, x_wal: { ...X0, pg: 'wal' } });
"""

# Las líneas y los nombres de calle conservan su tamaño en pantalla: --iz = 1 / acercamiento, --zd = cuánto se ven los cuadritos (0 a 1)
CSS = ('[data-zw] .zst{font-size:calc(9px * var(--iz,1))}[data-zw] .zst .zr{stroke-width:calc(4.32px * var(--iz,1))}[data-zw] .zst .za{stroke-width:calc(5.83px * var(--iz,1))}'
  '[data-zw][data-n="0"] .zst text:not(.l0),[data-zw][data-n="1"] .zst text:not(.l1){display:none}'
  '.zha{fill-opacity:var(--ha,0)}.zhb{fill-opacity:var(--hb,0)}.zl{stroke-width:calc(1.5px * var(--iz,1));stroke-linejoin:round}.zl.zs{stroke-width:calc(4px * var(--iz,1))}'
  '[data-zmap="1"]{user-select:none;-webkit-user-select:none;cursor:grab}[data-zmap="1"] img{-webkit-user-drag:none}'
  '.pass,.pass .pass{pointer-events:none}.pass>:not(.pass),.pass>:not(.pass) *{pointer-events:auto}')

# Acercamiento: límites. 1 = cuadras de cerca; .36 = la vista de entrada de los adicionales
ZMIN, ZMAX = .32, 3
# Métodos de la clase. Los gestos no vuelven a dibujar la pantalla: solo mueven el mapa (translate y scale) una vez por cuadro.
# Aquí las llaves van normales. __X0__… es el borde del dibujo de calles (lo pone inicio.py)
CLASS = r"""
  zEl() { return document.querySelector('[data-zmap="1"]'); }
  // medidas en los píxeles propios del teléfono, aunque la maqueta esté achicada
  zGeom(m) { const r = m.getBoundingClientRect(), W = m.offsetWidth, H = m.offsetHeight; return { r, W, H, s: r.width / W || 1, cx: W / 2, cy: 392, a: (this.state.north ? 0 : -8) * Math.PI / 180 }; }
  zPoint(e, g) { return [(e.clientX - g.r.left) / g.s, (e.clientY - g.r.top) / g.s]; }
  // dentro de los límites: nunca se ve fuera del dibujo
  zClamp(c, g) { const z = Math.min(__ZMAX__, Math.max(__ZMIN__, c.z)), co = Math.cos(g.a), si = Math.sin(g.a), back = (x, y) => [x * co + y * si, -x * si + y * co];
    const u = [[0, 0], [g.W, 0], [0, g.H], [g.W, g.H]].map(([x, y]) => back(x - g.cx, y - g.cy)), lim = (v, lo, hi) => lo > hi ? (lo + hi) / 2 : Math.min(hi, Math.max(lo, v));
    let [x, y] = back(c.x, c.y);
    x = lim(x, Math.max(...u.map((p) => p[0])) - z * __X1__, Math.min(...u.map((p) => p[0])) - z * __X0__);
    y = lim(y, Math.max(...u.map((p) => p[1])) - z * __Y1__, Math.min(...u.map((p) => p[1])) - z * __Y0__);
    return { z, x: x * co - y * si, y: x * si + y * co }; }
  // El panal: un patrón de hexágonos de 24 px de ancho (en el mapa de cerca) y otro de la mitad. En pantalla cada celda queda
  // entre unos 10 y 22 px: al pasar de ahí se funde con la de la mitad. S = ancho en pantalla de la celda grande
  zHex(z) { let svg = document.getElementById('zhex');
    if (!svg) { const NS = 'http://www.w3.org/2000/svg', el = (n, a, p) => { const e = document.createElementNS(NS, n); for (const k in a) e.setAttribute(k, a[k]); p.appendChild(e); return e; };
      svg = el('svg', { id: 'zhex', width: 0, height: 0, 'aria-hidden': 'true', style: 'position:absolute' }, document.body);
      const w = 24, r = w / Math.sqrt(3);
      for (const id of ['zhA', 'zhB']) el('path', { d: `M0 ${r / 2}L${w / 2} 0L${w} ${r / 2}V${1.5 * r}L${w / 2} ${2 * r}L0 ${1.5 * r}V${r / 2}M${w / 2} ${2 * r}V${3 * r}`, fill: 'none', stroke: '#FFFFFF', 'stroke-opacity': .75 }, el('pattern', { id, width: w, height: 3 * r, patternUnits: 'userSpaceOnUse' }, svg)); }
    const S = 24 * z, L = Math.log2(S / 11), n = Math.max(0, Math.floor(L)), f = L < 0 ? 0 : Math.min(1, Math.max(0, (L - n - .7) / .3)), A = Math.min(1, Math.max(0, (S - 10) / 6));
    ['zhA', 'zhB'].forEach((id, i) => { const k = n + i, pat = document.getElementById(id), sc = 'scale(' + Math.pow(2, -k) + ')';
      if (pat.getAttribute('patternTransform') !== sc) pat.setAttribute('patternTransform', sc); pat.firstChild.setAttribute('stroke-width', (Math.pow(2, k) / z).toFixed(3)); });
    return [A * (1 - f), A * f]; }
  zPaint() { const m = this.zEl();
    for (const w of document.querySelectorAll('[data-zw]')) if (!m || !m.contains(w)) { w.style.scale = ''; w.style.removeProperty('--iz'); w.style.removeProperty('--ha'); w.style.removeProperty('--hb'); w.removeAttribute('data-n'); w.closest('[data-zpan]').style.translate = ''; }
    if (!m) return;
    const g = this.zGeom(m), c = this.cam = this.zClamp(this.cam || { z: this.state.adi ? .36 : 1, x: 0, y: 0 }, g), w = m.querySelector('[data-zw]');
    m.querySelector('[data-zpan]').style.translate = c.x.toFixed(2) + 'px ' + c.y.toFixed(2) + 'px';
    w.style.scale = c.z.toFixed(4); w.style.setProperty('--iz', (1 / c.z).toFixed(4)); const [ha, hb] = this.zHex(c.z); w.style.setProperty('--ha', ha.toFixed(3)); w.style.setProperty('--hb', hb.toFixed(3)); w.setAttribute('data-n', c.z < .55 ? 0 : c.z < .9 ? 1 : 2); }
  zSet(c) { const m = this.zEl(); if (!m) return; this.cam = this.zClamp(c, this.zGeom(m)); if (!this.zRaf) this.zRaf = requestAnimationFrame(() => { this.zRaf = 0; this.zPaint(); }); }
  // acercar f veces dejando quieto el punto p (dedos o cursor); from: desde dónde; q: a dónde se fue ese punto
  zAt(from, f, p, g, q = p) { const z = Math.min(__ZMAX__, Math.max(__ZMIN__, from.z * f)), k = z / from.z; return { z, x: q[0] - g.cx - k * (p[0] - g.cx - from.x), y: q[1] - g.cy - k * (p[1] - g.cy - from.y) }; }
  zStop() { cancelAnimationFrame(this.zAn); this.zAn = 0; this.zTo = null; }
  zGo(to) { const m = this.zEl(); if (!m) return; this.zStop(); const g = this.zGeom(m), from = this.cam || to, end = this.zClamp(to, g);
    if (!this.cam || matchMedia('(prefers-reduced-motion: reduce)').matches) { this.cam = end; this.zPaint(); return; }
    this.zTo = end; const t0 = performance.now(), step = (now) => { const t = Math.min(1, Math.max(0, (now - t0) / 320)), e = 1 - Math.pow(1 - t, 3);
      this.cam = this.zClamp({ z: from.z * Math.pow(end.z / from.z, e), x: from.x + (end.x - from.x) * e, y: from.y + (end.y - from.y) * e }, g); this.zPaint();
      if (t < 1) this.zAn = requestAnimationFrame(step); else { this.zAn = 0; this.zTo = null; } };
    this.zAn = requestAnimationFrame(step); }
  zStep(f) { const m = this.zEl(); if (!m) return; const g = this.zGeom(m), from = this.zTo || this.cam; this.zGo(this.zAt(from, f, [g.cx, g.cy], g)); }
  zMount() { const P = this.zP = new Map(), mid = () => { const [a, b] = [...P.values()]; return { p: [(a[0] + b[0]) / 2, (a[1] + b[1]) / 2], d: Math.hypot(a[0] - b[0], a[1] - b[1]) || 1 }; };
    const rebase = () => { this.zB = P.size > 1 ? { cam: this.cam, ...mid() } : P.size ? { cam: this.cam, p: [...P.values()][0] } : null; };
    const down = (e) => { if (e.isPrimary) { P.clear(); this.zDragT = null; } const m = e.target.closest && e.target.closest('[data-zmap="1"]'); if (!m || e.button > 0 || P.size > 1) return; this.zStop(); this.zPaint(); P.set(e.pointerId, this.zPoint(e, this.zGeom(m))); if (P.size === 1) this.zMoved = false; else this.zMoved = true; rebase(); };
    const move = (e) => { if (!P.has(e.pointerId)) return; const m = this.zEl(); if (!m) return; const g = this.zGeom(m); P.set(e.pointerId, this.zPoint(e, g)); const b = this.zB;
      if (P.size > 1) { const n = mid(); this.zSet(this.zAt(b.cam, n.d / b.d, b.p, g, n.p)); return; }
      const p = P.get(e.pointerId), dx = p[0] - b.p[0], dy = p[1] - b.p[1]; if (!this.zMoved) { if (Math.hypot(dx, dy) < 6) return; this.zMoved = true; }
      this.zSet({ z: b.cam.z, x: b.cam.x + dx, y: b.cam.y + dy }); };
    const up = (e) => { if (!P.delete(e.pointerId)) return; if (this.zMoved) this.zDragT = performance.now(); rebase(); };
    const wheel = (e) => { const m = e.target.closest && e.target.closest('[data-zmap="1"]'); if (!m) return; e.preventDefault(); this.zStop(); const g = this.zGeom(m), dy = e.deltaY * (e.deltaMode === 1 ? 16 : e.deltaMode === 2 ? g.H : 1);
      this.zSet(this.zAt(this.cam, Math.exp(-Math.max(-300, Math.min(300, dy)) * (e.ctrlKey ? .01 : .0016)), this.zPoint(e, g), g)); };
    // después de arrastrar no se toca la zona; «Mi ubicación» vuelve a la vista de entrada
    const click = (e) => { if (e.target.closest('[data-zmap="1"]')) { if (performance.now() - (this.zDragT || -1e9) < 350) { e.stopPropagation(); e.preventDefault(); } return; }
      if (e.target.closest('button[aria-label="Mi ubicación"]') && this.zEl()) this.zGo({ z: this.state.adi ? .36 : 1, x: 0, y: 0 }); };
    // Safari: que el pellizco sobre el mapa no agrande la página
    const gest = (e) => { if (e.target.closest && e.target.closest('[data-zmap="1"]')) e.preventDefault(); };
    this.zL = [['pointerdown', down], ['pointermove', move], ['pointerup', up], ['pointercancel', up], ['wheel', wheel, { passive: false }], ['click', click, true], ['gesturestart', gest, { passive: false }], ['gesturechange', gest, { passive: false }]];
    for (const [n, f, o] of this.zL) document.addEventListener(n, f, o);
    this.zPaint(); }
  zUpdate() { const go = this.state.zgo; if (go && go !== this.zSeen && this.zEl()) { this.zSeen = go; this.zGo({ z: go.z, x: 0, y: 0 }); } else this.zPaint(); }
  zUnmount() { this.zStop(); cancelAnimationFrame(this.zRaf); for (const [n, f, o] of this.zL || []) document.removeEventListener(n, f, o); const h = document.getElementById('zhex'); if (h) h.remove(); }
"""
