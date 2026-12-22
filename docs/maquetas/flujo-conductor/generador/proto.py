"""Genera proyecto/Prototipo.dc.html, la maqueta del conductor. Cada pantalla va en su archivo; aquí se arma el marco."""
import os, sys
here = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [here, os.path.join(here, '..', '..', 'flujo-pasajero', 'generador')]
import inicio
B = '#0B57D0'
steps = ''.join(f'<button type="button" onClick="{{{{jump_{k}}}}}" style="{{{{stepStyle_{k}}}}}">{l}</button>' for k, l in inicio.STEPS)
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
<p style="margin:0;font-size:14px;line-height:1.5;color:#4B5563">Pantalla 1: Inicio, tal como está hoy en la app. Toca el teléfono o salta a cada estado desde la lista.</p></div>
<div style="background:#FFFFFF;border:1px solid #E5E7EB;border-radius:16px;padding:14px;display:flex;flex-direction:column;gap:6px">''' + steps + '''</div>
'''
JS = '''class Component extends DCLogic {
  constructor(props) { super(props); this.state = { on: false, pend: false, req: 0, heat: false, sum: false, menu: false, rate: false, plus: 0, rain: false, hid: false }; }
  renderVals() {
    const st = this.state, set = (p) => this.setState(p), v = {};
''' + inicio.JS + '''
    for (const k of Object.keys(jumps)) {
      const on = cur === k;
      v['jump_' + k] = () => set({ ...base, ...jumps[k] });
      v['stepStyle_' + k] = 'min-height:36px;border:none;border-radius:10px;text-align:left;padding:0 12px;font-size:14px;cursor:pointer;font-weight:' + (on ? '800' : '500') + ';color:' + (on ? '#0B57D0' : '#111827') + ';background:' + (on ? '#E6EEFC' : 'transparent');
    }
    return v;
  }
}'''
if __name__ == '__main__':
    save('Prototipo.dc.html', page('Prototipo del conductor', '', LEFT, inicio.HTML, JS, '#101828'))
