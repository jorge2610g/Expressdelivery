"""Pantalla 1 del conductor: Inicio, tal como está hoy en la app.

Fuente: lib/video_style_home.dart (DriverMapHome, _DriverDailyEarningsBadge, _DriverBottomPanel, _OnlineBadge, _showDriverMenu)
y lib/connected_experience.dart (_DriverShell, barra inferior). proto.py inserta HTML y JS; aquí las llaves van normales.
"""
from pedidos import B, I, IF, FOR, BT, SIM
from cuenta import img
from cerca import streets, TURN
import base64, os

INK, MUT, LINE = '#101828', '#667085', '#E4E7EC'
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', '..', '..')
def asset(p, m): return f'data:image/{m};base64,' + base64.b64encode(open(os.path.join(ROOT, p), 'rb').read()).decode()

SH = 'box-shadow:0 3px 8px rgba(0,0,0,.22);'
def circ(h, inner, label, x=''):
    return BT(h, f'width:48px;height:48px;border-radius:24px;border:none;background:#FFFFFF;padding:0;display:flex;align-items:center;justify-content:center;{SH}{x}', inner, f'aria-label="{label}"')

# ---- Mapa: el conductor es el punto azul con franja hacia donde mira; zonas con demanda y su multiplicador ----
ZONES = [(-96, -92, 62, '1.5', '#F59E0B'), (92, -44, 70, '3', '#F97316'), (24, 92, 52, '4', '#EF4444')]
HEAT = ''.join(f'<div style="position:absolute;left:{x-r}px;top:{y-r}px;width:{2*r}px;height:{2*r}px;box-sizing:border-box;border-radius:50%;background:{c}3D;border:1px solid {c}7A"></div><span style="position:absolute;left:{x-29}px;top:{y-17}px;width:58px;height:34px;box-sizing:border-box;border-radius:22px;border:1.5px solid #FFFFFF;background:{c};color:#FFFFFF;font-size:14px;font-weight:900;display:flex;align-items:center;justify-content:center">x{t}</span>' for x, y, r, t, c in ZONES)
ME = f'<svg aria-hidden="true" width="80" height="80" viewBox="0 0 80 80" style="position:absolute;left:-40px;top:-40px"><path d="M40 40L22 6a40 40 0 0 1 36 0z" fill="rgba(11,87,208,.28)"></path><circle cx="40" cy="40" r="11" fill="#FFFFFF"></circle><circle cx="40" cy="40" r="8" fill="{B}"></circle></svg>'
MAP = '<div aria-hidden="true" style="position:absolute;inset:0;background:#E3E7EC;overflow:hidden"><div style="position:absolute;left:50%;top:43%;width:0;height:0">' + TURN(streets(.62, 6, 8, True)) + IF('heat', HEAT) + ME + '</div></div>'

# ---- Arriba: menú, ganancia de hoy, estado ----
TOP = f'''<div style="position:absolute;left:10px;right:10px;top:30px;height:124px;z-index:2">
<div style="position:absolute;left:0;top:0">{circ('openMenu', I('menu', 24, INK), 'Menú')}</div>
<div style="position:absolute;left:50%;top:0;width:154px;margin-left:-77px">{BT('openSum', 'width:100%;height:74px;border-radius:44px;border:1.2px solid rgba(123,131,144,.75);background:rgba(34,37,45,.98);color:#FFFFFF;padding:9px 14px;display:flex;flex-direction:column;align-items:center;justify-content:center;gap:5px;' + SH, '<span style="display:flex;align-items:center;gap:2px;width:100%"><span style="width:21px"></span><span style="flex:1;text-align:center;white-space:nowrap;font-size:21px;line-height:1.1;font-weight:900">{{amount}}</span>' + I('keyboard_arrow_down', 19, '#FFFFFF') + '</span><span style="font-size:11px;font-weight:500;color:#E5E7EB">Ganancia de hoy</span>', 'aria-label="Ganancia de hoy"')}</div>
<div style="position:absolute;right:0;top:0;width:104px;display:flex;justify-content:flex-end">{BT('toggle', '{{stSt}}', '<span style="{{stDot}}"></span>{{stTx}}')}</div>
{IF('plusOn', '<div style="position:absolute;left:0;top:64px">' + BT('plusTap', '{{plusSt}}', '<span class="mi" style="font-size:16px">{{plusIc}}</span>{{plusTx}}') + '</div>')}
<div style="position:absolute;right:0;top:64px">{BT('noop', f'height:56px;padding:0 20px 0 16px;border:none;border-radius:16px;background:#D8E2FF;color:#001A41;font-size:14px;font-weight:500;display:flex;align-items:center;gap:12px;{SH}', I('school', 24, '#001A41') + 'Tutoriales')}<span style="position:absolute;right:-4px;top:-4px;min-width:16px;height:16px;box-sizing:border-box;padding:0 4px;border-radius:8px;background:#BA1A1A;color:#FFFFFF;font-size:11px;font-weight:500;display:flex;align-items:center;justify-content:center">2</span></div>
</div>'''

