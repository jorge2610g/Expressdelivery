"""Pantalla 1 del conductor: Inicio, modelo A «mapa completo», elegido por el propietario (2026-12-22).

Reemplaza en la app a DriverMapHome, _DriverDailyEarningsBadge, _DriverBottomPanel, _OnlineBadge y _showDriverMenu (lib/video_style_home.dart)
y a la barra inferior de _DriverShell (lib/connected_experience.dart). Cómo se ve hoy: capturas/hoy/.
proto.py inserta HTML y JS; aquí las llaves van normales.
"""
from pedidos import B, I, IF, FOR, BT, SIM
from cuenta import img
from solicitudes import ROUTE
from adicionales import PANAL, SEG, HORAS, INFO, ZOOM, CLASS as ZCLASS, ZMIN, ZMAX
import re
from cerca import streets, TURN, BX, BY, OX, OY
import base64, os

INK, MUT, LINE, SOFT = '#111827', '#4B5563', '#E5E7EB', '#E6EEFC'
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', '..', '..')
HERE = os.path.dirname(os.path.abspath(__file__))
def asset(p, m): return f'data:image/{m};base64,' + base64.b64encode(open(os.path.join(ROOT, p), 'rb').read()).decode()

SH = 'box-shadow:0 3px 12px rgba(17,24,39,.18);'
K = .36   # px por metro
def circ(h, inner, label, x=''):
    return BT(h, f'width:48px;height:48px;border-radius:24px;border:none;background:#FFFFFF;padding:0;display:flex;align-items:center;justify-content:center;{SH}{x}', inner, f'aria-label="{label}"')

# ---- Mapa de calor: solo colores, sin números, etiquetas ni botones. El conductor es el punto azul con su dirección ----
ME = f'<svg aria-hidden="true" width="80" height="80" viewBox="0 0 80 80" style="position:absolute;left:-40px;top:-40px"><path d="M40 40L22 6a40 40 0 0 1 36 0z" fill="rgba(11,87,208,.28)"></path><circle cx="40" cy="40" r="11" fill="#FFFFFF"></circle><circle cx="40" cy="40" r="8" fill="{B}"></circle></svg>'
NAVME = f'<div style="position:absolute;{{{{mePos}}}}{{{{meTurn}}}}"><span style="position:absolute;left:-22px;top:-22px;width:44px;height:44px;box-sizing:border-box;border-radius:22px;border:3px solid #FFFFFF;background:{B};box-shadow:0 2px 8px rgba(17,24,39,.45);display:flex;align-items:center;justify-content:center">{I("navigation", 26, "#FFFFFF")}</span></div>'
def heat(n): return 'data:image/webp;base64,' + base64.b64encode(open(os.path.join(HERE, 'img', n + '.webp'), 'rb').read()).decode()
def glow(n): return f'<img alt="" class="zp" src="{heat(n)}" style="position:absolute;left:-320px;top:-500px;width:640px;height:1000px;max-width:none">'
def labels(h):
    """Los nombres de las calles se dan vuelta cuando el mapa gira, para que nunca se lean al revés."""
    h = re.sub(r'<text x="([-\d.e]+)" y="([-\d.e]+)"', lambda m: f'<text transform="translate({m[1]} {float(m[2]) - 2.7:g}) rotate({{{{lh}}}})" y="2.7"', h)
    return re.sub(r'<text transform="translate\(([-\d.e]+) ([-\d.e]+)\) rotate\(-90\)"', lambda m: f'<text transform="translate({float(m[1]) - 2.7:g} {m[2]}) rotate({{{{lv}}}})" y="2.7"', h)
