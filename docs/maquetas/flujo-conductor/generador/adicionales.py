"""Pantalla 12 del conductor: calor y adicionales en un solo mapa.

Aprobado por el propietario (2026-12-25): el modelo 1, en claro y en oscuro (sigue el tema de la app; el botón
«Claro / Oscuro» de la maqueta cambia mapa y pantalla, y abre en claro). Barrios con su forma real, mancha azul donde piden,
panal pequeño de cerca y el monto solo donde hay adicional. Cuenta solo en precio fijo cuando el conductor elige cómo trabaja (pantalla 13).
El mapa vive en barrios/ (JS sobre el mapa base real de Mapbox, con los 11 barrios de Iquique en pesos) y ocupa todo el teléfono; se
acerca, se aleja, se arrastra, se toca un barrio y «▶ Ver cómo funciona» muestra cómo se enciende y se apaga.
«Ver cómo funciona» es una explicación de la maqueta: la app nunca le muestra al conductor cantidades de pasajeros.
Los pasos 12f a 12j (solicitud, viaje, cobro, ganado y billetera) usan las pantallas de siempre.
"""
from pedidos import IF
from barrios import CSS, script

BARRIOS = IF('adiMap', '<div class="barrios" data-barrios="{{paso}}"></div>')
SCRIPT = script()
STEPS = [('x_map', '12. Calor y adicionales'), ('x_near', '12a. De cerca: panal'), ('x_hour', '12b. Mirar otra hora'), ('x_zone', '12c. Tocar un barrio'), ('x_demo', '12d. Ver cómo funciona'), ('x_none', '12e. Sin adicional donde estás'), ('x_info', '12f. Cómo funcionan'), ('x_req', '12g. Llega un viaje con adicional'), ('x_trip', '12h. Viaje en curso'), ('x_pay', '12i. Cobrar el viaje'), ('x_win', '12j. Adicional ganado'), ('x_wal', '12k. Billetera')]
JS = r"""
    // ---- Adicionales ---- un solo mapa; cada paso lo deja en su estado
    const bsOn = !!st.bs, adiMap = bsOn && !st.job && !st.sv && !st.pg && !st.dl && !st.toast;
    Object.assign(v, { adiMap, paso: st.np || 'map' });
    if (bsOn) v.amount = st.hid ? '••••' : 'Bs 46';
    if (adiMap) { v.busy = false; v.quiet = false; }
    const adiCur = !bsOn ? null : st.pg === 'wal' ? 'x_wal' : st.job ? 'x_req' : st.sv ? (st.dl === 'pay' ? 'x_pay' : 'x_trip') : st.dl ? 'x_pay' : st.toast ? 'x_win' : 'x_' + (st.np || 'map');
    const X0 = { on: true, bs: true, np: 'map' }, XT = { ...X0, sv: 'ride', n: 1, jb: 'adi', fare: 5 };
    Object.assign(jumps, { x_map: X0, x_near: { ...X0, np: 'near' }, x_hour: { ...X0, np: 'hour' }, x_zone: { ...X0, np: 'zone' }, x_demo: { ...X0, np: 'demo' }, x_none: { ...X0, np: 'sin' }, x_info: { ...X0, np: 'info' }, x_req: { ...X0, job: 'adi' }, x_trip: { ...XT, n: 3 }, x_pay: { ...XT, n: 3, dl: 'pay' }, x_win: { ...X0, toast: ['+ Bs 2 en tu billetera', 'Adicional de la zona Centro'] }, x_wal: { ...X0, pg: 'wal' } });
    if (v.paso === 'sin') v.paso = 'sin';
"""
JS = JS.replace("    if (v.paso === 'sin') v.paso = 'sin';\n", '')

# Métodos de la clase: montan y quitan el mapa cuando aparece o desaparece su hueco, y le pasan el paso elegido
CLASS = r"""
  zMount() { this.zUpdate(); }
  zUpdate() { const el = document.querySelector('[data-barrios]');
    if (this.nEl && this.nEl !== el) { this.nMapa.quitar(); this.nEl = this.nMapa = null; this.nPaso = null; }
    if (!el) return;
    if (!this.nEl) { this.nEl = el; this.nMapa = window.ExpressBarrios(el); this.nPaso = null; }
    const p = el.getAttribute('data-barrios'), k = p + '|' + (this.state.nk || 0);
    if (p && k !== this.nPaso) { this.nPaso = k; this.nMapa.paso(p === 'x_none' ? 'sin' : p); } }
  zUnmount() { if (this.nMapa) this.nMapa.quitar(); this.nEl = this.nMapa = null; }
"""