# ---- Abajo: lluvia, brújula, mi ubicación y panel ----
NEEDLE = '<svg aria-hidden="true" width="22" height="28" viewBox="0 0 22 28"><path d="M11 28L22 14H0z" fill="rgba(0,0,0,.38)"></path><path d="M11 0L22 14H0z" fill="#E5483B"></path></svg>'
RAIN = IF('rain', '<div style="margin:0 8px;padding:9px 12px;border-radius:14px;border:1px solid #B9D3FF;background:#E8F1FF;display:flex;align-items:center;gap:8px;font-size:13px;font-weight:700;line-height:1.3;color:#12315F">' + I('water_drop', 18, '#1769E0') + 'Está lloviendo en Trinidad. Maneja con precaución.</div>')
def notice(icon, t, s): return f'<div style="padding:16px;border-radius:20px;border:1px solid {LINE};background:#F8FAFC;display:flex;align-items:center;gap:12px"><span style="width:40px;height:40px;flex:none;border-radius:20px;background:#EAF2FF;display:flex;align-items:center;justify-content:center">{I(icon, 24, B)}</span><span style="display:flex;flex-direction:column;gap:3px"><span style="font-size:17px;font-weight:900;line-height:1.2">{t}</span><span style="font-size:14px;line-height:1.4;color:{MUT}">{s}</span></span></div>'
RATE = IF('rate', BT('noop', 'width:100%;margin-bottom:10px;padding:9px 10px;border-radius:16px;border:1px solid #FFE2A8;background:#FFF8E6;display:flex;align-items:center;gap:11px;text-align:left;color:#101828', f'<span style="width:40px;height:40px;flex:none;border-radius:20px;background:#FFEBC2;display:flex;align-items:center;justify-content:center">{I("star", 24, "#D98A00")}</span><span style="flex:1;display:flex;flex-direction:column;gap:2px"><span style="font-size:14px;font-weight:900">Califica al pasajero</span><span style="font-size:11px;color:{MUT}">Toca aquí para dejar tu calificación.</span></span>{I("chevron_right", 24, MUT)}'))
OFF = IF('isOff', f'<div style="display:flex;align-items:center;gap:11px"><span style="width:42px;height:42px;flex:none;border-radius:14px;background:#EAF2FF;display:flex;align-items:center;justify-content:center">{I("power_settings_new", 24, B)}</span><span style="display:flex;flex-direction:column;gap:2px"><span style="font-size:16px;font-weight:900">Estás fuera de línea</span><span style="font-size:11px;color:{MUT}">Actívate para recibir solicitudes.</span></span></div>' + BT('toggle', f'margin-top:7px;width:100%;height:46px;border:none;border-radius:12px;background:{B};color:#FFFFFF;font-size:17px;font-weight:700;display:flex;align-items:center;justify-content:center;gap:8px', I('power_settings_new', 19, '#FFFFFF') + 'Ponerme en línea'), 'true')
REQ = BT('noop', f'width:100%;margin-bottom:10px;padding:13px 14px;border-radius:18px;border:1px solid {LINE};background:#FFFFFF;display:flex;align-items:center;gap:12px;text-align:left;color:{INK}', f'<span style="width:44px;height:44px;flex:none;border-radius:14px;background:#EAF2FF;display:flex;align-items:center;justify-content:center">{I("inbox", 24, B)}</span><span style="flex:1;display:flex;flex-direction:column;gap:2px"><span style="font-size:17px;font-weight:900">Solicitudes</span><span style="font-size:11px;color:{MUT}">Ver solicitudes activas</span></span><span style="{{{{cntSt}}}}">{{{{count}}}}</span>{I("chevron_right", 24, MUT)}')
ON = IF('isOn', REQ + IF('noReq', notice('radar', 'Esperando solicitudes…', 'Cuando llegue un viaje o una entrega aparecerá aquí automáticamente.'), 'true') + IF('hasReq', notice('notifications_none', 'Buscando viajes cerca', 'La solicitud prioritaria aparece arriba. Toca “Solicitudes” para ver todas.')))
PEND = IF('isPend', notice('hourglass_top', 'Aprobación pendiente', 'Completa tu licencia y los datos del vehículo. Te avisaremos cuando tu perfil esté listo.'))
BOTTOM = f'''<div style="position:absolute;left:0;right:0;bottom:72px;z-index:2"><div style="padding:0 14px 8px;display:flex;align-items:flex-end"><div style="flex:1;min-width:0;display:flex;justify-content:center">{RAIN}</div><div style="display:flex;flex-direction:column;gap:10px">{circ('noop', NEEDLE, 'Brújula')}{circ('noop', I('my_location', 24, INK), 'Mi ubicación')}</div></div>
<div style="background:#FFFFFF;border-radius:24px 24px 0 0;box-shadow:0 -5px 24px rgba(0,0,0,.13);padding:10px 16px 6px">{RATE}{OFF}{ON}{PEND}</div></div>'''