# Las calles van más allá de los nombres, para que al alejar nunca se vea fondo vacío
def calles():
    lineas = streets(K, 22, 34, False)
    # de lejos se muestran menos nombres (l0: los que quedan siempre; l1: también a media distancia)
    def nivel(t):
        h = re.match(r'<text x="([-\d.e]+)" y="([-\d.e]+)"', t)
        if h: calle, rep = round((float(h[2]) / K - OY) / BY), (round((float(h[1]) / K - OX) / BX - .5) + 13) // 3
        else:
            v = re.match(r'<text transform="translate\(([-\d.e]+) ([-\d.e]+)\)', t); calle, rep = round((float(v[1]) / K - OX) / BX), (round((float(v[2]) / K - OY) / BY - .5) + 27) // 3
        c = 'l0 l1' if calle % 3 == 0 and rep % 2 == 0 else 'l1' if calle % 2 == 0 else ''
        return t.replace('<text ', f'<text class="{c}" ', 1)
    nombres = labels(''.join(nivel(t) for t in re.findall(r'<text .*?</text>', streets(K, 14, 28, True))))
    lineas = lineas.replace('<svg ', '<svg class="zst" ', 1).replace('font-size="7.5"', 'font-size="9"').replace('<path ', '<path class="zr" ', 1)
    lineas = lineas.replace('<path d="M', '<path class="za" d="M', 1)
    return lineas.replace('</svg>', nombres + '</svg>')
# borde del dibujo de calles, en los píxeles del mapa: hasta ahí se puede alejar y arrastrar
ZCLASS = ZCLASS.replace('__ZMIN__', str(ZMIN)).replace('__ZMAX__', str(ZMAX))
for n_, o_, b_, c_ in (('X', OX, BX, 22.5), ('Y', OY, BY, 34.5)):
    ZCLASS = ZCLASS.replace(f'__{n_}0__', f'({(o_ - c_ * b_) * K:g})').replace(f'__{n_}1__', f'({(o_ + c_ * b_) * K:g})')
MAP = f'<div data-zmap="{{{{zmap}}}}" style="position:absolute;inset:0;background:#E3E7EC;overflow:hidden;touch-action:{{{{zta}}}}"><div data-zpan="1" style="{{{{center}}}}">' + TURN('<div data-zw="1" style="position:absolute;left:0;top:0;width:0;height:0">' + calles() + IF('busy', glow('calor'), 'true') + IF('quiet', glow('calor_suave')) + PANAL + '</div><!--ruta-->') + ME + '</div></div>'

# ---- Arriba: menú, ganancia de hoy, estado; debajo, el modo de la moto ----
EARN = BT('openSum', f'height:48px;border:none;border-radius:24px;background:#FFFFFF;padding:0 14px 0 16px;display:flex;align-items:center;gap:7px;white-space:nowrap;color:{INK};{SH}', f'<span style="font-size:18px;font-weight:900">{{{{amount}}}}</span><span style="font-size:13px;color:{MUT}">hoy</span>{I("keyboard_arrow_down", 20, MUT)}', 'aria-label="Ganancia de hoy"')
TUT = BT('toTut', f'margin-left:auto;height:44px;border:none;border-radius:22px;background:#FFFFFF;padding:0 8px 0 12px;display:flex;align-items:center;gap:7px;white-space:nowrap;font-size:14px;font-weight:800;color:{INK};{SH}', I('school', 22, B) + 'Tutoriales<span style="min-width:24px;height:24px;box-sizing:border-box;padding:0 6px;border-radius:12px;background:#D92D20;color:#FFFFFF;font-size:12.5px;font-weight:800;display:flex;align-items:center;justify-content:center">2</span>', 'aria-label="Tutoriales, 2 videos nuevos"')
TOP = f'''<div style="position:absolute;left:12px;right:12px;top:26px;z-index:3;display:flex;flex-direction:column;align-items:flex-start;gap:12px">
<div style="width:100%;display:flex;align-items:center;justify-content:space-between">{circ('openMenu', I('menu', 24, INK), 'Menú')}{EARN}{BT('toggle', '{{stSt}}', '<span style="{{stDot}}"></span>{{stTx}}')}</div>
<div style="width:100%;display:flex;align-items:center;gap:10px">{IF('plusOn', BT('plusTap', '{{plusSt}}', '<span class="mi" style="font-size:18px">{{plusIc}}</span>{{plusTx}}'))}{TUT}</div>{IF('mfoto', BT('toFoto', f'text-align:left;border:none;padding:13px 15px;border-radius:20px;background:#FEF3C7;color:#92400E;font-size:13.5px;line-height:1.4;font-weight:700;{SH}', '<b style="display:block;font-size:15px">Tienes algo pendiente</b>Necesitamos que vuelvas a subir: Foto del vehículo. Mientras tanto no puedes recibir solicitudes. <b>Subir foto</b>'))}{IF('mfin', f'<div role="status" style="padding:11px 15px;border-radius:20px;background:#0B3E91;color:#FFFFFF;font-size:13.5px;line-height:1.4;font-weight:700;{SH}">Terminó el horario de Moto Plus. Sigues en línea como Moto Express. Mañana desde las 6:00 puedes volver a Plus.</div>')}</div>'''

