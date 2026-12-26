"""«Cerca de ti» y «Fija tu destino»: el mismo mapa vivo, con los mismos conductores.

Los conductores y la persona tienen una posición en metros y avanzan una vez por segundo: ellos por la calle, la persona por la vereda.
El mapa sigue a la persona; si lo arrastran, se queda quieto y el punto azul sigue moviéndose dentro de él. El número y los
minutos NO están escritos a mano: salen de esas posiciones. En la app el mapa es Mapbox y las posiciones vienen de
nearby_online_driver_markers; aquí se simulan (y van unas 3 veces más rápido, para que se note).
proto.py inserta CSS, CARD, BIG y JS. Aquí las llaves van normales, sin doblar.
"""
from pedidos import B, I, IF, FOR, BT, SIM
from cuenta import img

BX, BY, OX, OY, ROT = 120, 120, -70, -45, -8   # cuadras de 120 m; la persona está dentro de una cuadra
CSS = '''.nbv,.nbw{position:absolute;left:0;top:0;width:0;height:0;transition:transform 1s linear}.nbi{position:absolute;background-size:contain;background-repeat:no-repeat;background-position:center;transition:transform .25s}
.nbi.m{width:22px;height:34px;left:-11px;top:-17px;background-image:url(''' + img('map_moto') + ''')}.nbi.a{width:24px;height:38px;left:-12px;top:-19px;background-image:url(''' + img('map_auto') + ''')}
@keyframes nbP{0%{transform:scale(.4);opacity:.55}100%{transform:scale(2.6);opacity:0}}.nbp{position:absolute;left:-26px;top:-26px;width:52px;height:52px;border-radius:26px;background:rgba(11,87,208,.35);animation:nbP 1.8s ease-out infinite}
@keyframes nbL{50%{opacity:.25}}.nbl{width:8px;height:8px;border-radius:4px;background:#16A34A;animation:nbL 1.6s ease-in-out infinite}
@media (prefers-reduced-motion:reduce){.nbv,.nbw,.nbi{transition:none}.nbp,.nbl{animation:none}}'''
HN = ['Riquelme', 'Zegers', 'Orella', 'O’Higgins', 'Bulnes', 'Tarapacá', 'Thompson', 'Serrano', 'San Martín', 'Bolívar', 'Sotomayor']
VN = ['Baquedano', 'Obispo Labbé', 'Ramírez', 'Vivar', 'Barros Arana', 'Amunátegui', 'Juan Martínez', '18 de Septiembre', 'Arturo Fernández']

def streets(k, nx, ny, names):
    """Calles a escala k (px por metro). nx, ny: cuadras hacia cada lado."""
    x0, x1, y0, y1 = [(o + s * n * b) * k for o, b, n, s in ((OX, BX, nx + .5, -1), (OX, BX, nx + .5, 1), (OY, BY, ny + .5, -1), (OY, BY, ny + .5, 1))]
    w = max(3.5, 12 * k); r = []
    vs = [(OX + BX * i) * k for i in range(-nx, nx + 1)]; hs = [(OY + BY * j) * k for j in range(-ny, ny + 1)]
    r.append(f'<path d="{"".join(f"M{x:g} {y0:g}V{y1:g}" for x in vs)}{"".join(f"M{x0:g} {y:g}H{x1:g}" for y in hs)}" stroke="#FFFFFF" stroke-width="{w:g}" fill="none"></path>')
    r.append(f'<path d="M{vs[nx+3]:g} {y0:g}V{y1:g}M{x0:g} {hs[ny+2]:g}H{x1:g}" stroke="#F6D58E" stroke-width="{w*1.35:g}" fill="none"></path>')
    b = BX * k; g = w / 2 + 1
    r.append(f'<path d="M{vs[nx-2]+g:g} {hs[ny]+g:g}h{b-2*g:g}v{b-2*g:g}h{-(b-2*g):g}zM{vs[nx+1]+g:g} {hs[ny-2]+g:g}h{b-2*g:g}v{b-2*g:g}h{-(b-2*g):g}z" fill="#CDE8D3"></path>')
    fs = 7.5 if k < .5 else 10
    if names:
        for j in range(-ny, ny + 1):
            for i in range(-nx + 1, nx, 3): r.append(f'<text x="{(OX+BX*(i+.5))*k:g}" y="{hs[j+ny]+fs*.36:g}" text-anchor="middle">{HN[j % len(HN)]}</text>')
        for i in range(-nx, nx + 1):
            for j in range(-ny + 1, ny, 3): r.append(f'<text transform="translate({vs[i+nx]+fs*.36:g} {(OY+BY*(j+.5))*k:g}) rotate(-90)" text-anchor="middle">{VN[i % len(VN)]}</text>')
    return f'<svg width="2" height="2" viewBox="0 0 2 2" style="position:absolute;left:0;top:0;overflow:visible" font-size="{fs}" font-family="Roboto,sans-serif" fill="#4B5563">{"".join(r)}</svg>'

