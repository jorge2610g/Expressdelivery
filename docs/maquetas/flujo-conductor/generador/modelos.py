"""Prediseños A, B y C del Inicio del conductor. Genera proyecto/Inicio-modelos.dc.html. Usa el marco de proto.py."""
import os, sys, base64
here = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [here, os.path.join(here, '..', '..', 'flujo-pasajero', 'generador')]
from pedidos import B, I, IF, BT
from cerca import streets, TURN
from inicio import ME
import proto

INK, MUT, SOFT, LINE = '#111827', '#4B5563', '#E6EEFC', '#E5E7EB'
K = .36   # px por metro
SH = 'box-shadow:0 3px 12px rgba(17,24,39,.18);'
def rnd(h, icon, label, x=''): return BT(h, f'width:48px;height:48px;flex:none;border-radius:24px;border:none;background:#FFFFFF;padding:0;display:flex;align-items:center;justify-content:center;{SH}{x}', I(icon, 24, INK), f'aria-label="{label}"')

# ---- Mapa de calor: solo colores, sin números, etiquetas ni botones ----
def heat(n): return 'data:image/webp;base64,' + base64.b64encode(open(os.path.join(here, 'img', n + '.webp'), 'rb').read()).decode()
def glow(n): return f'<img alt="" class="zp" src="{heat(n)}" style="position:absolute;left:-320px;top:-500px;width:640px;height:1000px;max-width:none">'
MAP = f'<div aria-hidden="true" style="position:absolute;inset:0;background:#E3E7EC;overflow:hidden"><div style="{{{{center}}}}">' + TURN(streets(K, 9, 12, True).replace('font-size="7.5"', 'font-size="9"') + IF('busy', glow('calor'), 'true') + IF('quiet', glow('calor_suave'))) + ME + '</div></div>'

def tab(icon, label, on=False):
    return BT('noop', f'flex:1;min-width:0;border:none;border-radius:30px;background:{SOFT if on else "transparent"};padding:0;display:flex;flex-direction:column;align-items:center;justify-content:center;gap:3px;color:{B if on else MUT}', f'<span class="{"mi" if on else "mio"}" style="font-size:23px">{icon}</span><span style="font-size:11.5px;font-weight:{800 if on else 600}">{label}</span>')
NAV = f'<nav aria-label="Barra inferior" style="position:absolute;left:12px;right:12px;bottom:16px;height:72px;box-sizing:border-box;background:#FFFFFF;border-radius:36px;box-shadow:0 6px 18px rgba(0,0,0,.15);padding:6px;display:flex;gap:2px;z-index:5">' + tab('dashboard', 'Inicio', True) + tab('history', 'Historial') + tab('bar_chart', 'Ganancias') + tab('account_balance_wallet', 'Billetera') + tab('person_outline', 'Perfil') + '</nav>'

GO = BT('toggle', f'width:100%;height:56px;border:none;border-radius:28px;background:{B};color:#FFFFFF;font-size:17px;font-weight:800;display:flex;align-items:center;justify-content:center;gap:9px;box-shadow:0 6px 16px rgba(11,87,208,.35)', I('power_settings_new', 22, '#FFFFFF') + 'Ponerme en línea')
LIVE = BT('toggle', '{{stPill}}', '<span style="{{stDot}}"></span>{{stTx}}')
EARN = BT('noop', f'height:48px;border:none;border-radius:24px;background:#FFFFFF;padding:0 16px;display:flex;align-items:center;gap:7px;white-space:nowrap;color:{INK};{SH}', f'<span style="font-size:18px;font-weight:900">$ 18.400</span><span style="font-size:13px;color:{MUT}">hoy</span>{I("keyboard_arrow_down", 20, MUT)}', 'aria-label="Ganancia de hoy, 18.400 pesos"')
REQ = lambda x: BT('noop', f'width:100%;min-height:60px;border:none;border-radius:30px;background:#FFFFFF;padding:8px 14px 8px 10px;display:flex;align-items:center;gap:12px;text-align:left;color:{INK};{x}', f'<span style="width:42px;height:42px;flex:none;border-radius:21px;background:{SOFT};display:flex;align-items:center;justify-content:center">{I("radar", 24, B)}</span><span style="flex:1;min-width:0;display:flex;flex-direction:column;gap:2px"><span style="font-size:16px;font-weight:900">Buscando viajes</span><span style="font-size:13px;line-height:1.3;color:{MUT}">Ver solicitudes activas</span></span>{I("chevron_right", 24, MUT)}')
SCALE = f'<div style="display:flex;align-items:center;gap:9px;font-size:13px;font-weight:700;color:{MUT}"><span>Menos viajes</span><span aria-hidden="true" style="flex:1;height:8px;border-radius:4px;background:linear-gradient(90deg,#34C759,#FAD61E,#FB8516,#E52823)"></span><span>Más viajes</span></div>'