# ---- Abajo: avisos, mi ubicación y una sola barra según el estado ----
GO = BT('toggle', f'width:100%;height:56px;border:none;border-radius:28px;background:{B};color:#FFFFFF;font-size:17px;font-weight:800;display:flex;align-items:center;justify-content:center;gap:9px;box-shadow:0 6px 16px rgba(11,87,208,.35)', I('power_settings_new', 22, '#FFFFFF') + 'Ponerme en línea')
def card(icon, t, s, end='', h='noop', bg='#FFFFFF', ibg=SOFT, ic=B): return BT(h, f'width:100%;min-height:60px;border:none;border-radius:30px;background:{bg};padding:8px 14px 8px 10px;display:flex;align-items:center;gap:12px;text-align:left;color:{INK};{SH}', f'<span style="width:42px;height:42px;flex:none;border-radius:21px;background:{ibg};display:flex;align-items:center;justify-content:center">{I(icon, 24, ic)}</span><span style="flex:1;min-width:0;display:flex;flex-direction:column;gap:2px"><span style="font-size:16px;font-weight:900">{t}</span><span style="font-size:13px;line-height:1.3;color:{MUT}">{s}</span></span>{end}')
CHEV = I('chevron_right', 24, MUT)
# «Buscando viajes» en movimiento: el círculo es un radar que gira y suelta ondas, los puntos aparecen uno a uno y una rayita recorre el borde de abajo
RADAR = f'<span aria-hidden="true" style="position:relative;width:42px;height:42px;flex:none"><span class="bvo" style="position:absolute;inset:0;border-radius:21px;background:rgba(11,87,208,.22)"></span><span style="position:absolute;inset:0;border-radius:21px;background:{SOFT};overflow:hidden"><span style="position:absolute;inset:9px;box-sizing:border-box;border:1.5px solid rgba(11,87,208,.3);border-radius:50%"></span><span class="bvg" style="position:absolute;inset:0;border-radius:21px;background:conic-gradient(rgba(11,87,208,0) 0 58%,rgba(11,87,208,.6) 100%)"></span><span style="position:absolute;left:17px;top:17px;width:8px;height:8px;border-radius:4px;background:{B}"></span></span></span>'
PUNTOS = '<span aria-hidden="true">' + ''.join(f'<span class="bvp{d}">.</span>' for d in (1, 2, 3)) + '</span>'
RAYA = f'<span aria-hidden="true" style="position:absolute;left:28px;right:28px;bottom:0;height:3px;border-radius:2px;background:{SOFT};overflow:hidden"><span class="bvr" style="position:absolute;left:0;top:0;width:38%;height:3px;border-radius:2px;background:{B}"></span></span>'
SEARCH = BT('openList', f'position:relative;width:100%;min-height:62px;border:none;border-radius:30px;background:#FFFFFF;padding:8px 14px 10px 10px;display:flex;align-items:center;gap:12px;text-align:left;color:{INK};{SH}', RADAR + f'<span style="flex:1;min-width:0;display:flex;flex-direction:column;gap:2px"><span style="font-size:16px;font-weight:900">Buscando viajes{PUNTOS}</span><span style="font-size:13px;line-height:1.3;color:{MUT}">Ver solicitudes activas</span></span>{CHEV}{RAYA}')
COUNT = f'<span style="min-width:32px;height:32px;box-sizing:border-box;padding:0 9px;border-radius:16px;background:{B};color:#FFFFFF;font-size:15px;font-weight:900;display:flex;align-items:center;justify-content:center">{{{{count}}}}</span>'
RAIN = IF('rain', f'<div style="padding:9px 14px 9px 11px;border-radius:20px;background:#0B3E91;{SH}display:flex;align-items:center;gap:8px;font-size:13px;font-weight:700;line-height:1.3;color:#FFFFFF">' + I('water_drop', 18, '#FFFFFF') + 'Está lloviendo en Trinidad. Maneja con precaución.</div>')
# la aguja gira con el mapa: la punta roja marca el norte
NEEDLE = '<svg aria-hidden="true" width="22" height="28" viewBox="0 0 22 28" style="{{needle}}"><path d="M11 28L22 14H0z" fill="#9CA3AF"></path><path d="M11 0L22 14H0z" fill="#E5483B"></path></svg>'
BOTTOM = f'''<div class="pass" style="position:absolute;left:12px;right:12px;bottom:100px;z-index:3;display:flex;flex-direction:column;gap:10px">
<div class="pass" style="display:flex;align-items:flex-end;gap:10px"><div class="pass" style="flex:1;min-width:0;display:flex;flex-direction:column;gap:10px">{RAIN}{SEG}</div><div class="pass" style="display:flex;flex-direction:column;gap:10px">{ZOOM}{circ('north', NEEDLE, '{{northTx}}')}{circ('noop', I('my_location', 24, INK), 'Mi ubicación')}</div></div>
{IF('ad', f'<div style="position:relative;border-radius:24px;background:#0B3E91;color:#FFFFFF;padding:16px 56px 16px 18px;{SH}display:flex;flex-direction:column;gap:3px"><span style="font-size:12px;font-weight:700;color:#E6EEFC">Anuncio</span><span style="font-size:18px;line-height:1.2;font-weight:900">Aquí va el anuncio del panel</span><span style="font-size:13px;color:#E6EEFC">Imagen o video, para tu ciudad.</span>' + BT('adNo', 'position:absolute;right:6px;top:6px;width:44px;height:44px;border:none;border-radius:22px;background:transparent;padding:0', I('close', 22, '#FFFFFF'), 'aria-label="Cerrar anuncio"') + '</div>')}
{IF('sched', f'<div style="border-radius:24px;background:#FFFFFF;{SH}padding:16px;display:flex;flex-direction:column;gap:6px"><span style="font-size:13px;font-weight:900;color:{B}">PROGRAMADO · 17:30</span><span style="font-size:19px;font-weight:900">Viaje programado aceptado</span><span style="font-size:14px;font-weight:700">18 de Septiembre con Sotomayor → Vivar con Serrano</span><span style="font-size:14px">Precio fijo $ 2.800</span><span style="font-size:13px;line-height:1.4;color:{MUT}">No recibirás otras solicitudes hasta entonces. El viaje se activará 3 minutos antes.</span><span style="margin-top:4px;min-height:48px;border-radius:24px;background:#E5E7EB;color:#4B5563;font-size:15px;font-weight:800;display:flex;align-items:center;justify-content:center">Aún no puedes iniciar el viaje</span>' + BT('schedNo', 'min-height:48px;border:1px solid #D1D5DB;border-radius:24px;background:#FFFFFF;font-size:15px;font-weight:800;color:#111827', 'Liberar viaje') + '</div>')}
{HORAS}
{IF('isOff', GO, 'true')}
{IF('isOnFree', IF('noReq', SEARCH, 'true') + IF('hasReq', card('inbox', 'Solicitudes', 'Toca para verlas todas', COUNT + CHEV, 'openList')))}
{IF('isPend', card('hourglass_top', 'Aprobación pendiente', 'Ya recibimos tu solicitud. Te avisaremos cuando tu perfil esté listo.', CHEV).replace('border-radius:30px', 'border-radius:24px'))}
</div>'''

