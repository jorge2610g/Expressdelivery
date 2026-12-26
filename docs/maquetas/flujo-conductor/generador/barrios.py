"""El mapa de barrios de la pantalla 12, con los datos de Iquique, sobre el mapa base de Mapbox.
Junta los archivos de barrios/ en un solo script que va dentro del prototipo: window.ExpressBarrios(elemento) lo monta.
barrios/base/ guarda las capturas de Mapbox GL v3.9.4 (streets-v12, y dark-v11 con paintDark de web/index.html) y la
caja que cubre cada una."""
import base64, json, os
D = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'barrios')
def _l(n): return open(os.path.join(D, n), encoding='utf-8').read()
def _svg(d, x=''): return f'<svg viewBox="0 0 24 24"{x}>{d}</svg>'
def _nav(i, t, on=''): return f'<span{on}>{_svg(i)}{t}</span>'
def _paso(t, s): return f'<div><b>{t}</b><span>{s}</span></div>'
PLANTILLA = ('<div class="phone">'
  '<canvas tabindex="0" role="img" aria-label="Mapa de Iquique: dónde piden y qué barrios pagan adicional"></canvas>'
  '<button class="ui rnd menu" data-ui aria-label="Menú">' + _svg('<path d="M4 7h16M4 12h16M4 17h16"/>') + '</button>'
  '<div class="ui money" data-ui><b>$ 18.400</b><span>hoy</span>' + _svg('<path d="M6 9l6 6 6-6"/>') + '</div>'
  '<div class="ui online" data-ui><i></i>En línea</div>'
  '<div class="ui tema" data-ui role="group" aria-label="Modo de la pantalla"><button data-modo="claro">Claro</button><button data-modo="oscuro">Oscuro</button></div>'
  '<div class="bottom"><div class="row"><button class="ui seg play" data-ui data-play>▶ Ver cómo funciona</button>'
  '<div class="side"><div class="ui zoom" data-ui><button data-z="1" aria-label="Acercar el mapa">' + _svg('<path d="M12 5v14M5 12h14"/>') + '</button><button data-z="-1" aria-label="Alejar el mapa">' + _svg('<path d="M5 12h14"/>') + '</button></div>'
  '<button class="ui rnd north" data-ui aria-label="Brújula: el norte está arriba">' + _svg('<path d="M12 2.500l4.600 9.500H7.400z" fill="#E5483D"/><path d="M12 21.500L7.400 12h9.200z" fill="#A7B1C0"/>', ' style="stroke:none"') + '</button>'
  '<button class="ui rnd loc" data-ui aria-label="Ir a mi ubicación">' + _svg('<circle cx="12" cy="12" r="7"/><circle cx="12" cy="12" r="2.600" fill="currentColor"/><path d="M12 2v3M12 19v3M2 12h3M19 12h3"/>') + '</button></div></div>'
  '<section class="ui card" data-ui><div class="head"><div style="min-width:0"><h2 aria-live="polite"></h2><p></p></div><button class="q" data-ayuda aria-label="Cómo funcionan los adicionales">?</button></div>'
  '<div class="bands" role="group" aria-label="Hora"></div>'
  '<div class="counts" aria-live="polite"><span><i class="req"></i>Pidiendo ahora <b data-ask>0</b></span><span><i class="drv"></i>Conductores libres <b data-free>0</b></span></div>'
  '<div class="simbar"><div class="prog"><i></i><i></i><i></i><i></i><i></i></div><button data-exit aria-label="Salir de la demostración">Salir</button></div></section>'
  '<nav class="ui" data-ui aria-label="Secciones">'
  + _nav('<path d="M4 4h7v9H4zM13 4h7v5h-7zM13 11h7v9h-7zM4 15h7v5H4z" fill="currentColor" stroke="none"/>', 'Inicio', ' class="on"')
  + _nav('<path d="M4 12a8 8 0 1 0 2.500-5.800L4 8.500M4 4v4.500h4.500M12 8v4.500l3 2"/>', 'Historial')
  + _nav('<path d="M6 20v-9M12 20V5M18 20v-6" stroke-width="3"/>', 'Ganancias')
  + _nav('<rect x="3" y="5" width="18" height="14" rx="3"/><path d="M15 10h6v4h-6a2 2 0 0 1 0-4z"/>', 'Billetera')
  + _nav('<circle cx="12" cy="8" r="3.600"/><path d="M5 20c.8-4 3.600-5.500 7-5.500s6.200 1.500 7 5.500"/>', 'Perfil')
  + '</nav></div><div class="attr"><img class="logo" alt="Mapbox" src="LOGO">© Mapbox © OpenStreetMap</div>'
  '<div class="ayuda" hidden><button class="velo" data-cerrar aria-label="Cerrar"></button><div class="hoja" role="dialog" aria-label="Cómo funcionan los adicionales"><h3>Cómo funcionan los adicionales</h3>'
  + _paso('El azul muestra dónde piden', 'Si en un barrio faltan conductores, el adicional se enciende solo; cuando llegan, se apaga. También puede haber horarios fijos.')
  + _paso('Precio fijo y ofertados', 'Cuenta en los dos. Si en un barrio coinciden horario y demanda, se paga el mayor, no la suma.')
  + _paso('Cuenta dónde recoges', 'Ganas el adicional del barrio donde sube el pasajero, no el de donde lo dejas.')
  + _paso('Van a tu billetera', 'Se pagan al terminar el viaje. No se pueden retirar: los usas en tu suscripción, comisiones y compras en Express.')
  + _paso('Tienen un tope', 'Hay un máximo por día. Al llegar, el mapa deja de ofrecerlos hasta mañana.')
  + '<button class="ok" data-cerrar>Entendido</button></div></div></div>')

def _fondos():
    def uri(n):
        with open(os.path.join(D, 'base', n + '.webp'), 'rb') as f:
            return 'data:image/webp;base64,' + base64.b64encode(f.read()).decode()
    return json.dumps({m: {n: uri(f'{n}-{m}') for n in ('lejos', 'medio', 'cerca')} for m in ('claro', 'oscuro')})

def script():
    motor = _l('motor.js').replace('/*DATOS*/null', _l('iquique.json').strip())
    fondos = 'const FONDOS=' + _fondos() + ';\nconst CAJAS=' + _l('base/cajas.json').strip() + ';'
    partes = [motor, fondos, _l('dibujo.js'), _l('etiquetas.js'), _l('vista.js'), _l('sim.js'), _l('montaje.js')]
    return ('window.ExpressBarrios=function(root){"use strict";let dead=false;const PLANTILLA=' + json.dumps(PLANTILLA.replace('LOGO', _l('base/mapbox-logo.txt').strip().replace('"', "'")), ensure_ascii=False) + ';\n'
            + '\n'.join(partes) + '\n};')

CSS = _l('barrios.css')