# ---- Barra inferior (5 pestañas) ----
def tab(icon, label, on=False):
    return BT('noop', 'flex:1;min-width:0;border:none;background:transparent;padding:0;display:flex;flex-direction:column;align-items:center;justify-content:center;gap:4px', f'<span style="width:64px;height:32px;border-radius:16px;background:{"#DDE8FF" if on else "transparent"};display:flex;align-items:center;justify-content:center"><span class="{"mi" if on else "mio"}" style="font-size:24px;color:{{{{navOn}}}}">{icon}</span></span>'.replace('{{navOn}}', B if on else MUT) + f'<span style="font-size:12px;font-weight:{800 if on else 600};color:{B if on else MUT}">{label}</span>')
NAV = '<nav aria-label="Barra inferior" style="position:absolute;left:0;right:0;bottom:0;height:72px;background:#FFFFFF;display:flex;z-index:3">' + tab('dashboard', 'Inicio', True) + tab('history', 'Historial') + tab('bar_chart', 'Ganancias') + tab('account_balance_wallet', 'Billetera') + tab('person_outline', 'Perfil') + '</nav>'

# ---- Resumen de hoy: sale de la cápsula de ganancias ----
def col(t, v, x=''): return f'<span style="flex:1;min-width:0;display:flex;flex-direction:column;gap:10px"><span style="font-size:13px;color:#475467">{t}</span><span style="font-size:27px;line-height:1.1;font-weight:800;white-space:nowrap">{v}</span>{x}</span>'
SUM = IF('sum', BT('closeSum', 'position:absolute;inset:0;width:100%;border:none;padding:0;background:transparent;z-index:5', '', 'aria-label="Cerrar resumen"') + '<div role="dialog" aria-label="Resumen de hoy" style="position:absolute;left:14px;right:14px;top:22px;z-index:6;background:#FFFFFF;border:1px solid #E5E7EB;border-radius:28px;box-shadow:0 12px 30px rgba(0,0,0,.28);padding:12px 16px;box-sizing:border-box">'
  + '<div style="display:flex;align-items:center;min-height:48px"><span style="flex:1;font-size:20px;font-weight:800">Resumen de hoy</span>' + BT('hide', 'width:48px;height:48px;border:none;background:transparent;padding:0;display:flex;align-items:center;justify-content:center', '<span class="mio" style="font-size:24px;color:#101828">{{eye}}</span>', 'aria-label="{{eyeTx}}"') + '</div>'
  + '<div style="height:1px;background:#E5E7EB;margin:14px 0 22px"></div><div style="display:flex;gap:16px">' + col('Viajes completados', '{{trips}}', '<span style="font-size:11px;color:#475467;margin-top:-2px">Entregas completadas: 2</span>') + col('Ganancias', '{{amount}}') + '</div>'
  + BT('noop', 'margin-top:22px;width:100%;border:none;background:transparent;padding:12px 2px;display:flex;align-items:center;text-align:left', '<span style="flex:1;font-size:13px;font-weight:600;color:#475467">Ver detalle diario y semanal</span>' + I('arrow_forward', 20, INK)) + '</div>')

