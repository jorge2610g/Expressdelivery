"""Prediseños A, B y C del Inicio del conductor. Genera proyecto/Inicio-modelos.dc.html. Usa el marco de proto.py."""
import os, sys
here = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [here, os.path.join(here, '..', '..', 'flujo-pasajero', 'generador')]
from pedidos import B, I, IF, FOR, BT
from cerca import streets, TURN, ROT
from inicio import ME
import proto

INK, MUT, SOFT, LINE = '#111827', '#4B5563', '#E6EEFC', '#E5E7EB'
K = .36   # px por metro: la zona de 230 m del servidor mide 83 px
SH = 'box-shadow:0 3px 12px rgba(17,24,39,.18);'
def rnd(h, icon, label, x=''): return BT(h, f'width:48px;height:48px;flex:none;border-radius:24px;border:none;background:#FFFFFF;padding:0;display:flex;align-items:center;justify-content:center;{SH}{x}', I(icon, 24, INK), f'aria-label="{label}"')

# ---- Mapa con zonas: brillo según cuántas solicitudes hay ahora; en azul, donde suelen pedir a esta hora ----
ZONE = FOR('zones', 'z', BT('z.pick', '{{z.box}}', '<span class="{{z.pulse}}" style="{{z.glow}}"></span><span style="{{z.pin}}"><span class="mi" style="font-size:18px">{{z.icon}}</span>{{z.n}}</span>', 'aria-label="{{z.aria}}"'), 3)
MAP = f'<div style="position:absolute;inset:0;background:#E3E7EC;overflow:hidden"><div style="{{{{center}}}}">' + TURN(streets(K, 9, 12, True).replace('font-size="7.5"', 'font-size="9"') + ZONE) + ME + '</div></div>'

def tab(icon, label, on=False):
    return BT('noop', f'flex:1;min-width:0;border:none;border-radius:30px;background:{SOFT if on else "transparent"};padding:0;display:flex;flex-direction:column;align-items:center;justify-content:center;gap:3px;color:{B if on else MUT}', f'<span class="{"mi" if on else "mio"}" style="font-size:23px">{icon}</span><span style="font-size:11.5px;font-weight:{800 if on else 600}">{label}</span>')
NAV = f'<nav aria-label="Barra inferior" style="position:absolute;left:12px;right:12px;bottom:16px;height:72px;box-sizing:border-box;background:#FFFFFF;border-radius:36px;box-shadow:0 6px 18px rgba(0,0,0,.15);padding:6px;display:flex;gap:2px;z-index:5">' + tab('dashboard', 'Inicio', True) + tab('history', 'Historial') + tab('bar_chart', 'Ganancias') + tab('account_balance_wallet', 'Billetera') + tab('person_outline', 'Perfil') + '</nav>'

GO = BT('toggle', f'width:100%;height:56px;border:none;border-radius:28px;background:{B};color:#FFFFFF;font-size:17px;font-weight:800;display:flex;align-items:center;justify-content:center;gap:9px;box-shadow:0 6px 16px rgba(11,87,208,.35)', I('power_settings_new', 22, '#FFFFFF') + 'Ponerme en línea')
LIVE = BT('toggle', '{{stPill}}', '<span style="{{stDot}}"></span>{{stTx}}')
EARN = BT('noop', f'height:48px;border:none;border-radius:24px;background:#FFFFFF;padding:0 16px;display:flex;align-items:center;gap:7px;white-space:nowrap;color:{INK};{SH}', f'<span style="font-size:18px;font-weight:900">$ 18.400</span><span style="font-size:13px;color:{MUT}">hoy</span>{I("keyboard_arrow_down", 20, MUT)}', 'aria-label="Ganancia de hoy, 18.400 pesos"')
def bars(): return '<span aria-hidden="true" style="display:flex;align-items:flex-end;gap:3px"><span style="{{z.b1}}"></span><span style="{{z.b2}}"></span><span style="{{z.b3}}"></span></span>'
GOZ = f'height:44px;flex:none;border:none;border-radius:22px;background:{B};color:#FFFFFF;padding:0 16px;font-size:15px;font-weight:800;display:flex;align-items:center;gap:6px'