# ---- A: mapa completo ----
A = IF('isA', f'''<div style="position:absolute;left:12px;right:12px;top:26px;display:flex;align-items:center;justify-content:space-between;z-index:3">{rnd('noop', 'menu', 'Menú')}{EARN}{LIVE}</div>
<div style="position:absolute;left:12px;right:12px;bottom:100px;z-index:3;display:flex;flex-direction:column;gap:12px"><div style="display:flex;justify-content:flex-end">{rnd('noop', 'my_location', 'Mi ubicación')}</div>
{IF('off', GO, 'true')}
{IF('on', REQ(SH))}
</div>''', 'true')

# ---- B: barra arriba y escala de colores ----
BB = IF('isB', f'''<div style="position:absolute;left:12px;right:12px;top:26px;height:60px;box-sizing:border-box;border-radius:30px;background:#FFFFFF;{SH}padding:0 8px 0 6px;display:flex;align-items:center;gap:4px;z-index:3">{BT('noop', 'width:48px;height:48px;border:none;background:transparent;padding:0;display:flex;align-items:center;justify-content:center', I('menu', 24, INK), 'aria-label="Menú"')}<span style="flex:1;display:flex;flex-direction:column;gap:1px"><span style="font-size:18px;font-weight:900;line-height:1.1">$ 18.400</span><span style="font-size:12px;color:{MUT}">Ganancia de hoy</span></span>{LIVE}</div>
<div style="position:absolute;left:12px;right:12px;bottom:100px;z-index:3;display:flex;flex-direction:column;gap:12px"><div style="display:flex;justify-content:flex-end">{rnd('noop', 'my_location', 'Mi ubicación')}</div>
<div style="background:#FFFFFF;border-radius:28px;{SH}padding:14px 12px 12px;display:flex;flex-direction:column;gap:12px"><div style="padding:0 6px">{SCALE}</div>{IF('off', GO, 'true')}{IF('on', REQ('background:#F1F3F6;'))}</div></div>''')

# ---- C: panel que sube ----
def num(v, t): return f'<span style="flex:1;display:flex;flex-direction:column;align-items:center;gap:2px"><span style="font-size:20px;font-weight:900;white-space:nowrap">{v}</span><span style="font-size:12.5px;color:{MUT}">{t}</span></span>'
SW = BT('toggle', 'width:64px;height:44px;border:none;background:transparent;padding:0;display:flex;align-items:center', '<span style="{{swBox}}"><span style="{{swDot}}"></span></span>', 'role="switch" aria-checked="{{on}}" aria-label="En línea"')
C = IF('isC', f'''<div style="position:absolute;left:12px;top:26px;z-index:3">{rnd('noop', 'menu', 'Menú')}</div><div style="position:absolute;right:12px;top:26px;z-index:3">{rnd('noop', 'my_location', 'Mi ubicación')}</div>
<div style="position:absolute;left:0;right:0;bottom:0;z-index:3;background:#FFFFFF;border-radius:28px 28px 0 0;box-shadow:0 -5px 24px rgba(0,0,0,.14);padding:0 16px 102px">{BT('drag', 'width:100%;height:28px;border:none;background:transparent;padding:0;display:flex;align-items:center;justify-content:center', '<span style="width:44px;height:5px;border-radius:3px;background:#D1D5DB"></span>', 'aria-label="Subir o bajar el panel"')}
<div style="display:flex;align-items:center;gap:10px"><span style="flex:1;display:flex;flex-direction:column;gap:2px"><span style="font-size:20px;font-weight:900">{{{{panT}}}}</span><span style="font-size:13.5px;line-height:1.35;color:{MUT}">{{{{panS}}}}</span></span>{SW}</div>
<div style="margin-top:12px;padding:12px 6px;border-radius:18px;background:#F1F3F6;display:flex">{num('$ 18.400', 'Hoy')}{num('6', 'Viajes')}{num('2', 'Entregas')}</div>
{IF('open', '<div style="margin-top:14px;display:flex;flex-direction:column;gap:14px">' + SCALE + IF('on', REQ('background:#F1F3F6;')) + '</div>', 'true')}
</div>''')

