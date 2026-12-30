"""Genera proyecto/Prototipo.dc.html, la maqueta del conductor. Cada pantalla va en su archivo; aquí se arma el marco."""
import os, sys
here = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [here, os.path.join(here, '..', '..', 'flujo-pasajero', 'generador')]
import inicio, solicitudes, servicio, fuera, paginas, adicionales, llamada, modos, lejos
LLAMADA = llamada.steps(['4k. ', '4l. ', '4m. ', '4n. '])
B = '#0B57D0'
def lista(steps): return ''.join(f'<button type="button" onClick="{{{{jump_{k}}}}}" style="{{{{stepStyle_{k}}}}}">{l}</button>' for k, l in steps)
def ver(k, body, on='false'): return f'<sc-if value="{{{{is_{k}}}}}" hint-placeholder-val="{{{{{on}}}}}">{body}</sc-if>'
steps = ver('home', lista(inicio.STEPS), 'true') + ver('reqs', lista(solicitudes.STEPS + lejos.STEPS_D)) + ver('trip', ''.join(ver(k, lista(l), 'true' if k == 'ride' else 'false') for k, _, l in servicio.SV)) + ver('out', lista(fuera.STEPS + LLAMADA)) + ''.join(ver(k, lista(l)) for k, _, l in paginas.SECS) + ver('adi', lista(adicionales.STEPS)) + ver('modos', lista(modos.STEPS))
SVT = ver('trip', '<div style="display:flex;gap:4px;padding:4px;border-radius:16px;background:#E5E7EB">' + ''.join(f'<button type="button" onClick="{{{{svt_{k}}}}}" style="{{{{svtSt_{k}}}}}">{n}</button>' for k, n, _ in servicio.SV) + '</div>')
LETRA = '<sc-if value="{{hasBig}}" hint-placeholder-val="{{false}}"><div style="display:flex;align-items:center;gap:4px;padding:4px 4px 4px 14px;border-radius:14px;background:#E5E7EB;font-size:13px;font-weight:700"><span style="flex:1">Letra del teléfono</span><button type="button" onClick="{{big_n}}" style="{{bigSt_n}}">Normal</button><button type="button" onClick="{{big_g}}" style="{{bigSt_g}}">Muy grande</button></div></sc-if>'
TABS = [('home', '1. Inicio'), ('reqs', '2. Solicitudes'), ('trip', '3. Servicio'), ('out', '4. Fuera')] + [(k, t) for k, t, _ in paginas.SECS[:-1]] + [('adi', '12. Adicionales'), ('modos', '13. Ofertado y precio fijo'), ('boli', '14. Bolivia')]
SECS = '<div style="display:grid;grid-template-columns:repeat(5,auto);gap:3px;padding:4px;border-radius:16px;background:#E5E7EB">' + ''.join(f'<button type="button" onClick="{{{{sec_{k}}}}}" style="{{{{secSt_{k}}}}}">{t}</button>' for k, t in TABS) + '</div>'
def page(title, css, left, phone, js, ink):
    return '''<!doctype html>
<html lang="es">
<head>
<meta charset="utf-8">
<title>''' + title + '''</title>
<script src="./support.js"></script>
''' + ('<script>' + adicionales.SCRIPT + '</script>\n' if 'data-barrios' in phone else '') + '''</head>
<body>
<x-dc>
<helmet>
<link rel="preconnect" href="https://fonts.googleapis.com">
<link href="https://fonts.googleapis.com/css2?family=Inter:wght@400;500;600;700;800&amp;family=Roboto:wght@400;500;600;700;800;900&amp;display=swap" rel="stylesheet">
<link href="https://fonts.googleapis.com/icon?family=Material+Icons|Material+Icons+Outlined" rel="stylesheet">
<style>
body{margin:0}button{font-family:inherit}
.nosb{scrollbar-width:none}.nosb::-webkit-scrollbar{display:none}
.mi,.mio{font-family:'Material Icons';font-weight:normal;font-style:normal;line-height:1;letter-spacing:normal;text-transform:none;display:inline-block;white-space:nowrap;flex:none;font-feature-settings:'liga';-webkit-font-smoothing:antialiased}.mio{font-family:'Material Icons Outlined'}
''' + css + '''</style>
</helmet>
<div style="width:920px;height:900px;box-sizing:border-box;padding:28px 40px;display:flex;gap:44px;align-items:flex-start;background:#F1F3F6;font-family:Inter, system-ui, sans-serif;color:#111827">
<div style="width:396px;display:flex;flex-direction:column;gap:11px;padding-top:2px">
''' + left + '''</div>
<div style="width:390px;height:844px;box-sizing:content-box;border:10px solid #111827;border-radius:48px;overflow:hidden;position:relative;background:#FFFFFF;font-family:Roboto,sans-serif;color:''' + ink + ''';margin-top:-10px">''' + phone + '''</div>
</div>
</x-dc>
<script type="text/x-dc" data-dc-script data-props='{"$preview":{"width":920,"height":900}}'>
''' + js + '''
</script>
</body>
</html>
'''