VEH = lambda l: FOR(l, 'c', '<div class="nbv" style="{{c.at}}"><div class="{{c.cls}}" style="{{c.turn}}"></div></div>', 6)
ME = lambda s: f'<div style="position:absolute;left:-{s//2}px;top:-{s//2}px;width:{s}px;height:{s}px;border-radius:50%;box-sizing:border-box;background:{B};border:3px solid #FFFFFF;box-shadow:0 0 0 6px rgba(11,87,208,.18)"></div>'
TURN = lambda x: f'<div style="position:absolute;left:0;top:0;width:0;height:0;transform:rotate({ROT}deg)">{x}</div>'
CARD = ('<div style="display:flex;align-items:center;justify-content:space-between;min-height:30px"><p style="margin:0;font-size:18px;font-weight:800">Cerca de ti</p>' + BT('nbSim', SIM + 'min-height:30px;padding:0 9px;font-size:11px;', '{{nbSimTx}}') + '</div>'
  + BT('nbOpen', 'touch-action:pan-y;user-select:none;position:relative;display:block;width:100%;height:178px;border:none;padding:0;border-radius:16px;overflow:hidden;background:#E3E7EC;text-align:left;color:#111827',
    '<span aria-hidden="true" style="position:absolute;left:50%;top:44%;display:block;width:0;height:0">' + TURN('<div class="nbw" style="{{nbWMini}}">' + streets(.27, 9, 7, False) + IF('nbShow', VEH('nbMini'), 'true') + '</div>') + IF('nbWait', '<span class="nbp"></span>') + IF('nbGps', ME(18), 'true') + '</span>'
    + IF('nbLive', '<span style="position:absolute;right:10px;top:10px;height:24px;padding:0 9px;border-radius:12px;background:#FFFFFF;box-shadow:0 1px 5px rgba(17,24,39,.16);display:flex;align-items:center;gap:6px;font-size:11px;font-weight:700"><span class="nbl"></span>En vivo</span>', 'true')
    + f'<span role="status" style="position:absolute;left:10px;bottom:10px;max-width:calc(100% - 20px);box-sizing:border-box;min-height:36px;padding:5px 13px;border-radius:18px;background:#FFFFFF;box-shadow:0 2px 8px rgba(17,24,39,.16);display:flex;align-items:center;gap:7px;font-size:13px;font-weight:700"><span class="mi" style="font-size:18px;color:{B}">{{{{nbIc}}}}</span>{{{{nbTx}}}}</span>', 'aria-label="{{nbAria}}" onPointerDown="{{nbDown}}"'))