# ---- A: mapa completo ----
A = IF('isA', f'''<div style="position:absolute;left:12px;right:12px;top:26px;display:flex;align-items:center;justify-content:space-between;z-index:3">{rnd('noop', 'menu', 'Menú')}{EARN}{LIVE}</div>
<div style="position:absolute;left:12px;right:12px;bottom:100px;z-index:3;display:flex;flex-direction:column;gap:12px"><div style="display:flex;justify-content:flex-end">{rnd('noop', 'my_location', 'Mi ubicación')}</div>
{IF('hasSel', f'<div style="background:#FFFFFF;border-radius:22px;padding:14px;{SH}display:flex;align-items:center;gap:12px"><div style="flex:1;min-width:0;display:flex;flex-direction:column;gap:3px"><span style="font-size:17px;font-weight:900">{{{{sel.t}}}}</span><span style="font-size:14px;line-height:1.35;color:{MUT}">{{{{sel.name}}}}</span><span style="font-size:14px;font-weight:700">{{{{sel.far}}}}</span></div>' + BT('noop', GOZ, I('navigation', 18, '#FFFFFF') + 'Ir') + '</div>')}
{IF('off', GO, 'true')}
{IF('on', BT('noop', f'width:100%;min-height:60px;border:none;border-radius:30px;background:#FFFFFF;padding:8px 14px 8px 10px;display:flex;align-items:center;gap:12px;text-align:left;color:{INK};{SH}', f'<span style="width:42px;height:42px;flex:none;border-radius:21px;background:{SOFT};display:flex;align-items:center;justify-content:center">{I("radar", 24, B)}</span><span style="flex:1;min-width:0;display:flex;flex-direction:column;gap:2px"><span style="font-size:16px;font-weight:900">{{{{lineT}}}}</span><span style="font-size:13px;line-height:1.3;color:{MUT}">{{{{lineS}}}}</span></span>{I("chevron_right", 24, MUT)}'))}
</div>''', 'true')

# ---- B: mapa y tarjetas de zonas ----
BB = IF('isB', f'''<div style="position:absolute;left:12px;right:12px;top:26px;height:60px;box-sizing:border-box;border-radius:30px;background:#FFFFFF;{SH}padding:0 8px 0 6px;display:flex;align-items:center;gap:4px;z-index:3">{BT('noop', 'width:48px;height:48px;border:none;background:transparent;padding:0;display:flex;align-items:center;justify-content:center', I('menu', 24, INK), 'aria-label="Menú"')}<span style="flex:1;display:flex;flex-direction:column;gap:1px"><span style="font-size:18px;font-weight:900;line-height:1.1">$ 18.400</span><span style="font-size:12px;color:{MUT}">Ganancia de hoy</span></span>{LIVE}</div>
<div style="position:absolute;left:0;right:0;bottom:100px;z-index:3;display:flex;flex-direction:column;gap:12px"><div style="padding:0 12px;display:flex;align-items:center;justify-content:space-between"><span style="padding:9px 14px;border-radius:18px;background:#0B3E91;color:#FFFFFF;font-size:14px;font-weight:800">{{{{head}}}}</span>{rnd('noop', 'my_location', 'Mi ubicación')}</div>
<div class="nosb" style="display:flex;gap:10px;overflow-x:auto;padding:4px 12px 8px;margin:-4px 0 -8px">{FOR('zones', 'z', '<div style="{{z.card}}">' + BT('z.pick', f'border:none;background:transparent;padding:0;text-align:left;display:flex;flex-direction:column;gap:4px;color:{INK}', f'<span style="display:flex;align-items:center;gap:8px;font-size:17px;font-weight:900">{bars()}{{{{z.t}}}}</span><span style="font-size:13.5px;line-height:1.35;color:{MUT}">{{{{z.name}}}}</span>') + '<div style="display:flex;align-items:center;justify-content:space-between"><span style="font-size:14px;font-weight:700">{{z.far}}</span>' + BT('noop', GOZ, I('navigation', 18, '#FFFFFF') + 'Ir') + '</div></div>', 3)}</div>
{IF('off', '<div style="padding:0 12px">' + GO + '</div>', 'true')}</div>''')