# ---- Barra inferior flotante ----
from paginas import NAV

# ---- Resumen de hoy: sale de la cápsula de ganancias ----
def col(t, v, x=''): return f'<span style="flex:1;min-width:0;display:flex;flex-direction:column;gap:10px"><span style="font-size:13px;color:#4B5563">{t}</span><span style="font-size:27px;line-height:1.1;font-weight:800;white-space:nowrap">{v}</span>{x}</span>'
SUM = IF('sum', BT('closeSum', 'position:absolute;inset:0;width:100%;border:none;padding:0;background:transparent;z-index:5', '', 'aria-label="Cerrar resumen"') + '<div role="dialog" aria-label="Resumen de hoy" style="position:absolute;left:14px;right:14px;top:22px;z-index:6;background:#FFFFFF;border:1px solid #E5E7EB;border-radius:28px;box-shadow:0 12px 30px rgba(0,0,0,.28);padding:12px 16px;box-sizing:border-box">'
  + '<div style="display:flex;align-items:center;min-height:48px"><span style="flex:1;font-size:20px;font-weight:800">Resumen de hoy</span>' + BT('hide', 'width:48px;height:48px;border:none;background:transparent;padding:0;display:flex;align-items:center;justify-content:center', '<span class="mio" style="font-size:24px;color:#111827">{{eye}}</span>', 'aria-label="{{eyeTx}}"') + '</div>'
  + '<div style="height:1px;background:#E5E7EB;margin:14px 0 22px"></div><div style="display:flex;gap:16px">' + col('Viajes completados', '{{trips}}', '<span style="font-size:11px;color:#4B5563;margin-top:-2px">Entregas completadas: 2</span>') + col('Ganancias', '{{amount}}') + '</div>'
  + BT('toEarn', 'margin-top:22px;width:100%;border:none;background:transparent;padding:12px 2px;display:flex;align-items:center;text-align:left', '<span style="flex:1;font-size:13px;font-weight:600;color:#4B5563">Ver detalle diario y semanal</span>' + I('arrow_forward', 20, INK)) + '</div>')