# ---- Menú ----
def item(icon, t, s='', x=''): return BT('noop', 'width:100%;min-height:' + ('64px' if s else '56px') + ';border:none;background:transparent;padding:0 16px;display:flex;align-items:center;gap:16px;text-align:left;color:#101828', f'<span class="mio" style="font-size:24px;color:#475467">{icon}</span><span style="flex:1;display:flex;flex-direction:column"><span style="font-size:16px;line-height:1.4">{t}</span>' + (f'<span style="font-size:14px;line-height:1.35;color:#475467">{s}</span>' if s else '') + f'</span>{x}')
SOCIAL = ''.join(f'<img alt="{n}" src="{asset("assets/social/"+n.lower()+".png","png")}" style="width:28px;height:28px;border-radius:8px">' for n in ('TikTok', 'Facebook', 'Instagram'))
NEWB = '<span style="width:24px;height:24px;border-radius:12px;background:#BA1A1A;color:#FFFFFF;font-size:12px;display:flex;align-items:center;justify-content:center">2</span>'
MENU = IF('menu', BT('closeMenu', 'position:absolute;inset:0;width:100%;border:none;padding:0;background:rgba(0,0,0,.54);z-index:7', '', 'aria-label="Cerrar menú"') + '<div role="dialog" aria-label="Menú" class="nosb" style="position:absolute;left:0;right:0;bottom:0;max-height:94%;overflow-y:auto;z-index:8;background:#FFFFFF;border-radius:28px 28px 0 0;padding:0 14px 18px;box-sizing:border-box">'
  + '<div style="height:48px;display:flex;align-items:center;justify-content:center"><span style="width:32px;height:4px;border-radius:2px;background:#79747E"></span></div>'
  + f'<div style="min-height:64px;padding:0 16px;display:flex;align-items:center;gap:16px"><span style="width:40px;height:40px;flex:none;border-radius:20px;background:{B};display:flex;align-items:center;justify-content:center">{I("drive_eta", 24, "#FFFFFF")}</span><span style="flex:1;display:flex;flex-direction:column"><span style="font-size:16px;font-weight:900">Modo Conductor</span><span style="font-size:14px;color:#475467">Viajes</span></span><span style="display:flex;gap:8px">{SOCIAL}</span></div><div style="height:1px;background:#E4E7EC;margin:8px 0"></div>'
  + item('flag', 'Retos', 'Inscríbete y revisa tu progreso') + item('people_alt', 'Referidos', 'Invita a otro conductor') + item('school', 'Tutoriales', 'Videos para aprender a usar Express', NEWB) + item('bar_chart', 'Ganancias') + item('notifications_none', 'Centro Express', 'Avisos, chat y calificaciones') + item('checklist_rtl', 'Permisos y servicios', 'Qué está activo y qué falta activar') + item('layers', 'Ventana flotante', 'Burbuja fuera de la app') + item('swap_horiz', 'Cambiar de modo') + '</div>')