CSS = '@keyframes zP{50%{opacity:.7}}.zp{animation:zP 2.2s ease-in-out infinite}@media (prefers-reduced-motion:reduce){.zp{animation:none}}'
MODELS = [('A', 'Modelo A · Mapa completo', 'El mapa ocupa todo; los colores muestran dónde hay más movimiento.'), ('B', 'Modelo B · Con escala de colores', 'Todo en una barra arriba y, abajo, la escala que explica los colores.'), ('C', 'Modelo C · Panel que sube', 'Resumen del día en un panel que se baja para ver más mapa.')]
STATES = [('off', 'Fuera de línea'), ('on', 'En línea'), ('quiet', 'Poco movimiento')]
LEFT = ''.join(f'<button type="button" onClick="{{{{m_{k}}}}}" style="{{{{ms_{k}}}}}"><span style="font-size:16px;font-weight:800">{t}</span><span style="font-size:13.5px;line-height:1.4;color:{MUT}">{d}</span></button>' for k, t, d in MODELS)
CHIPS = ''.join(f'<button type="button" onClick="{{{{s_{k}}}}}" style="{{{{ss_{k}}}}}">{t}</button>' for k, t in STATES)

JS = r"""class Component extends DCLogic {
  constructor(props) { super(props); this.state = { m: 'A', s: 'on', open: true }; }
  renderVals() {
    const st = this.state, set = (p) => this.setState(p), v = {}, quiet = st.s === 'quiet', on = st.s !== 'off';
    const top = st.m === 'C' ? (st.open ? 300 : 380) : st.m === 'B' ? 372 : 392;
    Object.assign(v, { isA: st.m === 'A', isB: st.m === 'B', isC: st.m === 'C', on, off: !on, open: st.open, noop: () => {}, drag: () => set({ open: !st.open }), toggle: () => set({ s: on ? 'off' : 'on' }),
      center: 'position:absolute;left:50%;top:' + top + 'px;width:0;height:0;transition:top .25s ease',
      busy: !quiet, quiet,
      panT: on ? 'Estás en línea' : 'Estás fuera de línea', panS: on ? 'Los colores muestran dónde hay más viajes.' : 'Actívate para recibir solicitudes.',
      stTx: on ? 'En línea' : 'Fuera de línea', stDot: 'width:9px;height:9px;flex:none;border-radius:5px;background:' + (on ? '#FFFFFF' : '#6B7280'),
      stPill: 'height:44px;border:none;border-radius:22px;padding:0 13px;display:flex;align-items:center;gap:7px;white-space:nowrap;font-family:inherit;font-size:' + (on ? 14 : 12.5) + 'px;font-weight:900;cursor:pointer;' + (st.m === 'A' ? 'box-shadow:0 3px 12px rgba(17,24,39,.18);' : '') + 'background:' + (on ? '#0F7A37' : st.m === 'A' ? '#FFFFFF' : '#F1F3F6') + ';color:' + (on ? '#FFFFFF' : '#111827'),
      swBox: 'width:64px;height:36px;box-sizing:border-box;border-radius:18px;padding:4px;display:flex;justify-content:' + (on ? 'flex-end' : 'flex-start') + ';background:' + (on ? '#16A34A' : '#9CA3AF'), swDot: 'width:28px;height:28px;border-radius:14px;background:#FFFFFF' });
    for (const k of ['A', 'B', 'C']) { const o = st.m === k; v['m_' + k] = () => set({ m: k }); v['ms_' + k] = 'border:2px solid ' + (o ? '#0B57D0' : '#E5E7EB') + ';border-radius:16px;background:' + (o ? '#E6EEFC' : '#FFFFFF') + ';padding:14px;display:flex;flex-direction:column;gap:4px;text-align:left;cursor:pointer;color:#111827'; }
    for (const k of ['off', 'on', 'quiet']) { const o = st.s === k; v['s_' + k] = () => set({ s: k }); v['ss_' + k] = 'flex:1;min-height:44px;border:none;border-radius:12px;padding:0 6px;font-size:13.5px;font-weight:700;cursor:pointer;background:' + (o ? '#0B57D0' : '#FFFFFF') + ';color:' + (o ? '#FFFFFF' : '#111827'); }
    return v;
  }
}"""
left = f'''<div style="display:flex;flex-direction:column;gap:8px"><h1 style="margin:0;font-size:28px;line-height:1.15;font-weight:800">Inicio del conductor: elige un modelo</h1>
<p style="margin:0;font-size:14px;line-height:1.5;color:{MUT}">El mapa brilla donde hay más viajes en ese momento, de verde a rojo. Cambia de modelo y de estado.</p></div>
<div style="display:flex;flex-direction:column;gap:10px">{LEFT}</div><div style="display:flex;gap:6px;padding:6px;border-radius:16px;background:#E5E7EB">{CHIPS}</div>'''
if __name__ == '__main__':
    proto.save('Inicio-modelos.dc.html', proto.page('Modelos del Inicio del conductor', CSS, left, MAP + A + BB + C + NAV, JS, INK))