def save(name, html):
    open(os.path.join(here, '..', 'proyecto', name), 'w').write(html)
    print('ok', name, len(html))

LEFT = '''<h1 style="margin:0;font-size:24px;line-height:1.2;font-weight:800">Conductor, pantalla por pantalla</h1>
''' + SECS + SVT + '''
<div style="background:#FFFFFF;border:1px solid #E5E7EB;border-radius:16px;padding:10px;display:flex;flex-direction:column;gap:3px;max-height:590px;overflow-y:auto">''' + steps + '''</div>''' + LETRA + '''
'''
JS = '''class Component extends DCLogic {
  constructor(props) { super(props); this.state = { sv: null, n: 0, val: '', err: '', star: 0, w: 300, job: null, ask: null, sec: null, sec1: null, req: 0, plus: 0 }; }
  // cuenta atrás real; en la maqueta vuelve a empezar en vez de cerrar la ventana, para poder mirarla
  componentDidMount() { this.tick = setInterval(() => { const s = this.state; if (s.toast && ++this.t2 > 4) { this.t2 = 0; this.setState({ toast: null }); } if (s.sv === 'ride' && s.n === 2 && s.w > 0) this.setState({ w: s.w - 1 }); if (!s.job) return; const f = s.wait ? 30 : ['fixed', 'coupon', 'gratis', 'wallet', 'parcelfix', 'parcelshop', 'market', 'nologo', 'super'].includes(s.job) ? 15 : 30, n = s.sec == null ? f : s.sec; this.setState({ sec: n <= 1 ? f : n - 1 }); }, 1000); this.t2 = 0;
    // la barra inferior se oculta al bajar y vuelve al subir, igual que en la app del pasajero
    this.navSc = (e) => { const t = e.target; if (!t.dataset || !t.dataset.pg) return; const y = Math.max(0, Math.min(t.scrollTop, t.scrollHeight - t.clientHeight)), d = y - (t.navY || 0); if (!d || (y > 0 && Math.abs(d) < 6)) return; t.navY = y; if ((d > 0) !== !!this.navHid) { this.navHid = d > 0; this.setState({ navT: Date.now() }); } };
    document.addEventListener('scroll', this.navSc, true); this.zMount(); }
  // mide la tarjeta cada vez que cambia (letra, aviso, botones) para que el mapa se acomode al espacio libre
  fitCard() { const c = document.querySelector('[data-card]'), m = document.querySelector('[data-mid]'), h = c ? c.offsetHeight : 0, more = !!m && m.scrollHeight - m.clientHeight > 3; if (Math.abs(h - (this.state.cardH || 0)) > 1 || more !== !!this.state.more) this.setState({ cardH: h, more }); }
  componentDidUpdate() { this.fitCard(); this.zUpdate(); if (this.state.dw) { const md = this.state.dw === 'md', q = document.querySelector('[data-pg]'); this.setState({ dw: false }); if (q) setTimeout(() => { const r = md && [...q.querySelectorAll('button')].find((b) => b.textContent.includes('Qué viajes recibo')); q.scrollTop = r ? q.scrollTop + r.getBoundingClientRect().top - q.getBoundingClientRect().top - 220 : 760; }, 60); } }
  componentWillUnmount() { this.zUnmount(); clearInterval(this.tick); clearInterval(this.callI); document.removeEventListener('scroll', this.navSc, true); }
''' + inicio.ZCLASS + '''  renderVals() {
    if (this.navPg !== this.state.pg) { this.navPg = this.state.pg; this.navHid = false; const q = document.querySelector('[data-pg]'); if (q) { q.scrollTop = 0; q.navY = 0; } }
    const st = this.state, set = (p) => this.setState(p), v = {};
''' + inicio.JS + solicitudes.JS + servicio.JS + fuera.JS + paginas.JS + adicionales.JS + modos.JS + '''
    const callPeer = 'Camila R.';
''' + llamada.JS + '''    base.call = null; base.tripStart = false;
''' + lejos.JS_D + '''    // la llamada sale encima del viaje en curso
    for (const k of Object.keys(callJumps)) jumps[k] = { ...jumps.ride_go, ...callJumps[k] };
    const ljFix = st.lj === 'fix1' ? 'fix1' : st.far === 'trip' && st.dl === 'cancel' ? 'fix2' : st.sh === 'bl' && st.bl === 'lej' ? 'fix3' : st.sh === 'bl' && st.bl === 'lejn' ? 'fix4' : null;
    const cur = (ljFix ? 'lj_' + ljFix : st.lj ? 'lj_' + st.lj : null) || mdCur || callCur || adiCur || pgCur || outCur || svCur || (st.dn && st.toast ? st.dn + '_done' : null) || (st.list ? (st.req ? 'list' : 'empty') : st.wait ? (st.job === 'quote' ? 'qwait' : 'wait') : job ? (st.job === 'offer2' ? 'offer' : st.ask != null && st.job === 'offer' ? 'counter' : st.job === 'quote' && st.od ? 'qtype' : st.job) : homeCur);
    const secNow = ljFix ? 'reqs' : st.md ? 'modos' : callCur ? 'out' : adiCur ? 'adi' : pgSec || (outCur ? 'out' : svCur || (st.dn && st.toast) ? 'trip' : cur === homeCur ? 'home' : 'reqs'), sec1 = secNow === 'home' && st.sec1 ? st.sec1 : secNow, first = { home: {}, reqs: jumps.list, trip: jumps.ride_go, out: jumps.o_bub, hist: jumps.hi, earn: jumps.ea, wal: jumps.wa, prof: jumps.pr, work: jumps.pr_veh, menup: jumps.me_ret, warn: jumps.w_docs, boli: jumps.pr_bid, adi: jumps.x_map, modos: jumps.md_a };
    v.hasBig = sec1 !== 'home'; if (st.dn && st.toast) for (const k of ['ride', 'parcel', 'food', 'market']) v['is_' + k] = k === st.dn;
    for (const k of ['home', 'reqs', 'trip', 'out', 'hist', 'earn', 'wal', 'prof', 'work', 'menup', 'warn', 'adi', 'modos', 'boli']) { const o = sec1 === k; v['is_' + k] = o; v['sec_' + k] = () => set({ ...base, ...first[k] }); v['secSt_' + k] = (k === 'modos' ? 'grid-column:span 2;' : '') + 'min-height:38px;border:none;border-radius:12px;padding:0 1px;font-size:11.5px;font-weight:800;cursor:pointer;background:' + (o ? '#0B57D0' : 'transparent') + ';color:' + (o ? '#FFFFFF' : '#111827'); }

    for (const k of Object.keys(jumps)) {
      const on = cur === k;
      v['jump_' + k] = () => set({ ...base, ...jumps[k] });
      v['stepStyle_' + k] = 'min-height:' + (sec1 === 'reqs' ? 25 : sec1 === 'prof' ? 30 : 31) + 'px;border:none;border-radius:10px;text-align:left;padding:0 12px;font-size:14px;cursor:pointer;font-weight:' + (on ? '800' : '500') + ';color:' + (on ? '#0B57D0' : '#111827') + ';background:' + (on ? '#E6EEFC' : 'transparent');
    }
    return v;
  }
}'''
if __name__ == '__main__':
    save('Prototipo.dc.html', page('Prototipo del conductor', inicio.CSS + fuera.CSS + paginas.CSS + adicionales.CSS, LEFT, inicio.HTML + solicitudes.HTML + servicio.HTML + fuera.HTML + paginas.HTML + llamada.HTML + lejos.HTML + lejos.HTML_D, JS, '#111827'))