BIG = '<div aria-hidden="true" style="position:absolute;inset:0;background:#E3E7EC;overflow:hidden"><div style="{{mapPan}}"><div style="position:absolute;left:50%;top:304px;width:0;height:0">' + TURN('<div class="nbw" style="{{nbWBig}}">' + streets(.62, 13, 14, True) + IF('nbShow', VEH('nbBig'), 'true') + IF('nbGps', '<div class="nbv" data-me="1" style="{{nbMe}}">' + ME(18) + '</div>', 'true') + '</div>') + '</div></div></div>'
PILL = f'<div role="status" style="position:absolute;left:70px;right:12px;top:20px;z-index:3;display:flex;justify-content:center;pointer-events:none"><span style="min-height:36px;padding:5px 13px;border-radius:18px;background:#FFFFFF;box-shadow:0 2px 8px rgba(17,24,39,.16);display:flex;align-items:center;gap:6px;font-size:12.5px;white-space:nowrap;font-weight:700;color:#111827;font-family:Roboto,sans-serif"><span class="mi" style="font-size:18px;color:{B}">{{{{nbIc}}}}</span>{{{{nbTx}}}}</span></div>'

# ---- Inicio sin cobertura (o sin servicios activos) ----
# El mismo mapa de «Cerca de ti», solo con tu punto, y la tarjeta. Sin conductores.
_BOTON = 'width:100%;box-sizing:border-box;border-radius:25px;font-family:inherit;font-size:15px;cursor:pointer;display:flex;align-items:center;justify-content:center;gap:10px;'
_PRINCIPAL = _BOTON + f'min-height:50px;border:none;background:{B};color:#FFFFFF;font-weight:800'
_GIRO = '<span aria-hidden="true" style="width:16px;height:16px;box-sizing:border-box;border-radius:50%;border:2px solid #D1D5DB;border-top-color:' + B + ';animation:hspin .8s linear infinite"></span>'
OUT = IF('ncOn', '<div style="padding:14px 18px 0;display:flex;flex-direction:column;gap:10px">'
  + '<div aria-hidden="true" style="flex:none;position:relative;height:178px;border-radius:16px;overflow:hidden;background:#E3E7EC"><span style="position:absolute;left:50%;top:50%;display:block;width:0;height:0">' + TURN('<div class="nbw" style="{{nbWMini}}">' + streets(.27, 9, 7, False) + '</div>') + ME(18) + '</span></div>'
  + '<div style="border:1px solid #E5E7EB;border-radius:16px;padding:16px;display:flex;flex-direction:column"><p style="margin:0;font-size:18px;font-weight:800">{{ncTitle}}</p><p style="margin:6px 0 14px;font-size:14px;color:#4B5563">Express todavía no tiene servicio donde estás.</p>'
  + BT('ncChoose', _PRINCIPAL, 'Elegir otra ubicación')
  + BT('ncRefresh', _BOTON + 'min-height:48px;margin-top:8px;border:1px solid #D1D5DB;background:#FFFFFF;color:#111827;font-weight:700', IF('ncBusy', _GIRO) + 'Actualizar')
  + '</div></div>', 'false')
SHEET = IF('ncSheet', BT('ncClose', 'position:absolute;inset:0;z-index:8;width:100%;border:none;padding:0;background:rgba(17,24,39,0.35)', '', 'aria-label="Cerrar"')
  + '<div role="dialog" aria-label="{{ncTitle}}" style="position:absolute;left:0;right:0;bottom:0;z-index:9;background:#FFFFFF;border-radius:28px 28px 0 0;padding:14px 20px 16px;display:flex;flex-direction:column;font-family:Roboto,sans-serif;color:#111827">'
  + '<span style="width:44px;height:5px;border-radius:3px;background:#D1D5DB;align-self:center"></span><p style="margin:18px 0 0;font-size:20px;font-weight:800">{{ncTitle}}</p><p style="margin:6px 0 16px;font-size:14px;color:#4B5563">Express todavía no tiene servicio donde estás.</p>'
  + BT('ncChoose', _PRINCIPAL, 'Elegir otra ubicación')
  + BT('ncClose', _BOTON + f'min-height:46px;margin-top:4px;border:none;background:transparent;color:{B};font-weight:700', 'Entendido')
  + '</div>')