# ---- Menú ----
SOCIAL = ''.join(f'<img alt="{n}" src="{asset("assets/social/"+n.lower()+".png","png")}" style="width:28px;height:28px;border-radius:8px">' for n in ('TikTok', 'Facebook', 'Instagram'))
def tile(h, icon, t, s, x=''): return BT(h, f'position:relative;min-height:124px;border:none;border-radius:22px;background:#FFFFFF;padding:14px;display:flex;flex-direction:column;align-items:flex-start;text-align:left;color:{INK}', f'<span style="width:44px;height:44px;border-radius:14px;background:{SOFT};display:flex;align-items:center;justify-content:center">{I(icon, 25, B)}</span><span style="margin-top:auto;padding-top:10px;font-size:16.5px;font-weight:900">{t}</span><span style="margin-top:2px;font-size:12.5px;line-height:1.3;color:{MUT}">{s}</span>{x}')
def fila(h, icon, t, s, top='1px solid #E5E7EB'): return BT(h, f'width:100%;min-height:64px;border:none;border-top:{top};background:transparent;padding:8px 12px 8px 14px;display:flex;align-items:center;gap:13px;text-align:left;color:{INK}', f'<span style="width:40px;height:40px;flex:none;border-radius:13px;background:{SOFT};display:flex;align-items:center;justify-content:center">{I(icon, 23, B)}</span><span style="flex:1;min-width:0;display:flex;flex-direction:column;gap:1px"><span style="font-size:15.5px;font-weight:800">{t}</span><span style="font-size:12.5px;line-height:1.3;color:{MUT}">{s}</span></span>{CHEV}')
# Rediseño pedido por el propietario (2026-12-22): lo más usado en cuadros, lo demás en una lista y sin perder ninguna opción
MENU = IF('menu', BT('closeMenu', 'position:absolute;inset:0;width:100%;border:none;padding:0;background:rgba(17,24,39,.45);z-index:7', '', 'aria-label="Cerrar menú"') + '<div role="dialog" aria-label="Menú" class="nosb" style="position:absolute;left:0;right:0;bottom:0;max-height:94%;overflow-y:auto;z-index:8;background:#F1F3F6;border-radius:28px 28px 0 0;padding:10px 16px 18px;box-sizing:border-box;display:flex;flex-direction:column;gap:12px">'
  + '<span style="flex:none;align-self:center;width:44px;height:5px;border-radius:3px;background:#D1D5DB"></span>'
  + f'<div style="display:flex;align-items:center;gap:13px;padding:2px 0 2px 4px"><span style="width:52px;height:52px;flex:none;border-radius:26px;background:{B};display:flex;align-items:center;justify-content:center;color:#FFFFFF;font-size:19px;font-weight:900" role="img" aria-label="Foto del conductor">DR</span><span style="flex:1;min-width:0;display:flex;flex-direction:column;gap:2px"><span style="font-size:20px;line-height:1.15;font-weight:900">Modo Conductor</span><span style="font-size:14px;color:{MUT}">Viajes</span></span>' + BT('closeMenu', 'width:44px;height:44px;border:none;border-radius:22px;background:#E5E7EB;padding:0;display:flex;align-items:center;justify-content:center', I('close', 23, INK), 'aria-label="Cerrar"') + '</div>'
  + '<div style="display:grid;grid-template-columns:1fr 1fr;gap:10px">' + tile('toRet', 'flag', 'Retos', 'Inscríbete y revisa tu progreso') + tile('toRef', 'people_alt', 'Referidos', 'Invita a otro conductor') + tile('toTut', 'school', 'Tutoriales', 'Videos para aprender a usar Express', f'<span style="position:absolute;right:14px;top:14px;height:26px;padding:0 10px;border-radius:13px;background:#D92D20;color:#FFFFFF;font-size:12.5px;font-weight:800;display:flex;align-items:center">2 nuevos</span>') + tile('toEarn0', 'bar_chart', 'Ganancias', 'Tu detalle por día, semana y mes') + '</div>'
  + '<div style="border-radius:22px;background:#FFFFFF;overflow:hidden">' + fila('toCen', 'notifications', 'Centro Express', 'Avisos, chat y calificaciones', 'none') + fila('toPerm', 'checklist_rtl', 'Permisos y servicios', 'Qué está activo y qué falta activar') + fila('toFloat', 'layers', 'Ventana flotante', 'Burbuja fuera de la app') + '</div>'
  + BT('toMode', f'min-height:52px;border:1px solid #D1D5DB;border-radius:26px;background:#FFFFFF;color:{INK};font-size:16px;font-weight:800;display:flex;align-items:center;justify-content:center;gap:9px', I('swap_horiz', 23, INK) + 'Cambiar de modo')
  + f'<div style="display:flex;align-items:center;justify-content:center;gap:16px;font-size:13px;font-weight:700;color:{MUT}">Síguenos<span style="display:flex;gap:16px">{SOCIAL}</span></div></div>')