# ---- C: panel que sube ----
def num(v, t): return f'<span style="flex:1;display:flex;flex-direction:column;align-items:center;gap:2px"><span style="font-size:20px;font-weight:900;white-space:nowrap">{v}</span><span style="font-size:12.5px;color:{MUT}">{t}</span></span>'
SW = BT('toggle', 'width:64px;height:44px;border:none;background:transparent;padding:0;display:flex;align-items:center', '<span style="{{swBox}}"><span style="{{swDot}}"></span></span>', 'role="switch" aria-checked="{{on}}" aria-label="En línea"')
C = IF('isC', f'''<div style="position:absolute;left:12px;top:26px;z-index:3">{rnd('noop', 'menu', 'Menú')}</div><div style="position:absolute;right:12px;top:26px;z-index:3">{rnd('noop', 'my_location', 'Mi ubicación')}</div>
<div style="position:absolute;left:0;right:0;bottom:0;z-index:3;background:#FFFFFF;border-radius:28px 28px 0 0;box-shadow:0 -5px 24px rgba(0,0,0,.14);padding:0 16px 102px">{BT('drag', 'width:100%;height:28px;border:none;background:transparent;padding:0;display:flex;align-items:center;justify-content:center', '<span style="width:44px;height:5px;border-radius:3px;background:#D1D5DB"></span>', 'aria-label="Subir o bajar el panel"')}
<div style="display:flex;align-items:center;gap:10px"><span style="flex:1;display:flex;flex-direction:column;gap:2px"><span style="font-size:20px;font-weight:900">{{{{panT}}}}</span><span style="font-size:13.5px;line-height:1.35;color:{MUT}">{{{{panS}}}}</span></span>{SW}</div>
<div style="margin-top:12px;padding:12px 6px;border-radius:18px;background:#F1F3F6;display:flex">{num('$ 18.400', 'Hoy')}{num('6', 'Viajes')}{num('2', 'Entregas')}</div>
{IF('open', f'<p style="margin:16px 0 4px;font-size:16px;font-weight:900">{{{{head}}}}</p>' + FOR('zones', 'z', BT('z.pick', f'width:100%;min-height:58px;border:none;border-bottom:1px solid {LINE};background:transparent;padding:7px 0;display:flex;align-items:center;gap:12px;text-align:left;color:{INK}', bars() + f'<span style="flex:1;min-width:0;display:flex;flex-direction:column;gap:2px"><span style="font-size:15px;font-weight:800">{{{{z.t}}}}</span><span style="font-size:13px;color:{MUT}">{{{{z.name}}}}</span></span><span style="font-size:14px;font-weight:700;white-space:nowrap">{{{{z.far}}}}</span>{I("navigation", 20, B)}'), 3), 'true')}
</div>''')

CSS = '@keyframes zP{50%{opacity:.62}}.zp{animation:zP 2.2s ease-in-out infinite}@media (prefers-reduced-motion:reduce){.zp{animation:none}}'
MODELS = [('A', 'Modelo A · Mapa completo', 'El mapa ocupa todo; al tocar una zona sale cuántas solicitudes hay y cómo ir.'), ('B', 'Modelo B · Mapa y zonas', 'Abajo, una tarjeta por zona para deslizar. Se ve a dónde ir sin tocar el mapa.'), ('C', 'Modelo C · Panel que sube', 'Resumen del día y lista de zonas en un panel. Se baja para ver más mapa.')]
STATES = [('off', 'Fuera de línea'), ('on', 'En línea'), ('quiet', 'Sin solicitudes')]
LEFT = ''.join(f'<button type="button" onClick="{{{{m_{k}}}}}" style="{{{{ms_{k}}}}}"><span style="font-size:16px;font-weight:800">{t}</span><span style="font-size:13.5px;line-height:1.4;color:{MUT}">{d}</span></button>' for k, t, d in MODELS)
CHIPS = ''.join(f'<button type="button" onClick="{{{{s_{k}}}}}" style="{{{{ss_{k}}}}}">{t}</button>' for k, t in STATES)