HTML = MAP + TOP + BOTTOM + NAV + SUM + MENU
STEPS = [('off', '1. Inicio · fuera de línea'), ('on', '1b. En línea, esperando solicitudes'), ('req', '1c. En línea, con solicitudes'), ('heat', '1d. Zonas con más demanda'), ('sum', '1e. Resumen de hoy'), ('menu', '1f. Menú'), ('rate', '1g. Falta calificar al pasajero'), ('plus', '1h. Modo Express y Modo Plus (moto)'), ('rain', '1i. Está lloviendo'), ('pend', '1j. Aprobación pendiente')]

JS = r"""
    const base = { on: false, pend: false, req: 0, heat: false, sum: false, menu: false, rate: false, plus: 0, rain: false, hid: false };
    const jumps = { off: {}, on: { on: true }, req: { on: true, req: 3 }, heat: { on: true, heat: true }, sum: { on: true, sum: true }, menu: { menu: true }, rate: { on: true, rate: true }, plus: { on: true, plus: 1 }, rain: { on: true, rain: true }, pend: { pend: true } };
    const pill = (bg, fg) => 'height:32px;border:none;border-radius:16px;padding:0 11px;display:flex;align-items:center;gap:5px;white-space:nowrap;font-family:inherit;font-size:12px;font-weight:900;cursor:pointer;box-shadow:0 2px 6px rgba(0,0,0,.22);background:' + bg + ';color:' + fg;
    const live = st.on && !st.pend;
    Object.assign(v, {
      isOn: live, isOff: !st.on && !st.pend, isPend: st.pend, noReq: !st.req, hasReq: !!st.req, count: String(st.req), heat: st.heat, rain: st.rain, rate: st.rate, sum: st.sum, menu: st.menu,
      amount: st.hid ? '••••' : '$ 18.400', trips: '6', eye: st.hid ? 'visibility_off' : 'visibility', eyeTx: st.hid ? 'Mostrar ganancias' : 'Ocultar ganancias',
      stTx: st.pend ? 'Pendiente' : live ? 'En línea' : 'Fuera de línea',
      stSt: 'min-height:41px;border:none;border-radius:99px;padding:0 ' + (live || st.pend ? '12px' : '9px') + ';display:flex;align-items:center;gap:6px;white-space:nowrap;font-family:inherit;cursor:pointer;font-weight:900;font-size:' + (live || st.pend ? '14px' : '11.5px') + ';box-shadow:0 3px 8px rgba(0,0,0,.22);background:' + (live ? '#12B76A' : '#FFFFFF') + ';color:' + (live ? '#FFFFFF' : '#101828'),
      stDot: 'width:9px;height:9px;flex:none;border-radius:5px;background:' + (live ? '#FFFFFF' : '#98A2B3'),
      cntSt: 'min-width:34px;box-sizing:border-box;padding:6px 9px;border-radius:99px;text-align:center;font-size:14px;font-weight:900;background:' + (st.req ? '#0B57D0' : '#F2F4F7') + ';color:' + (st.req ? '#FFFFFF' : '#667085'),
      plusOn: live && !!st.plus, plusTx: st.plus === 2 ? 'Modo Plus' : 'Modo Express', plusIc: st.plus === 2 ? 'beach_access' : 'two_wheeler', plusSt: st.plus === 2 ? pill('#2E90FA', '#FFFFFF') : pill('#F5C451', '#3A2A00'), plusTap: () => set({ plus: 3 - st.plus }),
      toggle: () => { if (!st.pend) set({ on: !st.on, req: 0, rate: false, heat: false, plus: 0, rain: false }); },
      openSum: () => set({ sum: true }), closeSum: () => set({ sum: false }), hide: () => set({ hid: !st.hid }), openMenu: () => set({ menu: true }), closeMenu: () => set({ menu: false }), noop: () => {},
    });
    const cur = st.menu ? 'menu' : st.sum ? 'sum' : st.pend ? 'pend' : !st.on ? 'off' : st.rate ? 'rate' : st.rain ? 'rain' : st.plus ? 'plus' : st.heat ? 'heat' : st.req ? 'req' : 'on';
"""