# la brújula alterna «norte arriba» y «rumbo arriba»: gira el mapa, la aguja y la franja del punto azul
MAPN = MAP.replace('<!--ruta-->', ROUTE).replace('width:0;height:0;transform:rotate(-8deg)', 'width:0;height:0;{{turn}}', 1).replace(ME, IF('meOn', '<div style="position:absolute;{{mePos}}{{meTurn}}">' + ME + '</div>', 'true') + IF('navOn', NAVME), 1)
HTML = MAPN + IF('isHome', TOP + BOTTOM + NAV, 'true') + SUM + MENU + INFO
STEPS = [('off', '1. Inicio · fuera de línea'), ('on', '1b. En línea, buscando viajes'), ('quiet', '1c. En línea, poco movimiento'), ('req', '1d. Llegaron solicitudes'), ('sum', '1e. Resumen de hoy'), ('menu', '1f. Menú'), ('plus', '1h. Modo Express y Modo Plus (moto)'), ('rain', '1i. Está lloviendo'), ('pend', '1j. Aprobación pendiente'), ('h_sched', '1k. Viaje programado aceptado'), ('h_ad', '1l. Anuncio del panel')]
CSS = ('@keyframes zP{50%{opacity:.7}}.zp{animation:zP 2.2s ease-in-out infinite}'
  '@keyframes bvg{to{transform:rotate(360deg)}}.bvg{animation:bvg 2s linear infinite}'
  '@keyframes bvo{0%{transform:scale(1);opacity:1}80%,100%{transform:scale(1.4);opacity:0}}.bvo{animation:bvo 2s ease-out infinite}'
  + ''.join(f'@keyframes bvp{n}{{0%,{n * 20 - 10}%{{opacity:0}}{n * 20}%,90%{{opacity:1}}100%{{opacity:0}}}}.bvp{n}{{animation:bvp{n} 1.8s linear infinite}}' for n in (1, 2, 3)) +
  '@keyframes bvr{from{transform:translateX(-100%)}to{transform:translateX(264%)}}.bvr{animation:bvr 1.8s ease-in-out infinite}'
  '@media (prefers-reduced-motion:reduce){.zp,.bvg,.bvo,.bvp1,.bvp2,.bvp3,.bvr{animation:none}}')