# métodos de la clase: reloj y movimiento
CLASS = r"""
  nbStart(n) { const r = [[-3, -1, 0], [2, -2, 1], [1, 1, 2], [-2, 2, 3], [4, 0, 2], [-4, 1, 0], [3, 2, 3], [0, -3, 1]];
    return r.slice(0, n).map(([i, j, d], k) => ({ id: k, x: -70 + 120 * i, y: -45 + 120 * j, d, a: d * 90, s: 16 + (k % 3) * 4, seed: k * 7 + 3, k: 'moto' })); }
  // d: 0 derecha, 1 abajo, 2 izquierda, 3 arriba. Solo dobla en las esquinas y no sale del barrio
  nbMove(c) { const D = [[1, 0], [0, 1], [-1, 0], [0, -1]]; let { x, y, d, a, seed } = c, left = c.s;
    while (left > 0) { const h = d % 2 === 0, o = h ? -70 : -45, p = ((h ? x : y) - o) / 120, up = d < 2, next = up ? Math.floor(p + 1e-6) + 1 : Math.ceil(p - 1e-6) - 1, to = Math.abs(next - p) * 120, go = Math.min(left, to);
      x += D[d][0] * go; y += D[d][1] * go; left -= go;
      if (to - go < 1e-6) { if (h) x = o + 120 * next; else y = o + 120 * next; seed = (seed * 31 + 17) % 9973; const i = Math.round((x + 70) / 120), j = Math.round((y + 45) / 120), ok = (e) => Math.abs(i + D[e][0]) <= 5 && Math.abs(j + D[e][1]) <= 3; const t = [0, 0, 1, 3][seed % 4], e = [(d + t) % 4, (d + 1) % 4, (d + 3) % 4, d].find(ok); a += e === d ? 0 : (e - d + 4) % 4 === 1 ? 90 : -90; d = e; left = 0; } }
    return { ...c, x, y, d, a, seed }; }
  // la persona camina por la vereda dando la vuelta a unas cuadras; n: metros caminados
  nbWalk(n) { const X0 = -58, X1 = 278, Y0 = -33, Y1 = 183, w = X1 - X0, h = Y1 - Y0; let q = (58 + n) % (2 * (w + h));
    if (q < w) return { x: X0 + q, y: Y0 }; q -= w; if (q < h) return { x: X1, y: Y0 + q }; q -= h; if (q < w) return { x: X1 - q, y: Y1 }; return { x: X0, y: Y1 - (q - w) }; }
  nbTick() { const s = this.state; if (s.plan || s.sched || !['home', 'map'].includes(s.screen) || this.drag) return;
    const t = (s.nbT || 0) + 1; let l = (s.nbL || this.nbStart(6)).map((c) => this.nbMove(c));
    // de vez en cuando uno se conecta o se desconecta
    if (!s.nbS && t % 14 === 0) l = l.length > 5 ? l.slice(0, -1) : [...l, { ...this.nbStart(8)[7], id: t }];
    const n = (s.nbN || 0) + (s.nbS === 3 ? 0 : 5), p = this.nbWalk(n);
    this.setState({ nbT: t, nbL: l, nbN: n, ...(s.pinMoved && s.screen === 'map' ? {} : { nbA: p }) }); }
"""
JS = r"""
    // ---- Cerca de ti: conductores en vivo ----
    const nbP = this.nbWalk(st.nbN || 0), nbA = st.nbA || nbP, nbAt = (p, k, s) => 'transform: translate(' + (s * p.x * k).toFixed(1) + 'px, ' + (s * p.y * k).toFixed(1) + 'px)';
    const nbS = st.nbS || 0, nbWait = (st.nbT || 0) < 2, nbV = st.lnV || 0, nbAll = (st.nbL || this.nbStart(6)).slice(0, nbS === 1 ? 1 : nbS >= 2 ? 0 : 99).map((c, i) => ({ ...c, car: nbV === 2 || nbV === 1 && i % 2 === 1 }));
    // minutos: distancia por las calles a 22 km/h, igual que courierEtaMinutes; nunca menos de 1
    const nbMin = (c) => Math.max(1, Math.ceil((Math.abs(c.x - nbP.x) + Math.abs(c.y - nbP.y)) / (22000 / 3600) / 60)), nbNear = nbAll.length ? Math.min(...nbAll.map(nbMin)) : 0, nbW = nbV === 0 ? ['moto', 'motos'] : nbV === 2 ? ['auto', 'autos'] : ['conductor', 'conductores'];
    const nbPut = (k) => (c) => ({ at: 'transform: translate(' + (c.x * k).toFixed(1) + 'px, ' + (c.y * k).toFixed(1) + 'px)', cls: 'nbi ' + (c.car ? 'a' : 'm'), turn: 'transform: rotate(' + (c.a + 90) + 'deg)' });
    Object.assign(v, { nbWait: nbWait && nbS !== 3, nbShow: !nbWait, nbGps: nbS !== 3, nbLive: nbS < 3 && !nbWait, nbWMini: nbAt(nbP, .27, -1), nbWBig: nbAt(nbA, .62, -1), nbMe: nbAt(nbP, .62, 1), centerMe: () => set({ pinMoved: false, mx: 0, my: 0, nbA: nbP }), nbMini: nbAll.map(nbPut(.27)), nbBig: nbAll.map(nbPut(.62)),
      nbIc: nbS === 3 ? 'location_off' : nbWait ? 'radar' : nbAll.length ? nbV === 2 ? 'directions_car' : 'two_wheeler' : 'schedule',
      nbTx: nbS === 3 ? 'Activa tu ubicación para ver quién está cerca' : nbWait ? 'Buscando conductores cerca…' : !nbAll.length ? 'Ahora no hay conductores cerca' : nbAll.length + ' ' + nbW[nbAll.length > 1 ? 1 : 0] + ' cerca · ' + (nbAll.length > 1 ? (nbV === 0 ? 'la más cercana' : 'el más cercano') + ' a ' : 'a ') + nbNear + ' min',
      nbSim: () => set({ nbS: (nbS + 1) % 4, nbT: 0, nbL: this.nbStart(6) }), nbSimTx: ['Simular: en vivo ›', 'Simular: solo 1 ›', 'Simular: nadie cerca ›', 'Simular: sin ubicación ›'][nbS] });
    // el mapa de la tarjeta no se arrastra: solo sigue a la persona. Deslizar encima no hace nada; un toque abre «Fija tu destino»
    v.nbDown = (e) => { this.nbD = { x: e.clientX, y: e.clientY }; };
    v.nbOpen = (e) => { const d = this.nbD; this.nbD = null; if (d && e && e.detail && Math.abs(e.clientX - d.x) + Math.abs(e.clientY - d.y) > 8) return; v.openPlan(); };
    v.nbAria = 'Cerca de ti: ' + v.nbTx + '. Abrir el mapa para fijar tu destino';
    // ---- Inicio sin cobertura (6) o sin servicios activos (7): buscar o tocar un lugar solo avisa ----
    const ncOn = st.homeSet === 6 || st.homeSet === 7, ncNo = () => set({ ncSheet: true });
    Object.assign(v, { ncOn, ncHay: !ncOn, ncTitle: st.homeSet === 7 ? 'Aún no hay servicios aquí' : 'Aún no llegamos a esta zona', ncSheet: ncOn && !!st.ncSheet, ncBusy: !!st.ncBusy,
      ncClose: () => set({ ncSheet: false }), ncChoose: () => set({ homeSet: 0, ncSheet: false }),
      ncRefresh: () => { set({ ncBusy: true }); clearTimeout(this.ncT); this.ncT = setTimeout(() => set({ ncBusy: false }), 1500); } });
    if (ncOn) Object.assign(v, { openPlan: ncNo, pickCasa: ncNo, pickTrabajo: ncNo, pickZofri: ncNo });
"""
