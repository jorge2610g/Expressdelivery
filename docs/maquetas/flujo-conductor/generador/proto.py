"""Genera proyecto/Prototipo.dc.html, la maqueta del conductor. Cada pantalla va en su archivo; aquí se arma el marco."""
import os, sys
here = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [here, os.path.join(here, '..', '..', 'flujo-pasajero', 'generador')]
import inicio, solicitudes
B = '#0B57D0'
def lista(steps): return ''.join(f'<button type="button" onClick="{{{{jump_{k}}}}}" style="{{{{stepStyle_{k}}}}}">{l}</button>' for k, l in steps)
steps = f'<sc-if value="{{{{is_home}}}}" hint-placeholder-val="{{{{true}}}}">{lista(inicio.STEPS)}</sc-if><sc-if value="{{{{is_reqs}}}}" hint-placeholder-val="{{{{false}}}}">{lista(solicitudes.STEPS)}</sc-if>'
LETRA = '<sc-if value="{{is_reqs}}" hint-placeholder-val="{{false}}"><div style="display:flex;align-items:center;gap:4px;padding:4px 4px 4px 14px;border-radius:14px;background:#E5E7EB;font-size:13px;font-weight:700"><span style="flex:1">Letra del teléfono</span><button type="button" onClick="{{big_n}}" style="{{bigSt_n}}">Normal</button><button type="button" onClick="{{big_g}}" style="{{bigSt_g}}">Muy grande</button></div></sc-if>'
SECS = '<div style="display:flex;gap:4px;padding:4px;border-radius:16px;background:#E5E7EB"><button type="button" onClick="{{sec_home}}" style="{{secSt_home}}">1. Inicio</button><button type="button" onClick="{{sec_reqs}}" style="{{secSt_reqs}}">2. Solicitudes</button></div>'
def page(title, css, left, phone, js, ink):
    return '''<!doctype html>
<html lang="es">
<head>
<meta charset="utf-8">
<title>''' + title + '''</title>
<script src="./support.js"></script>
</head>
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
<div style="width:396px;display:flex;flex-direction:column;gap:16px;padding-top:6px">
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

LEFT = '''<div style="display:flex;flex-direction:column;gap:8px"><h1 style="margin:0;font-size:28px;line-height:1.15;font-weight:800">Conductor, pantalla por pantalla</h1>
<p style="margin:0;font-size:14px;line-height:1.5;color:#4B5563">Elige una pantalla, toca el teléfono o salta a cada estado desde la lista.</p></div>
''' + SECS + '''
<div style="background:#FFFFFF;border:1px solid #E5E7EB;border-radius:16px;padding:10px;display:flex;flex-direction:column;gap:3px">''' + steps + '''</div>''' + LETRA + '''
'''
JS = '''class Component extends DCLogic {
  constructor(props) { super(props); this.state = { job: null, ask: null, wait: false, list: false, manual: false, toast: false, sec: null, sec1: null, on: false, pend: false, req: 0, quiet: false, sum: false, menu: false, rate: false, plus: 0, rain: false, hid: false }; }
  // cuenta atrás real; en la maqueta vuelve a empezar en vez de cerrar la ventana, para poder mirarla
  componentDidMount() { this.tick = setInterval(() => { const s = this.state; if (!s.job) { if (s.toast && ++this.t2 > 4) { this.t2 = 0; this.setState({ toast: false }); } return; } const f = s.wait ? 30 : ['fixed', 'coupon', 'gratis', 'wallet', 'parcelfix', 'market', 'super'].includes(s.job) ? 15 : 30, n = s.sec == null ? f : s.sec; this.setState({ sec: n <= 1 ? f : n - 1 }); }, 1000); this.t2 = 0; }
  // mide la tarjeta cada vez que cambia (letra, aviso, botones) para que el mapa se acomode al espacio libre
  fitCard() { const c = document.querySelector('[data-card]'), m = document.querySelector('[data-mid]'), h = c ? c.offsetHeight : 0, more = !!m && m.scrollHeight - m.clientHeight > 3; if (Math.abs(h - (this.state.cardH || 0)) > 1 || more !== !!this.state.more) this.setState({ cardH: h, more }); }
  componentDidUpdate() { this.fitCard(); }
  componentWillUnmount() { clearInterval(this.tick); }
  renderVals() {
    const st = this.state, set = (p) => this.setState(p), v = {};
''' + inicio.JS + solicitudes.JS + '''
    for (const k of Object.keys(jumps)) {
      const on = cur === k;
      v['jump_' + k] = () => set({ ...base, ...jumps[k] });
      v['stepStyle_' + k] = 'min-height:31px;border:none;border-radius:10px;text-align:left;padding:0 12px;font-size:14px;cursor:pointer;font-weight:' + (on ? '800' : '500') + ';color:' + (on ? '#0B57D0' : '#111827') + ';background:' + (on ? '#E6EEFC' : 'transparent');
    }
    return v;
  }
}'''
if __name__ == '__main__':
    save('Prototipo.dc.html', page('Prototipo del conductor', inicio.CSS, LEFT, inicio.HTML + solicitudes.HTML, JS, '#111827'))