JS = r"""class Component extends DCLogic {
  constructor(props) { super(props); this.state = { m: 'A', s: 'on', sel: null, open: true }; }
  renderVals() {
    const st = this.state, set = (p) => this.setState(p), v = {}, K = .36, quiet = st.s === 'quiet', on = st.s !== 'off';
    // posiciones en metros, en esquinas del mapa; n: solicitudes que hay ahora
    const Z = quiet ? [[290, -525, 0, 'Vivar con Serrano', '800 m · 3 min'], [-310, -165, 0, '18 de Septiembre con Sotomayor', '450 m · 2 min']]
      : [[290, -525, 5, 'Vivar con Serrano', '800 m · 3 min'], [-310, -165, 3, '18 de Septiembre con Sotomayor', '450 m · 2 min'], [50, 315, 2, 'Obispo Labbé con O’Higgins', '350 m · 1 min']];
    v.zones = Z.map(([x, y, n, name, far], i) => { const lv = n >= 5 ? 3 : n >= 3 ? 2 : 1, c = quiet ? '11,87,208' : ['245,158,11', '249,115,22', '239,68,68'][lv - 1], hex = quiet ? '#0B57D0' : ['#8A4B00', '#B93800', '#C81E1E'][lv - 1], on2 = st.sel === i;
      const bar = (k) => 'width:5px;border-radius:2px;height:' + (6 + 5 * k) + 'px;background:' + (quiet ? '#A9C2F0' : k <= lv ? 'rgb(' + c + ')' : '#E5E7EB'), t = quiet ? 'Suelen pedir aquí' : n + ' solicitudes';
      return { t, name, far, n: quiet ? 'Suelen pedir' : String(n), icon: quiet ? 'schedule' : 'hail', aria: t + ', ' + name + ', ' + far, b1: bar(1), b2: bar(2), b3: bar(3), pulse: quiet ? '' : 'zp', pick: () => set({ sel: on2 ? null : i }),
        box: 'position:absolute;left:' + (x * K - 83) + 'px;top:' + (y * K - 83) + 'px;width:166px;height:166px;border:none;padding:0;background:transparent;border-radius:50%;cursor:pointer;display:flex;align-items:center;justify-content:center',
        glow: 'position:absolute;inset:0;border-radius:50%;background:radial-gradient(circle,rgba(' + c + ',' + (quiet ? .3 : .34 + .14 * lv) + ') 0%,rgba(' + c + ',' + (quiet ? .16 : .2 + .06 * lv) + ') 48%,rgba(' + c + ',0) 72%)' + (on2 ? ';box-shadow:inset 0 0 0 3px ' + hex : ''),
        pin: 'position:relative;transform:rotate(8deg);height:34px;box-sizing:border-box;padding:0 12px 0 9px;border-radius:17px;border:2px solid #FFFFFF;background:' + hex + ';color:#FFFFFF;font-family:Roboto,sans-serif;font-size:' + (quiet ? 12.5 : 16) + 'px;font-weight:900;white-space:nowrap;display:flex;align-items:center;gap:5px;box-shadow:0 2px 6px rgba(17,24,39,.3)',
        card: 'flex:none;width:262px;box-sizing:border-box;padding:14px;border-radius:22px;background:#FFFFFF;box-shadow:0 3px 10px rgba(17,24,39,.16);display:flex;flex-direction:column;justify-content:space-between;gap:8px;border:2px solid ' + (on2 ? '#0B57D0' : '#FFFFFF') }; });
    const top = st.m === 'C' ? (st.open ? 234 : 380) : st.m === 'B' ? 346 : 392;
    Object.assign(v, { isA: st.m === 'A', isB: st.m === 'B', isC: st.m === 'C', on, off: !on, open: st.open, noop: () => {}, drag: () => set({ open: !st.open }), toggle: () => set({ s: on ? 'off' : 'on', sel: null }),
      center: 'position:absolute;left:50%;top:' + top + 'px;width:0;height:0;transition:top .25s ease', hasSel: st.sel !== null && !!v.zones[st.sel], sel: v.zones[st.sel] || { t: '', name: '', far: '' },
      head: quiet ? 'Dónde suelen pedir a esta hora' : 'Solicitudes cerca ahora',
      lineT: quiet ? 'Esperando solicitudes' : '10 solicitudes ahora', lineS: quiet ? 'En azul, donde suelen pedir a esta hora' : 'Toca para verlas todas',
      panT: on ? 'Estás en línea' : 'Estás fuera de línea', panS: !on ? 'Actívate para recibir solicitudes.' : quiet ? 'No hay solicitudes en este momento.' : 'Hay 10 solicitudes en 3 zonas.',
      stTx: on ? 'En línea' : 'Fuera de línea', stDot: 'width:9px;height:9px;flex:none;border-radius:5px;background:' + (on ? '#FFFFFF' : '#6B7280'),
      stPill: 'height:44px;border:none;border-radius:22px;padding:0 13px;display:flex;align-items:center;gap:7px;white-space:nowrap;font-family:inherit;font-size:' + (on ? 14 : 12.5) + 'px;font-weight:900;cursor:pointer;' + (st.m === 'A' ? 'box-shadow:0 3px 12px rgba(17,24,39,.18);' : '') + 'background:' + (on ? '#0F7A37' : st.m === 'A' ? '#FFFFFF' : '#F1F3F6') + ';color:' + (on ? '#FFFFFF' : '#111827'),
      swBox: 'width:64px;height:36px;box-sizing:border-box;border-radius:18px;padding:4px;display:flex;justify-content:' + (on ? 'flex-end' : 'flex-start') + ';background:' + (on ? '#16A34A' : '#9CA3AF'), swDot: 'width:28px;height:28px;border-radius:14px;background:#FFFFFF' });
    for (const k of ['A', 'B', 'C']) { const o = st.m === k; v['m_' + k] = () => set({ m: k, sel: null }); v['ms_' + k] = 'border:2px solid ' + (o ? '#0B57D0' : '#E5E7EB') + ';border-radius:16px;background:' + (o ? '#E6EEFC' : '#FFFFFF') + ';padding:14px;display:flex;flex-direction:column;gap:4px;text-align:left;cursor:pointer;color:#111827'; }
    for (const k of ['off', 'on', 'quiet']) { const o = st.s === k; v['s_' + k] = () => set({ s: k, sel: null }); v['ss_' + k] = 'flex:1;min-height:44px;border:none;border-radius:12px;padding:0 6px;font-size:13.5px;font-weight:700;cursor:pointer;background:' + (o ? '#0B57D0' : '#FFFFFF') + ';color:' + (o ? '#FFFFFF' : '#111827'); }
    return v;
  }
}"""
left = f'''<div style="display:flex;flex-direction:column;gap:8px"><h1 style="margin:0;font-size:28px;line-height:1.15;font-weight:800">Inicio del conductor: elige un modelo</h1>
<p style="margin:0;font-size:14px;line-height:1.5;color:{MUT}">Las zonas se encienden según cuántas solicitudes hay ahora. Toca una zona, o cambia el estado.</p></div>
<div style="display:flex;flex-direction:column;gap:10px">{LEFT}</div><div style="display:flex;gap:6px;padding:6px;border-radius:16px;background:#E5E7EB">{CHIPS}</div>'''
if __name__ == '__main__':
    proto.save('Inicio-modelos.dc.html', proto.page('Modelos del Inicio del conductor', CSS, left, MAP + A + BB + C + NAV, JS, INK))