JS = r"""
    const base = { bs: null, adi: null, zgo: null, h: null, hex: null, ai: false, bl: null, tour: null, mfin: false, foto: false, fo: null, tr: 0, cco: false, solo: null, rt: null, rp: 0, rid: null, sv: null, n: 0, nav: false, ov: false, dl: null, up: false, vr: null, val: '', err: '', star: 0, sos: false, lock: false, w: 300, jb: null, fare: null, rs: null, svt: null, out: null, kill: false, nobub: false, job: null, ask: null, wait: false, list: false, manual: false, toast: null, sec: null, sec1: null, on: false, pend: false, req: 0, quiet: false, sum: false, menu: false, rate: false, plus: 0, rain: false, hid: false, dn: null, pg: null, sh: null, ws: null, per: null, bar: null, all10: false, dw: false, tb: null, acp: false, sched: false, ad: false, cod: '', cc: '+56', rfc: '', txt: '', sent: '', enr: false, mic: false, asked: false, con2: false, noqr: false, acc: null, ct: null, flt: null, it: null, amt: '', mt: null, qrok: false, from: null, faq: null, plan: null, wrd: '', nm: 'Diego Rojas', ph: '9 5555 0100', own: 'Diego Rojas', bank: 'BancoEstado', num: '123456789', ci: '12345678-9', c1: 'Honda', c2: 'CB190R', c3: 'KLRT-45', c4: 'Negra', c5: '2022', n1: 'Jorge Rojas', n2: '+56 9 5555 0102' };
    const jumps = { off: {}, on: { on: true }, req: { on: true, req: 4 }, quiet: { on: true, quiet: true }, sum: { on: true, sum: true }, menu: { menu: true }, plus: { on: true, plus: 1 }, rain: { on: true, rain: true }, pend: { pend: true }, h_sched: { on: true, sched: true }, h_ad: { on: true, ad: true } };
    const pill = (bg, fg) => 'height:44px;border:none;border-radius:22px;padding:0 15px 0 12px;display:flex;align-items:center;gap:5px;white-space:nowrap;font-family:inherit;font-size:14px;font-weight:900;cursor:pointer;box-shadow:0 3px 12px rgba(17,24,39,.18);background:' + bg + ';color:' + fg;
    const live = st.on && !st.pend;
    Object.assign(v, {
      isOn: live, isOnFree: live && !st.sched, sched: live && !!st.sched, ad: !!st.ad, adNo: () => set({ ad: false }), schedNo: () => set({ sched: false }), isOff: !st.on && !st.pend, isPend: st.pend, noReq: !st.req, hasReq: !!st.req, count: String(st.req), quiet: st.quiet, busy: !st.quiet, rain: st.rain, rate: st.rate, sum: st.sum, menu: st.menu,
      amount: st.hid ? '••••' : '$ 18.400', trips: '6', eye: st.hid ? 'visibility_off' : 'visibility', eyeTx: st.hid ? 'Mostrar ganancias' : 'Ocultar ganancias',
      stTx: st.pend ? 'Pendiente' : live ? 'En línea' : 'Fuera de línea',
      lh: 0, lv: -90,
      turn: 'transition:transform .3s ease;transform:rotate(' + (st.north ? 0 : -8) + 'deg)', meTurn: 'transition:transform .3s ease;transform:rotate(' + (st.north ? 8 : 0) + 'deg)', needle: 'transition:transform .3s ease;transform:rotate(' + (st.north ? 0 : -8) + 'deg)',
      north: () => set({ north: !st.north }), northTx: st.north ? 'Brújula: cambiar a rumbo arriba' : 'Brújula: cambiar a norte arriba',
      center: 'position:absolute;left:50%;top:392px;width:0;height:0',
      stDot: 'width:9px;height:9px;flex:none;border-radius:5px;background:' + (live ? '#FFFFFF' : '#6B7280'),
      stSt: 'height:44px;border:none;border-radius:22px;padding:0 13px;display:flex;align-items:center;gap:7px;white-space:nowrap;font-family:inherit;font-weight:900;cursor:pointer;font-size:' + (live ? 14 : 12.5) + 'px;box-shadow:0 3px 12px rgba(17,24,39,.18);background:' + (live ? '#0F7A37' : '#FFFFFF') + ';color:' + (live ? '#FFFFFF' : '#111827'),
      plusOn: live && !!st.plus, plusTx: st.plus === 2 ? 'Modo Plus' : 'Modo Express', plusIc: st.plus === 2 ? 'beach_access' : 'two_wheeler', plusSt: st.plus === 2 ? pill('#0B57D0', '#FFFFFF') : pill('#F5C451', '#3A2A00'), plusTap: () => set({ plus: 3 - st.plus }),
      toggle: () => { if (!st.pend) set({ on: !st.on, req: 0, rate: false, quiet: false, plus: 0, rain: false }); },
      openSum: () => set({ sum: true }), closeSum: () => set({ sum: false }), hide: () => set({ hid: !st.hid }), openMenu: () => set({ menu: true }), closeMenu: () => set({ menu: false }), noop: () => {},
    });
    v.mfin = live && !!st.mfin;
    v.mfoto = live && !!st.foto; v.toFoto = () => set({ sh: 'bl', bl: 'foto' });
    const homeCur = st.menu ? 'menu' : st.sum ? 'sum' : st.pend ? 'pend' : !st.on ? 'off' : st.sched ? 'h_sched' : st.ad ? 'h_ad' : st.rain ? 'rain' : st.plus ? 'plus' : st.quiet ? 'quiet' : st.req ? 'req' : 'on';
"""
