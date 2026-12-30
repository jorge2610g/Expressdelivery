import json, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from vehiculos import MOTO, ECON, PLUS
import pedidos
import soporte
import lugares
import beneficios
import perfil
import pagos
import cuenta
import registro
import vehdoc
import esqueletos
import efectos
import portada
import inicio4
import cerca
import en_curso
import precio
import sin_destino
import arranque
import llamada
import lejos
from arranque import tile
VEH=[MOTO(), ECON(), PLUS()]
root=os.path.join(os.path.dirname(os.path.abspath(__file__)),'..','proyecto')
BLUE='#0B57D0'
ICON = {
 'search':'<circle cx="11" cy="11" r="7"></circle><path d="M20 20l-4-4"></path>',
 'home':'<path d="M3 11l9-7 9 7v9a1 1 0 0 1-1 1h-5v-6h-6v6H4a1 1 0 0 1-1-1z"></path>',
 'work':'<rect x="3" y="7" width="18" height="13" rx="2"></rect><path d="M9 7V5h6v2"></path>',
 'gift':'<rect x="3" y="9" width="18" height="12" rx="2"></rect><path d="M3 13h18M12 9v12M12 9c-2-4-6-4-6-1s6 1 6 1zm0 0c2-4 6-4 6-1s-6 1-6 1z"></path>',
 'clock':'<circle cx="12" cy="12" r="9"></circle><path d="M12 7v5l3 2"></path>',
 'chev':'<path d="M9 6l6 6-6 6"></path>',
 'back':'<path d="M19 12H5M11 6l-6 6 6 6"></path>',
 'pin':'<path d="M12 21s-7-6.2-7-11.5A7 7 0 0 1 19 9.5C19 14.8 12 21 12 21z"></path><circle cx="12" cy="9.5" r="2.5"></circle>',
 'target':'<circle cx="12" cy="12" r="8"></circle><path d="M12 2v4M12 18v4M2 12h4M18 12h4"></path>',
 'swap':'<path d="M7 4v16M3 8l4-4 4 4M17 20V4M13 16l4 4 4-4"></path>',
 'cash':'<rect x="2" y="6" width="20" height="12" rx="2"></rect><circle cx="12" cy="12" r="3"></circle>',
 'loc':'<circle cx="12" cy="12" r="7"></circle><circle cx="12" cy="12" r="2.5"></circle><path d="M12 2v3M12 19v3M2 12h3M19 12h3"></path>',
}
def ic(name,size=22,color='#111827',w=2):
    return f'<svg aria-hidden="true" width="{size}" height="{size}" viewBox="0 0 24 24" fill="none" stroke="{color}" stroke-width="{w}" stroke-linecap="round" stroke-linejoin="round" style="flex:none">{ICON[name]}</svg>'
def moto(x,y,r):
    return f'<svg aria-hidden="true" width="26" height="26" viewBox="0 0 24 24" style="position:absolute;left:{x}px;top:{y}px;transform:rotate({r}deg)"><circle cx="6" cy="16" r="3.2" fill="none" stroke="#0B3E91" stroke-width="2"></circle><circle cx="18" cy="16" r="3.2" fill="none" stroke="#0B3E91" stroke-width="2"></circle><path d="M6 16l5-6h4l3 6M11 10l-2-3h-2" fill="none" stroke="{BLUE}" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"></path></svg>'
MAP = f'''<div aria-hidden="true" style="position:absolute;inset:0;background:#ECEEF1;overflow:hidden"><div style="{{{{mapPan}}}}">
<div style="position:absolute;left:-700px;top:-700px;width:1770px;height:2250px;background-image:linear-gradient(90deg, transparent 0 96px, #FFFFFF 96px 104px, transparent 104px), linear-gradient(0deg, transparent 0 116px, #FFFFFF 116px 124px, transparent 124px);background-size:180px 190px;opacity:0.85"></div>
<div style="position:absolute;left:-120px;top:420px;width:240px;height:520px;border-radius:50%;background:#CFE3F5"></div>
<div style="position:absolute;left:-600px;top:150px;width:1600px;height:14px;background:#FFFFFF;transform:rotate(-10deg)"></div>
<div style="position:absolute;left:-600px;top:330px;width:1600px;height:12px;background:#FFFFFF;transform:rotate(-6deg)"></div>
<div style="position:absolute;left:-600px;top:520px;width:1600px;height:16px;background:#FFFFFF;transform:rotate(4deg)"></div>
<div style="position:absolute;left:150px;top:-700px;width:12px;height:2200px;background:#FFFFFF;transform:rotate(7deg)"></div>
<div style="position:absolute;left:250px;top:-700px;width:10px;height:2200px;background:#FFFFFF;transform:rotate(-12deg)"></div>
<div style="position:absolute;left:320px;top:-700px;width:14px;height:2200px;background:#F6D58E;transform:rotate(14deg)"></div>
{moto(90,120,20)}{moto(190,150,-30)}{moto(70,260,60)}{moto(290,230,30)}{moto(-120,60,10)}{moto(470,330,-20)}{moto(200,-160,40)}{moto(120,620,-10)}
</div></div>'''
# Punto de partida: cuadras de 100 m (110 px), giradas 8 grados. La persona está en (0,0), dentro de una cuadra.
PK_S, PK_X, PK_Y, PK_A = 110, -62, -40, -8
def pk_map():
    import math
    b=''.join(f'<rect x="{PK_X+PK_S*i+9}" y="{PK_Y+PK_S*j+9}" width="92" height="92" rx="5" fill="#E3E7EC"></rect>'+''.join(f'<rect x="{PK_X+PK_S*i+14+k%3*29}" y="{PK_Y+PK_S*j+(14 if k<3 else 58)}" width="25" height="{[36,30,38,34,38,31][(k+i+j)%6]}" rx="2" fill="#D3D9E1"></rect>' for k in range(6)) for i in range(-5,6) for j in range(-6,7))
    n=''.join(f'<text x="{PK_X+PK_S*i+27.5}" text-anchor="middle" y="{PK_Y+PK_S*j+3.5}" font-size="8.5" font-family="Roboto,sans-serif" fill="#4B5563">{h}</text>' for j,h in zip(range(-3,4),PK_H) for i in (-3,-1,1,3))
    n+=''.join(f'<text transform="translate({PK_X+PK_S*i+3.5} {PK_Y+PK_S*j+82.5}) rotate(-90)" text-anchor="middle" font-size="8.5" font-family="Roboto,sans-serif" fill="#4B5563">{h}</text>' for i,h in zip(range(-3,4),PK_V) for j in (-3,-1,1,3))
    d=''
    for i in range(-3,4):
        for j in range(-3,4):
            for x,y in ((0,0),(.5,0),(0,.5)):
                X=PK_X+PK_S*(i+x); Y=PK_Y+PK_S*(j+y)
                if math.hypot(X,Y)<=220: d+=f'<circle cx="{X:g}" cy="{Y:g}" r="5.5" fill="#FFFFFF" stroke="{BLUE}" stroke-width="2.5"></circle>'
    return f'<svg aria-hidden="true" width="2" height="2" viewBox="0 0 2 2" style="position:absolute;left:0;top:0;overflow:visible"><g transform="rotate({PK_A})">{b}{n}</g><circle cx="0" cy="0" r="220" fill="rgba(11,87,208,0.05)" stroke="rgba(11,87,208,0.45)" stroke-width="1.5" stroke-dasharray="5 5"></circle><g transform="rotate({PK_A})">{d}</g></svg>'
PK_H=['Tarapacá','Thompson','Serrano','Pérez Canto','San Martín','Bolívar','Sotomayor']
PK_V=['Labbé','Ramírez','Vivar','B. Arana','Amunátegui','Martínez','Fernández']
TILE_D={'ride':'M5 17h14l-1.5-6a2 2 0 0 0-2-1.5h-7a2 2 0 0 0-2 1.5zM7 17v2M17 17v2','restaurants':'M7 3v8M5 3v5a2 2 0 0 0 4 0V3M7 11v10M17 3c-2 1-3 4-3 7h3v11','delivery':'M3 7l9-4 9 4v10l-9 4-9-4zM3 7l9 4 9-4M12 11v10','markets':'M3 4h2l2.4 11h10.8L21 7H6'}
TAB_D={'home':'M3 11l9-7 9 7v9a1 1 0 0 1-1 1h-5v-6h-6v6H4a1 1 0 0 1-1-1z','wallet':'M3 6h18v13H3zM3 10h18M16 15h2','history':'M12 3a9 9 0 1 0 0 18 9 9 0 0 0 0-18zM12 7v5l3 2','profile':'M12 4a4 4 0 1 0 0 8 4 4 0 0 0 0-8zM4 21c1.5-4 4.5-6 8-6s6.5 2 8 6'}
def row(icon,name,addr,handler):
    return f'<button type="button" onClick="{{{{{handler}}}}}" style="min-height:56px;border:none;border-bottom:1px solid #F0F1F3;background:transparent;display:flex;align-items:center;gap:14px;padding:6px 2px;cursor:pointer;text-align:left;width:100%"><span style="width:38px;height:38px;flex:none;border-radius:19px;background:#F1F3F6;display:flex;align-items:center;justify-content:center">{ic(icon,18)}</span><span style="display:flex;flex-direction:column;gap:2px;min-width:0;flex:1"><span style="font-size:15px;font-weight:600">{name}</span><span style="font-size:13px;color:#4B5563;white-space:nowrap;overflow:hidden;text-overflow:ellipsis">{addr}</span></span>{ic("chev",18,"#6B7280")}</button>'
def tab(key,label):
    return f'<button type="button" onClick="{{{{tab_{key}}}}}" aria-current="{{{{cur_{key}}}}}" style="{{{{tabStyle_{key}}}}}"><svg aria-hidden="true" width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="{{{{tabColor_{key}}}}}" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="{TAB_D[key]}"></path></svg><span style="{{{{tabLabel_{key}}}}}">{label}</span></button>'
def backbtn(handler,label='Volver',pos='left:14px;top:20px'):
    return f'<button type="button" onClick="{{{{{handler}}}}}" aria-label="{label}" style="position:absolute;{pos};width:52px;height:52px;border-radius:26px;border:none;background:#FFFFFF;box-shadow:0 4px 12px rgba(17,24,39,0.16);display:flex;align-items:center;justify-content:center;cursor:pointer;z-index:3">{ic("back",22,"#111827",2.2)}</button>'
SHEET='position:absolute;left:0;right:0;bottom:0;background:#FFFFFF;border-radius:28px 28px 0 0;box-shadow:0 -6px 24px rgba(17,24,39,0.14);'
HANDLE='<div style="width:44px;height:5px;border-radius:3px;background:#D1D5DB;align-self:center"></div>'
BIGBTN=f'min-height:56px;border:none;border-radius:28px;background:{BLUE};color:#FFFFFF;font-size:17px;font-weight:700;cursor:pointer;width:100%'
ROUTE_SVG=f'''<svg aria-hidden="true" width="370" height="520" viewBox="0 0 370 520" style="position:absolute;left:0;top:0"><path d="M110 420 L110 330 L230 300 L250 190 L280 150" fill="none" stroke="{BLUE}" stroke-width="5" stroke-linecap="round" stroke-linejoin="round"></path><circle cx="110" cy="420" r="8" fill="#FFFFFF" stroke="{BLUE}" stroke-width="4"></circle><rect x="272" y="142" width="16" height="16" rx="3" fill="{BLUE}"></rect></svg>'''
def placeholder(title, text):
    return f'''<div style="position:absolute;inset:0;bottom:76px;background:#FFFFFF;padding:28px 20px;display:flex;flex-direction:column;gap:12px">
<p style="margin:0;font-size:26px;font-weight:800">{title}</p>
<div style="border:1px dashed #9CA3AF;border-radius:16px;padding:18px;font-size:14px;line-height:1.5;color:#374151">{text}</div></div>'''

STEPS=[*arranque.STEPS,('home','1. Inicio'),('homeone','1b. Inicio con un solo servicio activo'),('homesoon','1k. Restaurante y Súper «Muy pronto»'),('nocov','1q. Inicio sin cobertura'),('nosvc','1r. Inicio sin servicios activos'),('marketduo','1m. Ciudad solo con Restaurante y Súper'),*en_curso.STEPS,('map','2. Fija tu destino en el mapa'),('plan','3. Escribir la dirección (hoja que sube)'),('route','4. Tu ruta y pedir'),('routemulti','4b. Tu ruta con varios servicios'),('routeoffer','4c. Tu ruta solo con precio ofertado (sin cupones)'),('routefirst','4d. Cupón de primer viaje puesto solo'),('routefree','4e. Viaje gratis con cupón (sin billetera)'),*precio.STEPS_PRECIO,('pickup','5. Punto de partida (hasta 200 m)'),('searching','6. Buscando conductor'),('offers','7. Ofertas de conductores'),*precio.STEPS_OFERTAS,('assigned','8. Conductor en camino'),('arrived','9. Tu conductor llegó (PIN)'),('ontrip','10. En viaje'),('done','11. Llegaste: total y calificar'),*sin_destino.STEPS,*llamada.steps(['','Llamada 1. ','Llamada 2. ','Llamada 3. ']),('schedule','Programar («Ahora»)'),('scheduled','Viaje programado (después de confirmar)'),('e_map','Envío 1. Dónde se entrega'),('e_route','Envío 2. Vehículo y precio'),('e_parcel','Envío 3. Datos del paquete'),('e_pickup','Envío 4. Punto de recogida'),('e_searching','Envío 5. Buscando repartidor'),('e_offers','Envío 6. Ofertas de repartidores'),('e_assigned','Envío 7. Repartidor camino a recoger'),('e_arrived','Envío 8. Repartidor en la recogida'),('e_ontrip','Envío 9. Paquete en camino'),('e_done','Envío 10. Entregado y calificar'),*pedidos.STEPS,('wallet','Billetera'),('history','Historial'),('historyone','Historial con un solo servicio activo'),('profile','Perfil'),*pagos.STEPS,*perfil.STEPS,*cuenta.STEPS,*registro.STEPS,*vehdoc.STEPS,*esqueletos.STEPS,*lugares.STEPS,*beneficios.STEPS,*soporte.STEPS,*lejos.STEPS_P]
steps_html=''.join(f'<button type="button" onClick="{{{{jump_{k}}}}}" style="{{{{stepStyle_{k}}}}}">{l}</button>' for k,l in STEPS)

TERMS = f'''<sc-if value="{{{{termsAsk}}}}" hint-placeholder-val="{{{{false}}}}"><div style="position:absolute;inset:0;z-index:20;background:rgba(17,24,39,0.55);display:flex;align-items:center;justify-content:center;padding:24px 20px;box-sizing:border-box;font-family:Roboto,sans-serif;color:#111827">
<div role="dialog" aria-modal="true" aria-label="Antes de enviar tu paquete" style="width:100%;max-height:100%;overflow-y:auto;background:#FFFFFF;border-radius:24px;padding:24px 20px 12px;box-sizing:border-box">
<span style="display:block;font-size:22px;font-weight:800">Antes de enviar tu paquete</span>
<div style="display:flex;gap:14px;padding:16px 0;border-bottom:1px solid #E5E7EB;"><span style="flex:none;width:44px;height:44px;border-radius:12px;background:#E6EEFC;color:{BLUE};display:flex;align-items:center;justify-content:center"><svg aria-hidden="true" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linejoin="round"><circle cx="12" cy="5" r="2.6"/><path d="M6 8h12l2.5 12h-17z"/></svg></span><div><span style="display:block;font-size:16px;font-weight:800">Máximo 10 kilos</span><span style="display:block;margin-top:3px;font-size:14px;line-height:1.42;color:#4B5563">El conductor solo puede llevar algo pequeño y fácil de cargar.</span></div></div>
<div style="display:flex;gap:14px;padding:16px 0;border-bottom:1px solid #E5E7EB;"><span style="flex:none;width:44px;height:44px;border-radius:12px;background:#E6EEFC;color:{BLUE};display:flex;align-items:center;justify-content:center"><span class="mi" aria-hidden="true" style="font-size:24px">description</span></span><div><span style="display:block;font-size:16px;font-weight:800">Qué puedes enviar</span><span style="display:block;margin-top:3px;font-size:14px;line-height:1.42;color:#4B5563">Documentos, llaves, ropa o una caja pequeña bien cerrada.</span></div></div>
<div style="display:flex;gap:14px;padding:16px 0;"><span style="flex:none;width:44px;height:44px;border-radius:12px;background:#FEF2F2;color:#D92D20;display:flex;align-items:center;justify-content:center"><span class="mi" aria-hidden="true" style="font-size:24px">block</span></span><div><span style="display:block;font-size:16px;font-weight:800">Está prohibido enviar</span><span style="display:block;margin-top:3px;font-size:14px;line-height:1.42;color:#4B5563">Drogas, armas, explosivos, productos inflamables o cualquier cosa ilegal.</span></div></div>
<button type="button" role="checkbox" aria-checked="{{{{termsChecked}}}}" onClick="{{{{toggleTerms}}}}" style="width:100%;display:flex;gap:12px;align-items:flex-start;text-align:left;border:none;border-radius:14px;background:#F1F3F6;padding:14px;margin:4px 0 16px;font-size:14px;line-height:1.42;font-weight:600;color:#111827;font-family:inherit;cursor:pointer"><span style="{{{{termsBoxStyle}}}}"><span class="mi" aria-hidden="true" style="font-size:18px">check</span></span><span>Acepto las condiciones: mi paquete pesa 10 kilos o menos y no lleva nada prohibido.</span></button>
<button type="button" aria-disabled="{{{{termsOff}}}}" onClick="{{{{acceptTerms}}}}" style="{{{{termsBtnStyle}}}}">Aceptar y continuar</button>
<button type="button" onClick="{{{{leaveTerms}}}}" style="width:100%;height:44px;margin-top:4px;border:none;background:transparent;color:{BLUE};font-size:14px;font-weight:700;cursor:pointer">Volver</button>
</div></div></sc-if>
'''
html=f'''<!doctype html>
<html lang="es">
<head>
<meta charset="utf-8">
<title>Prototipo del inicio estilo Uber</title>
<script src="./support.js"></script>
</head>
<body>
<x-dc>
<helmet>
<link rel="preconnect" href="https://fonts.googleapis.com">
<link href="https://fonts.googleapis.com/css2?family=Inter:wght@400;500;600;700;800&amp;family=Roboto:wght@400;500;700;900&amp;display=swap" rel="stylesheet">
<link href="https://fonts.googleapis.com/icon?family=Material+Icons|Material+Icons+Outlined" rel="stylesheet">
<style>
body{{margin:0}}
button,input{{font-family:inherit}}
@keyframes hspin{{to{{transform:rotate(360deg)}}}}
.hspin{{width:20px;height:20px;box-sizing:border-box;border-radius:50%;border:3px solid #D1D5DB;border-top-color:#0B57D0;animation:hspin .9s linear infinite}}
{arranque.CSS}
{registro.CSS}
{esqueletos.CSS}
{portada.CSS}
{cerca.CSS}
.nosb{{scrollbar-width:none}}
.nosb::-webkit-scrollbar{{display:none}}
.mio{{font-family:'Material Icons Outlined';font-weight:normal;font-style:normal;line-height:1;display:inline-block;white-space:nowrap;font-feature-settings:'liga';-webkit-font-smoothing:antialiased}}
.mi{{font-family:'Material Icons';font-weight:normal;font-style:normal;line-height:1;letter-spacing:normal;text-transform:none;display:inline-block;white-space:nowrap;-webkit-font-feature-settings:'liga';font-feature-settings:'liga';-webkit-font-smoothing:antialiased}}
input::placeholder{{color:#6B7280}}
.slide{{transition:transform .35s ease}}
.bar-move{{animation:barmove 1.4s ease-in-out infinite}}
@keyframes barmove{{from{{transform:translateX(-100%)}}to{{transform:translateX(250%)}}}}
@media (prefers-reduced-motion: reduce){{.slide{{transition:none}}.bar-move{{animation:none}}}}
a{{color:{BLUE}}}a:hover{{color:#083f99}}
</style>
</helmet>
<div style="width:920px;height:900px;box-sizing:border-box;padding:28px 40px;display:flex;gap:44px;align-items:flex-start;background:#F1F3F6;font-family:Inter, system-ui, sans-serif;color:#111827">

<div style="width:396px;display:flex;flex-direction:column;gap:16px;padding-top:6px">
<div style="display:flex;flex-direction:column;gap:8px">
<p style="margin:0;font-size:13px;font-weight:700;color:{BLUE};text-transform:uppercase;letter-spacing:0.06em">Prototipo · modelo E</p>
<h1 style="margin:0;font-size:28px;line-height:1.15;font-weight:800">Pedir un viaje, pantalla por pantalla</h1>
<p style="margin:0;font-size:14px;line-height:1.5;color:#4B5563">Todo se puede tocar en el teléfono. También puedes saltar a cualquier pantalla desde esta lista.</p>
</div>
<div style="background:#FFFFFF;border:1px solid #E5E7EB;border-radius:16px;padding:14px;display:flex;flex-direction:column;gap:6px">
<p style="margin:0 0 4px;font-size:13px;font-weight:700;color:#4B5563">Pantallas del flujo (desliza para ver todas)</p>
<div style="height:430px;overflow-y:auto;display:flex;flex-direction:column;gap:6px;padding-right:6px">{steps_html}</div>
</div>
<div style="background:#FFFFFF;border:1px solid #E5E7EB;border-radius:16px;padding:14px 16px;display:flex;flex-direction:column;gap:6px">
<p style="margin:0;font-size:13px;font-weight:700;color:#4B5563">Pantallas que salen del proceso</p>
<p style="margin:0;font-size:13px;line-height:1.5;color:#374151">• El mapa de fondo del inicio actual: el inicio es blanco y el mapa sale al tocar «¿A dónde vas?».</p>
<p style="margin:0;font-size:13px;line-height:1.5;color:#374151">• Escribir primero: la hoja para escribir solo sube si tocas «Cambiar» o la dirección.</p>
<p style="margin:0;font-size:13px;line-height:1.5;color:#374151">• «Confirma tu viaje»: del destino pasas directo al precio.</p>
</div>
</div>

<div style="width:390px;height:844px;border-radius:44px;border:10px solid #111827;box-sizing:border-box;overflow:clip;position:relative;background:#FFFFFF">
{efectos.HTML}

<sc-if value="{{{{isHome}}}}" hint-placeholder-val="{{{{true}}}}">
<div style="position:absolute;inset:0;bottom:0;background:#FFFFFF;display:flex;flex-direction:column;overflow-y:auto;padding-bottom:104px;box-sizing:border-box">
<div style="padding:22px 18px 0;display:flex;align-items:center;justify-content:space-between;gap:8px"><p style="margin:0;font-size:26px;font-weight:800;letter-spacing:-0.02em">Express</p><button type="button" onClick="{{{{cycleSvcs}}}}" style="min-height:32px;padding:0 10px;border-radius:16px;border:1px dashed #6B7280;background:#FFFFFF;font-size:11px;font-weight:700;color:#374151;cursor:pointer;margin-left:auto">{{{{svcSimLabel}}}}</button>{soporte.bell()}</div>
{en_curso.home(VEH, TILE_D)}
<div style="position:sticky;top:0;z-index:4;background:#FFFFFF;padding:14px 18px 8px;flex:none">
<div style="display:flex;align-items:center;gap:8px;min-height:58px;border-radius:29px;background:#F1F3F6;padding:0 6px 0 0">
<button type="button" onClick="{{{{openPlan}}}}" style="flex:1;min-height:58px;border:none;background:transparent;display:flex;align-items:center;gap:12px;padding:0 0 0 18px;cursor:pointer;text-align:left">{ic("search",22)}<span style="font-size:{{{{homeSearchSize}}}};font-weight:700;white-space:nowrap">{{{{homeSearchText}}}}</span></button>
<sc-if value="{{{{ncHay}}}}" hint-placeholder-val="{{{{true}}}}"><button type="button" onClick="{{{{openSchedule}}}}" style="min-height:44px;padding:0 14px;border-radius:22px;border:none;background:#FFFFFF;display:flex;align-items:center;gap:6px;font-size:13px;font-weight:700;cursor:pointer">{ic("clock",16)}{{{{whenLabel}}}}</button></sc-if>
</div>
</div>
{sin_destino.BOTON}
<div style="padding:0 18px;display:flex;flex-direction:column;gap:4px">
<div style="display:flex;flex-direction:column">{row('home','Casa','{{plHome}}','pickCasa')}{row('work','Trabajo','{{plWork}}','pickTrabajo')}{row('clock','Mall Zofri','Recinto Amurallado, Zona Franca','pickZofri')}</div>
</div>
<sc-if value="{{{{showServices}}}}" hint-placeholder-val="{{{{true}}}}"><div style="padding:12px 18px 0;display:flex;flex-direction:column;gap:10px">
<div style="display:flex;align-items:center;justify-content:space-between"><p style="margin:0;font-size:18px;font-weight:800">Servicios</p>{arranque.XSIM}</div>
<div class="{{{{lnCls}}}} {{{{svcTri}}}}" style="display:grid;grid-template-columns:{{{{svcCols}}}};gap:10px"><sc-if value="{{{{svcOn_ride}}}}" hint-placeholder-val="{{{{true}}}}">{tile('ride','Viajes')}</sc-if><sc-if value="{{{{svcOn_delivery}}}}" hint-placeholder-val="{{{{true}}}}">{tile('delivery','Envíos')}</sc-if><sc-if value="{{{{svcOn_restaurants}}}}" hint-placeholder-val="{{{{true}}}}">{tile('restaurants','Restaurante')}</sc-if><sc-if value="{{{{svcOn_markets}}}}" hint-placeholder-val="{{{{true}}}}">{tile('markets','Súper')}</sc-if><sc-if value="{{{{svcSoon}}}}" hint-placeholder-val="{{{{false}}}}">{arranque.soon('restaurants','Restaurante')}{arranque.soon('markets','Súper')}</sc-if></div>
</div></sc-if>
<sc-if value="{{{{ncHay}}}}" hint-placeholder-val="{{{{true}}}}"><div style="padding:12px 18px 0;display:flex;flex-direction:column;gap:10px">
{cerca.CARD}
</div>
<sc-if value="{{{{svcOn_ride}}}}" hint-placeholder-val="{{{{true}}}}"><div style="padding:12px 18px 0">
{arranque.banner(ic("gift",30,"#FFFFFF",1.8))}
</div></sc-if></sc-if>
{cerca.OUT}
{inicio4.HTML}
</div>
{cerca.SHEET}
</sc-if>

<sc-if value="{{{{isMarket}}}}" hint-placeholder-val="{{{{false}}}}"><div style="position:absolute;inset:0;background:#FFFFFF;font-family:Roboto,sans-serif;color:#111827;display:flex;flex-direction:column"><div style="flex:none;background:#FFFFFF;padding:0 16px"><div style="height:56px;display:flex;align-items:center;gap:6px;margin-left:-10px"><sc-if value="{{{{mkHasHome}}}}" hint-placeholder-val="{{{{true}}}}"><button type="button" aria-label="Volver" onClick="{{{{mkBack}}}}" style="font-family:inherit;cursor:pointer;width:44px;height:44px;border:none;background:transparent;display:flex;align-items:center;justify-content:center;padding:0"><span class="mi" style="font-size:24px;color:#111827;flex:none">arrow_back</span></button></sc-if><sc-if value="{{{{mkDuo}}}}" hint-placeholder-val="{{{{false}}}}"><span style="width:10px;flex:none"></span></sc-if><button type="button" aria-label="Cambiar dirección de entrega" onClick="{{{{ocOpenAddr}}}}" style="flex:1;min-width:0;min-height:48px;border:none;background:transparent;padding:0;font-family:inherit;color:#111827;cursor:pointer;display:flex;flex-direction:column;align-items:flex-start;justify-content:center;gap:1px;text-align:left"><span style="font-size:19px;font-weight:900;line-height:1.15;white-space:nowrap">{{{{mkTitle}}}}</span><span style="display:flex;align-items:center;gap:3px;max-width:100%"><span class="mi" style="font-size:15px;color:{BLUE};flex:none">{{{{mkAddrIc}}}}</span><span style="min-width:0;font-size:12.5px;font-weight:600;color:#4B5563;white-space:nowrap;overflow:hidden;text-overflow:ellipsis">{{{{mkAddr}}}}</span><span class="mi" style="font-size:17px;color:#4B5563;flex:none">keyboard_arrow_down</span></span></button>{soporte.bell("transparent")}{pedidos.CART_TOP}</div><sc-if value="{{{{mkDuo}}}}" hint-placeholder-val="{{{{false}}}}"><div role="tablist" aria-label="Restaurante o Súper" style="height:52px;box-sizing:border-box;padding:4px;margin-bottom:8px;border-radius:26px;background:#F1F3F6;display:flex"><button type="button" role="tab" aria-selected="{{{{mkDuoRSel}}}}" onClick="{{{{mkDuoR}}}}" style="{{{{mkDuoRSt}}}}"><span class="mi" style="font-size:19px">restaurant</span>Restaurante</button><button type="button" role="tab" aria-selected="{{{{mkDuoSSel}}}}" onClick="{{{{mkDuoS}}}}" style="{{{{mkDuoSSt}}}}"><span class="mi" style="font-size:19px">shopping_basket</span>Súper</button></div><button type="button" onClick="{{{{duoOut}}}}" style="display:block;margin:0 auto 8px;min-height:30px;padding:0 10px;border-radius:15px;border:1px dashed #6B7280;background:#FFFFFF;font-family:inherit;font-size:11px;font-weight:700;color:#374151;cursor:pointer">Simular: sin cobertura ›</button></sc-if></div><div class="nosb" style="flex:1;min-height:0;overflow-y:auto">{en_curso.home(VEH, TILE_D)}<div style="{{{{oMkPad}}}}"><label style="display:flex;align-items:center;gap:10px;height:50px;box-sizing:border-box;border:none;border-radius:16px;background:#F1F3F6;padding:0 14px"><span class="mi" style="font-size:22px;color:#4B5563;flex:none">search</span><input value="{{{{mkQ}}}}" onInput="{{{{mkType}}}}" onChange="{{{{mkType}}}}" placeholder="{{{{mkHint}}}}" aria-label="{{{{mkHint}}}}" style="flex:1;min-width:0;border:none;outline:none;background:transparent;font-family:inherit;font-size:16px;color:#111827"></label><sc-if value="{{{{mkSearching}}}}" hint-placeholder-val="{{{{false}}}}"><div style="margin-top:5px;background:#FFFFFF;border:1px solid #E5E7EB;border-radius:16px;overflow:hidden"><sc-for list="{{{{mkHits}}}}" as="h" hint-placeholder-count="3"><button type="button" onClick="{{{{h.open}}}}" style="font-family:inherit;cursor:pointer;width:100%;min-height:54px;border:none;background:#FFFFFF;display:flex;align-items:center;gap:14px;padding:0 14px;text-align:left;color:#111827"><span class="mi" style="font-size:22px;color:#4B5563;flex:none">{{{{h.icon}}}}</span><span style="display:flex;flex-direction:column"><span style="font-size:14px;font-weight:700">{{{{h.name}}}}</span><span style="font-size:12px;color:#4B5563">{{{{h.sub}}}}</span></span></button></sc-for><sc-if value="{{{{mkNoHits}}}}" hint-placeholder-val="{{{{false}}}}"><p style="margin:0;padding:16px 14px;font-size:14px">No encontramos resultados</p></sc-if></div></sc-if><div style="height:16px"></div>{portada.HTML}</div></div>{pedidos.CART_FLOAT}<sc-if value="{{{{mkSheet}}}}" hint-placeholder-val="{{{{false}}}}"><div onClick="{{{{mkClose}}}}" style="position:absolute;inset:0;background:rgba(17,24,39,0.45);z-index:8;display:flex;align-items:flex-end"><div onClick="{{{{mkStop}}}}" role="dialog" aria-label="{{{{mkSheetTitle}}}}" style="width:100%;box-sizing:border-box;background:#FFFFFF;border-radius:26px 26px 0 0;padding:10px 12px 28px;display:flex;flex-direction:column;gap:2px"><span style="width:36px;height:4px;border-radius:2px;background:#D1D5DB;align-self:center;margin-bottom:10px"></span><sc-for list="{{{{mkOpts}}}}" as="o" hint-placeholder-count="4"><button type="button" onClick="{{{{o.pick}}}}" style="font-family:inherit;cursor:pointer;min-height:54px;border:none;border-radius:14px;background:transparent;padding:0 12px;display:flex;align-items:center;font-size:16px;font-weight:600;color:#111827;text-align:left"><span style="flex:1">{{{{o.name}}}}</span><sc-if value="{{{{o.on}}}}" hint-placeholder-val="{{{{false}}}}"><span class="mi" style="font-size:22px;color:#0B57D0;flex:none">check</span></sc-if></button></sc-for></div></div></sc-if></div></sc-if>
<sc-if value="{{{{isWallet}}}}" hint-placeholder-val="{{{{false}}}}"><div style="position:absolute;inset:0;background:#F1F3F6;font-family:Roboto,sans-serif;color:#111827;display:flex;flex-direction:column"><div style="height:56px;flex:none;background:#FFFFFF;display:flex;align-items:center;padding:0 10px 0 18px"><span style="flex:1;font-size:22px;font-weight:900;white-space:nowrap">Pagos y billetera</span><button type="button" onClick="{{{{wlSim}}}}" style="min-height:32px;padding:0 10px;border-radius:16px;border:1px dashed #6B7280;background:#FFFFFF;font-size:11px;font-weight:700;color:#374151;cursor:pointer;white-space:nowrap">{{{{wlSimLabel}}}}</button></div><div class="nosb" style="flex:1;min-height:0;overflow-y:auto"><sc-if value="{{{{wlError}}}}" hint-placeholder-val="{{{{false}}}}"><div style="display:flex;flex-direction:column;align-items:center;padding:150px 24px 24px;font-size:14px;text-align:center"><span class="mi" style="font-size:44px;color:#111827;flex:none">error_outline</span><span style="margin-top:10px;font-weight:900">No pudimos cargar esta sección.</span><span style="margin:6px 0 14px;color:#4B5563">Intenta nuevamente.</span><span style="display:flex"><button type="button" onClick="{{{{wlRetry}}}}" style="align-self:flex-start;min-height:40px;padding:0 24px 0 16px;border:none;border-radius:20px;background:#0B57D0;color:#FFFFFF;font-family:inherit;font-size:14px;font-weight:700;display:flex;align-items:center;gap:8px;cursor:pointer"><span class="mi" style="font-size:18px;color:#FFFFFF;flex:none">refresh</span>Reintentar</button></span></div></sc-if><sc-if value="{{{{wlOk}}}}" hint-placeholder-val="{{{{true}}}}"><div style="padding:18px 18px 112px"><div style="padding:22px;border-radius:26px;background:linear-gradient(90deg,#0B3E91,#0B57D0);color:#FFFFFF;display:flex;flex-direction:column"><span style="display:flex;align-items:center;gap:8px;font-size:14px;font-weight:900"><span class="mi" style="font-size:24px;color:#FFFFFF;flex:none">account_balance_wallet</span>Billetera Express</span><span style="margin-top:18px;font-size:36px;line-height:1.2;font-weight:900">{{{{wlBal}}}}</span><span style="font-size:14px;color:#E6EEFC">{{{{wlBalText}}}}</span></div><div style="height:14px"></div><sc-if value="{{{{wlDebt}}}}" hint-placeholder-val="{{{{false}}}}"><div style="margin-bottom:14px"><button type="button" onClick="{{{{hNoop}}}}" style="width:100%;min-height:40px;padding:0 24px 0 16px;border:1px solid #D1D5DB;border-radius:20px;background:transparent;color:#0B57D0;font-family:inherit;font-size:14px;font-weight:700;display:flex;align-items:center;justify-content:center;gap:8px;cursor:pointer"><span class="mi" style="font-size:18px;color:#0B57D0;flex:none">pending_actions</span>Revisar pago de deuda pendiente</button></div><div style="background:#FEF2F2;border-radius:12px;padding:16px;margin-bottom:14px;display:flex;flex-direction:column;font-size:14px;line-height:1.4"><span style="font-weight:900;margin-bottom:6px">Deuda por cancelación pendiente</span><span>Total: $ 1.000. Págala con Mercado Pago para volver a usar Taxi en Express.</span><span style="height:10px"></span><button type="button" onClick="{{{{hNoop}}}}" style="align-self:flex-start;min-height:40px;padding:0 24px 0 16px;border:none;border-radius:20px;background:#0B57D0;color:#FFFFFF;font-family:inherit;font-size:14px;font-weight:700;display:flex;align-items:center;gap:8px;cursor:pointer"><span class="mi" style="font-size:18px;color:#FFFFFF;flex:none">qr_code_2</span>Pagar deuda con Mercado Pago</button></div><div style="background:#FEF2F2;border-radius:12px;padding:16px;margin-bottom:14px;display:flex;flex-direction:column;font-size:14px;line-height:1.4"><span style="font-weight:900;margin-bottom:6px">Ajuste pendiente</span><span>Tienes $ 2.000 por regularizar. No podrás solicitar viajes hasta completar el pago.</span><span style="margin-top:6px">Motivo: Ajuste administrativo</span><span style="height:10px"></span><button type="button" onClick="{{{{hNoop}}}}" style="align-self:flex-start;min-height:40px;padding:0 24px 0 16px;border:none;border-radius:20px;background:#0B57D0;color:#FFFFFF;font-family:inherit;font-size:14px;font-weight:700;display:flex;align-items:center;gap:8px;cursor:pointer"><span class="mi" style="font-size:18px;color:#FFFFFF;flex:none">qr_code_2</span>Pagar ajuste pendiente</button></div></sc-if><div style="background:#FFFFFF;border:1px solid #E5E7EB;border-radius:20px;padding:16px;display:flex;flex-direction:column;align-items:flex-start"><span style="font-size:18px;font-weight:900">Métodos de pago</span><span style="margin:8px 0 10px;font-size:14px;line-height:1.4;color:#4B5563">Métodos disponibles configurados por Express</span><button type="button" onClick="{{{{wlOpen}}}}" style="min-height:40px;padding:0 24px 0 16px;border:1px solid #D1D5DB;border-radius:20px;background:transparent;color:#0B57D0;font-family:inherit;font-size:14px;font-weight:700;display:flex;align-items:center;justify-content:center;gap:8px;cursor:pointer"><span class="mi" style="font-size:18px;color:#0B57D0;flex:none">credit_card</span>Ver métodos</button></div><span style="display:block;margin:22px 0 10px;font-size:20px;font-weight:900">Movimientos</span><sc-if value="{{{{wlEmpty}}}}" hint-placeholder-val="{{{{false}}}}"><div style="background:#FFFFFF;border:1px solid #E5E7EB;border-radius:20px;padding:16px;display:flex;align-items:flex-start;gap:12px;font-size:14px"><span class="mio" style="font-size:24px;color:#0B57D0;flex:none">receipt_long</span><span style="flex:1;display:flex;flex-direction:column;gap:3px"><span style="font-weight:900">Sin movimientos todavía</span><span style="color:#4B5563;line-height:1.4">Aquí aparecerán ingresos, pagos, comisiones y ajustes de tu billetera.</span></span></div></sc-if><sc-for list="{{{{wlRows}}}}" as="m" hint-placeholder-count="3"><div style="background:#FFFFFF;border:1px solid #E5E7EB;border-radius:20px;padding:16px;margin-bottom:9px;display:flex;align-items:center;gap:11px"><span style="{{{{m.circle}}}}"><span class="mi" style="font-size:24px">{{{{m.icon}}}}</span></span><span style="flex:1;min-width:0;display:flex;flex-direction:column;gap:2px"><span style="font-size:14px;font-weight:900">{{{{m.label}}}}</span><span style="font-size:11px;color:#4B5563;overflow-wrap:anywhere">{{{{m.sub}}}}</span></span><span style="{{{{m.amt}}}}">{{{{m.amount}}}}</span></div></sc-for></div></sc-if></div></div></sc-if>
<sc-if value="{{{{isHistory}}}}" hint-placeholder-val="{{{{false}}}}"><div style="position:absolute;inset:0;background:#F1F3F6;font-family:Roboto,sans-serif;color:#111827;display:flex;flex-direction:column"><div style="height:56px;flex:none;background:#FFFFFF;display:flex;align-items:center;padding:0 6px 0 18px"><span style="flex:1;font-size:22px;font-weight:900">Historial</span><button type="button" onClick="{{{{hSim}}}}" style="margin-right:6px;min-height:32px;padding:0 10px;border-radius:16px;border:1px dashed #6B7280;background:#FFFFFF;font-size:11px;font-weight:700;color:#374151;cursor:pointer">{{{{hSimLabel}}}}</button><sc-if value="{{{{hCanF}}}}" hint-placeholder-val="{{{{true}}}}"><button type="button" aria-label="Elegir servicio" onClick="{{{{hOpenSvc}}}}" style="{{{{hSvcBtn}}}}"><span class="mi" style="font-size:24px">tune</span></button></sc-if><button type="button" aria-label="Actualizar" onClick="{{{{hReload}}}}" style="width:44px;height:44px;border:none;border-radius:22px;background:transparent;display:flex;align-items:center;justify-content:center;cursor:pointer;padding:0"><span class="mi" style="font-size:24px;color:#111827;flex:none">refresh</span></button></div><div class="nosb" onScroll="{{{{hScroll}}}}" style="flex:1;min-height:0;overflow-y:auto"><sc-if value="{{{{hError}}}}" hint-placeholder-val="{{{{false}}}}"><div style="display:flex;flex-direction:column;align-items:center;padding:150px 24px 24px;font-size:14px;text-align:center"><span class="mi" style="font-size:44px;color:#111827;flex:none">error_outline</span><span style="margin-top:10px;font-weight:900">No pudimos cargar esta sección.</span><span style="margin:6px 0 14px;color:#4B5563">Intenta nuevamente.</span><button type="button" onClick="{{{{hRetry}}}}" style="min-height:44px;padding:0 20px 0 14px;border:none;border-radius:22px;background:#0B57D0;color:#FFFFFF;font-family:inherit;font-size:14px;font-weight:700;display:flex;align-items:center;gap:8px;cursor:pointer"><span class="mi" style="font-size:18px;color:#FFFFFF;flex:none">refresh</span>Reintentar</button></div></sc-if><sc-if value="{{{{hOk}}}}" hint-placeholder-val="{{{{true}}}}"><div style="padding:14px 16px 112px"><sc-if value="{{{{hOnlySvc}}}}" hint-placeholder-val="{{{{false}}}}"><button type="button" aria-label="Quitar filtro" onClick="{{{{hClear}}}}" style="margin-bottom:14px;min-height:38px;padding:0 10px 0 16px;border:none;border-radius:19px;background:#E6EEFC;color:#0B57D0;font-family:inherit;font-size:14px;font-weight:900;display:flex;align-items:center;gap:6px;cursor:pointer">{{{{hSvcName}}}}<span class="mi" style="font-size:18px;color:#0B57D0;flex:none">close</span></button></sc-if><sc-if value="{{{{hEmpty}}}}" hint-placeholder-val="{{{{false}}}}"><div style="display:flex;align-items:flex-start;gap:12px;padding:16px;background:#FFFFFF;border:1px solid #E5E7EB;border-radius:20px"><span class="mi" style="font-size:24px;color:#0B57D0;flex:none">history</span><span style="flex:1;display:flex;flex-direction:column;gap:3px;font-size:14px"><span style="font-weight:900">{{{{hEmptyTitle}}}}</span><span style="color:#4B5563;line-height:1.4">{{{{hEmptyText}}}}</span></span></div></sc-if><sc-for list="{{{{hGroups}}}}" as="g" hint-placeholder-count="2"><span style="display:block;font-size:15px;font-weight:900;margin:2px 2px 8px">{{{{g.title}}}}</span><div style="background:#FFFFFF;border:1px solid #E5E7EB;border-radius:20px;margin-bottom:14px;overflow:hidden"><sc-for list="{{{{g.rows}}}}" as="r" hint-placeholder-count="2"><button type="button" onClick="{{{{r.open}}}}" style="{{{{r.style}}}}"><span style="width:48px;height:44px;border-radius:12px;background:#F1F3F6;display:flex;align-items:center;justify-content:center;flex:none"><sc-if value="{{{{r.i_moto}}}}" hint-placeholder-val="{{{{true}}}}"><span style="display:block;width:40px;line-height:0">{VEH[0]}</span></sc-if><sc-if value="{{{{r.i_auto}}}}" hint-placeholder-val="{{{{false}}}}"><span style="display:block;width:40px;line-height:0">{VEH[1]}</span></sc-if><sc-if value="{{{{r.i_delivery}}}}" hint-placeholder-val="{{{{false}}}}"><svg aria-hidden="true" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="#0B57D0" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="{TILE_D['delivery']}"></path></svg></sc-if><sc-if value="{{{{r.i_restaurants}}}}" hint-placeholder-val="{{{{false}}}}"><svg aria-hidden="true" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="#0B57D0" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="{TILE_D['restaurants']}"></path></svg></sc-if><sc-if value="{{{{r.i_markets}}}}" hint-placeholder-val="{{{{false}}}}"><svg aria-hidden="true" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="#0B57D0" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="{TILE_D['markets']}"></path></svg></sc-if><sc-if value="{{{{r.i_all}}}}" hint-placeholder-val="{{{{false}}}}"><span class="mi" style="font-size:24px;color:#0B57D0;flex:none">apps</span></sc-if></span><span style="flex:1;min-width:0;display:flex;flex-direction:column;font-size:12.5px;color:#4B5563;line-height:1.4"><span style="font-size:15.5px;font-weight:900;color:#111827;white-space:nowrap;overflow:hidden;text-overflow:ellipsis">{{{{r.title}}}}</span><span style="white-space:nowrap;overflow:hidden;text-overflow:ellipsis">{{{{r.sub}}}}</span><span>{{{{r.when}}}}</span></span><span style="display:flex;flex-direction:column;align-items:flex-end;gap:5px;flex:none"><sc-if value="{{{{r.price}}}}" hint-placeholder-val="{{{{true}}}}"><span style="font-size:15px;font-weight:900">{{{{r.price}}}}</span></sc-if><sc-if value="{{{{r.pillText}}}}" hint-placeholder-val="{{{{false}}}}"><span style="{{{{r.pill}}}}">{{{{r.pillText}}}}</span></sc-if></span></button></sc-for></div></sc-for><sc-if value="{{{{hLoading}}}}" hint-placeholder-val="{{{{false}}}}"><div style="background:#FFFFFF;border:1px solid #E5E7EB;border-radius:20px;margin-bottom:12px"><div style="display:flex;align-items:center;gap:12px;padding:12px 14px"><span style="width:48px;height:44px;border-radius:12px;background:#F1F3F6;flex:none"></span><span style="flex:1;display:flex;flex-direction:column;gap:8px"><span style="display:block;height:11px;width:110px;border-radius:6px;background:#E5E7EB"></span><span style="display:block;height:11px;width:150px;border-radius:6px;background:#E5E7EB"></span><span style="display:block;height:11px;width:66px;border-radius:6px;background:#E5E7EB"></span></span><span style="display:block;height:11px;width:52px;border-radius:6px;background:#E5E7EB"></span></div><div style="height:1px;background:#E5E7EB"></div><div style="display:flex;align-items:center;gap:12px;padding:12px 14px"><span style="width:48px;height:44px;border-radius:12px;background:#F1F3F6;flex:none"></span><span style="flex:1;display:flex;flex-direction:column;gap:8px"><span style="display:block;height:11px;width:110px;border-radius:6px;background:#E5E7EB"></span><span style="display:block;height:11px;width:150px;border-radius:6px;background:#E5E7EB"></span><span style="display:block;height:11px;width:66px;border-radius:6px;background:#E5E7EB"></span></span><span style="display:block;height:11px;width:52px;border-radius:6px;background:#E5E7EB"></span></div></div><div style="display:flex;align-items:center;justify-content:center;gap:10px;padding:8px 0;font-size:14px;font-weight:700;color:#4B5563">Cargando más…</div></sc-if><sc-if value="{{{{hMoreError}}}}" hint-placeholder-val="{{{{false}}}}"><div style="display:flex;flex-direction:column;align-items:center;gap:10px;font-size:14px;color:#4B5563;font-weight:700"><span>No pudimos cargar más.</span><button type="button" onClick="{{{{hRetry}}}}" style="min-height:44px;padding:0 20px 0 14px;border:none;border-radius:22px;background:#0B57D0;color:#FFFFFF;font-family:inherit;font-size:14px;font-weight:700;display:flex;align-items:center;gap:8px;cursor:pointer"><span class="mi" style="font-size:18px;color:#FFFFFF;flex:none">refresh</span>Reintentar</button></div></sc-if><sc-if value="{{{{hEnd}}}}" hint-placeholder-val="{{{{false}}}}"><div style="display:flex;align-items:center;justify-content:center;gap:10px;padding:8px 0;font-size:14px;font-weight:700;color:#4B5563"><span class="mi" style="font-size:20px;color:#16A34A;flex:none">check_circle</span>Ya viste todo tu historial</div></sc-if></div></sc-if></div></div><sc-if value="{{{{hSvcOpen}}}}" hint-placeholder-val="{{{{false}}}}"><button type="button" aria-label="Cerrar" onClick="{{{{hCloseSvc}}}}" style="position:absolute;inset:0;border:none;background:rgba(17,24,39,0.45);z-index:8;cursor:pointer"></button><div style="position:absolute;left:0;right:0;bottom:0;background:#FFFFFF;border-radius:28px 28px 0 0;padding:10px 14px 22px;z-index:9;font-family:Roboto,sans-serif;color:#111827;display:flex;flex-direction:column;gap:2px"><div style="width:42px;height:4px;border-radius:2px;background:#D1D5DB;align-self:center;margin-bottom:10px"></div><span style="font-size:20px;font-weight:900;margin:0 6px 8px">¿Qué quieres ver?</span><sc-for list="{{{{hSvcList}}}}" as="o" hint-placeholder-count="5"><button type="button" onClick="{{{{o.pick}}}}" style="{{{{o.style}}}}"><span style="width:48px;height:44px;border-radius:12px;background:#F1F3F6;display:flex;align-items:center;justify-content:center;flex:none"><sc-if value="{{{{o.i_moto}}}}" hint-placeholder-val="{{{{true}}}}"><span style="display:block;width:40px;line-height:0">{VEH[0]}</span></sc-if><sc-if value="{{{{o.i_auto}}}}" hint-placeholder-val="{{{{false}}}}"><span style="display:block;width:40px;line-height:0">{VEH[1]}</span></sc-if><sc-if value="{{{{o.i_delivery}}}}" hint-placeholder-val="{{{{false}}}}"><svg aria-hidden="true" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="#0B57D0" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="{TILE_D['delivery']}"></path></svg></sc-if><sc-if value="{{{{o.i_restaurants}}}}" hint-placeholder-val="{{{{false}}}}"><svg aria-hidden="true" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="#0B57D0" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="{TILE_D['restaurants']}"></path></svg></sc-if><sc-if value="{{{{o.i_markets}}}}" hint-placeholder-val="{{{{false}}}}"><svg aria-hidden="true" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="#0B57D0" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="{TILE_D['markets']}"></path></svg></sc-if><sc-if value="{{{{o.i_all}}}}" hint-placeholder-val="{{{{false}}}}"><span class="mi" style="font-size:24px;color:#0B57D0;flex:none">apps</span></sc-if></span><span style="flex:1">{{{{o.name}}}}</span><sc-if value="{{{{o.on}}}}" hint-placeholder-val="{{{{false}}}}"><span class="mi" style="font-size:24px;color:#0B57D0;flex:none">check</span></sc-if></button></sc-for></div></sc-if><sc-if value="{{{{hDetail}}}}" hint-placeholder-val="{{{{false}}}}"><div style="position:absolute;inset:0;background:#F1F3F6;font-family:Roboto,sans-serif;color:#111827;display:flex;flex-direction:column;z-index:5"><div style="height:56px;flex:none;background:#FFFFFF;display:flex;align-items:center;padding:0 4px"><button type="button" aria-label="Volver" onClick="{{{{hBack}}}}" style="width:48px;height:48px;border:none;background:transparent;display:flex;align-items:center;justify-content:center;cursor:pointer;padding:0"><span class="mi" style="font-size:24px;color:#111827;flex:none;">arrow_back</span></button><span style="margin-left:8px;font-size:22px;font-weight:900">{{{{hd.code}}}}</span></div><div class="nosb" style="flex:1;min-height:0;overflow-y:auto"><div style="padding:18px 18px 32px"><div style="{{{{hd.head}}}}"><span style="{{{{hd.circle}}}}"><span class="mi" style="font-size:24px">{{{{hd.icon}}}}</span></span><span style="flex:1;min-width:0;margin-left:12px;display:flex;flex-direction:column"><span style="{{{{hd.stStyle}}}}">{{{{hd.status}}}}</span><span style="font-size:14px;color:#4B5563">{{{{hd.date}}}}</span></span><span style="font-size:22px;font-weight:900;white-space:nowrap">{{{{hd.fare}}}}</span></div><span style="display:block;margin:18px 0 10px;font-size:20px;font-weight:900">{{{{hd.tMap}}}}</span><div style="position:relative;height:230px;border-radius:22px;overflow:hidden;background:#ECEEF1"><svg aria-hidden="true" width="100%" height="230" viewBox="0 0 334 230" preserveAspectRatio="xMidYMid slice" style="position:absolute;inset:0"><path d="M-10 60 H350 M-10 120 H350 M-10 180 H350 M50 -10 V240 M125 -10 V240 M200 -10 V240 M275 -10 V240" stroke="#FFFFFF" stroke-width="9" fill="none"></path><path d="M72 180 H125 V120 H200 V60 H262" stroke="#0B57D0" stroke-width="5" fill="none" stroke-linecap="round" stroke-linejoin="round"></path></svg><span style="position:absolute;left:50px;top:158px;width:44px;height:44px;box-sizing:border-box;border-radius:22px;background:#16A34A;border:3px solid #FFFFFF;box-shadow:0 0 8px rgba(0,0,0,0.2);display:flex;align-items:center;justify-content:center"><span class="mi" style="font-size:20px;color:#FFFFFF;flex:none;">my_location</span></span><span style="position:absolute;left:240px;top:38px;width:44px;height:44px;box-sizing:border-box;border-radius:22px;background:#D92D20;border:3px solid #FFFFFF;box-shadow:0 0 8px rgba(0,0,0,0.2);display:flex;align-items:center;justify-content:center"><span class="mi" style="font-size:20px;color:#FFFFFF;flex:none;">location_on</span></span></div><span style="display:block;margin:22px 0 10px;font-size:20px;font-weight:900">Ruta</span><div style="padding:16px;background:#FFFFFF;border:1px solid #E5E7EB;border-radius:20px;box-shadow:0 6px 16px rgba(0,0,0,0.03);"><div style="display:flex;align-items:flex-start;gap:12px"><span class="mi" style="font-size:24px;color:#16A34A;flex:none;">my_location</span><span style="flex:1;display:flex;flex-direction:column;gap:3px"><span style="font-size:12px;color:#4B5563">Origen</span><span style="font-size:16px;font-weight:700">{{{{hd.from}}}}</span></span></div><div style="height:15px"></div><div style="display:flex;align-items:flex-start;gap:12px"><span class="mi" style="font-size:24px;color:#D92D20;flex:none;">location_on</span><span style="flex:1;display:flex;flex-direction:column;gap:3px"><span style="font-size:12px;color:#4B5563">Destino</span><span style="font-size:16px;font-weight:700">{{{{hd.to}}}}</span></span></div></div><sc-if value="{{{{hd.photo}}}}" hint-placeholder-val="{{{{false}}}}"><div style="margin-top:14px;background:#FFFFFF;border:1px solid #E5E7EB;border-radius:14px;padding:12px;display:flex;flex-direction:column;gap:8px"><span style="font-size:14px;font-weight:800">Foto de la entrega · {{{{hd.photoAt}}}}</span><div role="img" aria-label="Foto de la entrega (ejemplo)" style="height:120px;border-radius:12px;background:#E5E7EB;display:flex;align-items:center;justify-content:center"><svg aria-hidden="true" width="40" height="40" viewBox="0 0 24 24" fill="none" stroke="#6B7280" stroke-width="1.8" stroke-linejoin="round"><path d="M4 8h3l2-3h6l2 3h3v11H4zM12 10a3.5 3.5 0 1 0 0 7 3.5 3.5 0 0 0 0-7z"></path></svg></div></div></sc-if>
<span style="display:block;margin:22px 0 10px;font-size:20px;font-weight:900">{{{{hd.tDet}}}}</span><div style="padding:16px;background:#FFFFFF;border:1px solid #E5E7EB;border-radius:20px;box-shadow:0 6px 16px rgba(0,0,0,0.03);"><div style="display:flex;gap:14px;padding:11px 0;border-bottom:1px solid #E5E7EB;font-size:14px"><span style="flex:1;color:#4B5563">{{{{hd.tCode}}}}</span><span style="text-align:right;font-weight:800;color:#111827">{{{{hd.code}}}}</span></div><div style="display:flex;gap:14px;padding:11px 0;border-bottom:1px solid #E5E7EB;font-size:14px"><span style="flex:1;color:#4B5563">Distancia</span><span style="text-align:right;font-weight:800;color:#111827">{{{{hd.km}}}}</span></div><div style="display:flex;gap:14px;padding:11px 0;border-bottom:1px solid #E5E7EB;font-size:14px"><span style="flex:1;color:#4B5563">Duración estimada</span><span style="text-align:right;font-weight:800;color:#111827">{{{{hd.min}}}}</span></div><div style="display:flex;gap:14px;padding:11px 0;border-bottom:1px solid #E5E7EB;font-size:14px"><span style="flex:1;color:#4B5563">Tarifa</span><span style="text-align:right;font-weight:800;color:#111827">{{{{hd.fare}}}}</span></div><div style="display:flex;gap:14px;padding:11px 0;border-bottom:1px solid #E5E7EB;font-size:14px"><span style="flex:1;color:#4B5563">Método de pago</span><span style="text-align:right;font-weight:800;color:#111827">{{{{hd.pay}}}}</span></div><sc-if value="{{{{hd.hasDrv}}}}" hint-placeholder-val="{{{{true}}}}"><div style="display:flex;gap:14px;padding:11px 0;border-bottom:1px solid #E5E7EB;font-size:14px"><span style="flex:1;color:#4B5563">Conductor</span><span style="text-align:right;font-weight:800;color:#111827">{{{{hd.drv}}}}</span></div></sc-if><sc-if value="{{{{hd.cancelled}}}}" hint-placeholder-val="{{{{false}}}}"><div style="display:flex;gap:14px;padding:11px 0;border-bottom:1px solid #E5E7EB;font-size:14px"><span style="flex:1;color:#4B5563">Motivo de cancelación</span><span style="text-align:right;font-weight:800;color:#D92D20">{{{{hd.reason}}}}</span></div></sc-if></div><div style="height:18px"></div><sc-if value="{{{{hd.done}}}}" hint-placeholder-val="{{{{true}}}}"><div style="padding:16px;background:#FFFFFF;border:1px solid #E5E7EB;border-radius:20px;box-shadow:0 6px 16px rgba(0,0,0,0.03);"><div style="display:flex"><button type="button" onClick="{{{{hNoop}}}}" style="flex:1;min-width:0;padding:10px 2px;border:none;background:transparent;font-family:inherit;color:#111827;display:flex;flex-direction:column;align-items:center;gap:7px;cursor:pointer"><span style="width:50px;height:50px;border-radius:25px;background:#F1F3F6;display:flex;align-items:center;justify-content:center"><span class="mio" style="font-size:24px;color:#111827;flex:none;">receipt_long</span></span><span style="font-size:12px;font-weight:700;line-height:1.3;text-align:center">Recibo</span></button><button type="button" onClick="{{{{spGoChat}}}}" style="flex:1;min-width:0;padding:10px 2px;border:none;background:transparent;font-family:inherit;color:#111827;display:flex;flex-direction:column;align-items:center;gap:7px;cursor:pointer"><span style="width:50px;height:50px;border-radius:25px;background:#F1F3F6;display:flex;align-items:center;justify-content:center"><span class="mi" style="font-size:24px;color:#111827;flex:none;">support_agent</span></span><span style="font-size:12px;font-weight:700;line-height:1.3;text-align:center">Soporte</span></button><button type="button" onClick="{{{{hRepeat}}}}" style="flex:1;min-width:0;padding:10px 2px;border:none;background:transparent;font-family:inherit;color:#111827;display:flex;flex-direction:column;align-items:center;gap:7px;cursor:pointer"><span style="width:50px;height:50px;border-radius:25px;background:#F1F3F6;display:flex;align-items:center;justify-content:center"><span class="mi" style="font-size:24px;color:#111827;flex:none;">refresh</span></span><span style="font-size:12px;font-weight:700;line-height:1.3;text-align:center">{{{{hd.tRep}}}}</span></button><button type="button" onClick="{{{{hReturn}}}}" style="flex:1;min-width:0;padding:10px 2px;border:none;background:transparent;font-family:inherit;color:#111827;display:flex;flex-direction:column;align-items:center;gap:7px;cursor:pointer"><span style="width:50px;height:50px;border-radius:25px;background:#F1F3F6;display:flex;align-items:center;justify-content:center"><span class="mi" style="font-size:24px;color:#111827;flex:none;">swap_horiz</span></span><span style="font-size:12px;font-weight:700;line-height:1.3;text-align:center">Ruta de regreso</span></button></div></div></sc-if><sc-if value="{{{{hd.notDone}}}}" hint-placeholder-val="{{{{false}}}}"><button type="button" onClick="{{{{spGoChat}}}}" style="width:100%;min-height:52px;border:1px solid #D1D5DB;border-radius:16px;background:transparent;color:#0B57D0;font-family:inherit;font-size:14px;font-weight:500;display:flex;align-items:center;justify-content:center;gap:8px;cursor:pointer"><span class="mi" style="font-size:18px;color:#0B57D0;flex:none;">support_agent</span>Soporte</button></sc-if></div></div></div></sc-if></sc-if>
<sc-if value="{{{{isProfile}}}}" hint-placeholder-val="{{{{false}}}}"><div style="position:absolute;inset:0;bottom:0;background:#FFFFFF;overflow-y:auto;font-family:Roboto,sans-serif;color:#111827"><div style="padding:14px 18px 112px;display:flex;flex-direction:column"><div style="display:flex;align-items:center"><span style="width:48px"></span><span style="flex:1;text-align:center;font-size:25px;font-weight:900">Perfil</span><button type="button" aria-label="Ayuda" onClick="{{{{spGoHelp}}}}" style="width:48px;height:48px;border:none;background:transparent;display:flex;align-items:center;justify-content:center;cursor:pointer"><span class="mi" style="font-size:24px;color:#111827">help_outline</span></button></div><div style="height:18px"></div>{perfil.AVATAR}<div style="height:10px"></div><span style="text-align:center;font-size:21px;font-weight:900">{{{{prName}}}}</span><span style="margin-top:2px;text-align:center;font-size:14px;color:#4B5563">juan.soto@correo.com</span>{perfil.CHIP}<div style="height:18px"></div><div style="display:flex"><div style="flex:1;display:flex;flex-direction:column;align-items:center;gap:2px"><span style="font-size:14px;font-weight:900;color:#111827">24</span><span style="font-size:10px;color:#4B5563">Viajes</span></div><button type="button" onClick="{{{{spGoRate}}}}" aria-label="Ver mis calificaciones" style="border:none;background:transparent;padding:0;min-height:44px;font-family:inherit;cursor:pointer;flex:1;display:flex;flex-direction:column;align-items:center;gap:2px"><span style="font-size:14px;font-weight:900;color:#111827">{{{{spAvg}}}}</span><span style="font-size:10px;color:#4B5563">Calificación</span></button><div style="flex:1;display:flex;flex-direction:column;align-items:center;gap:2px"><span style="font-size:14px;font-weight:900;color:#111827">2025</span><span style="font-size:10px;color:#4B5563">Miembro desde</span></div></div><div style="height:24px"></div><span style="font-size:14px;font-weight:900">Cuenta</span><div style="height:8px"></div><div style="background:#FFFFFF;border:1px solid #E5E7EB;border-radius:20px;overflow:hidden"><button type="button" onClick="{{{{peOpen}}}}" style="display:flex;align-items:center;width:100%;min-height:56px;border:none;background:transparent;padding:0 16px;cursor:pointer;text-align:left;font-family:inherit"><span class="mio" style="font-size:24px;color:#4B5563;width:24px">person_outline</span><span style="flex:1;margin-left:16px;font-size:16px;font-weight:700;color:#111827">Editar perfil</span><span class="mi" style="font-size:24px;color:#4B5563">chevron_right</span></button><div style="height:1px;background:#E5E7EB;margin-left:55px"></div><button type="button" onClick="{{{{wlOpen}}}}" style="display:flex;align-items:center;width:100%;min-height:56px;border:none;background:transparent;padding:0 16px;cursor:pointer;text-align:left;font-family:inherit"><span class="mio" style="font-size:24px;color:#4B5563;width:24px">credit_card</span><span style="flex:1;margin-left:16px;font-size:16px;font-weight:700;color:#111827">Métodos de pago</span><span class="mi" style="font-size:24px;color:#4B5563">chevron_right</span></button><div style="height:1px;background:#E5E7EB;margin-left:55px"></div><button type="button" onClick="{{{{tab_wallet}}}}" style="display:flex;align-items:center;width:100%;min-height:56px;border:none;background:transparent;padding:0 16px;cursor:pointer;text-align:left;font-family:inherit"><span class="mio" style="font-size:24px;color:#4B5563;width:24px">account_balance_wallet</span><span style="flex:1;margin-left:16px;font-size:16px;font-weight:700;color:#111827">Mi billetera</span><span class="mi" style="font-size:24px;color:#4B5563">chevron_right</span></button><div style="height:1px;background:#E5E7EB;margin-left:55px"></div><button type="button" onClick="{{{{plGoList}}}}" style="display:flex;align-items:center;width:100%;min-height:56px;border:none;background:transparent;padding:0 16px;cursor:pointer;text-align:left;font-family:inherit"><span class="mio" style="font-size:24px;color:#4B5563;width:24px">location_on</span><span style="flex:1;margin-left:16px;font-size:16px;font-weight:700;color:#111827">Lugares guardados</span><span class="mi" style="font-size:24px;color:#4B5563">chevron_right</span></button><div style="height:1px;background:#E5E7EB;margin-left:55px"></div><button type="button" onClick="{{{{bfOpen}}}}" style="display:flex;align-items:center;width:100%;min-height:56px;border:none;background:transparent;padding:0 16px;cursor:pointer;text-align:left;font-family:inherit"><span class="mio" style="font-size:24px;color:#4B5563;width:24px">card_giftcard</span><span style="flex:1;margin-left:16px;font-size:16px;font-weight:700;color:#111827">Cupones y beneficios</span><span class="mi" style="font-size:24px;color:#4B5563">chevron_right</span></button><div style="height:1px;background:#E5E7EB;margin-left:55px"></div><button type="button" onClick="{{{{tab_history}}}}" style="display:flex;align-items:center;width:100%;min-height:56px;border:none;background:transparent;padding:0 16px;cursor:pointer;text-align:left;font-family:inherit"><span class="mio" style="font-size:24px;color:#4B5563;width:24px">history</span><span style="flex:1;margin-left:16px;font-size:16px;font-weight:700;color:#111827">Historial</span><span class="mi" style="font-size:24px;color:#4B5563">chevron_right</span></button></div><div style="height:18px"></div><span style="font-size:14px;font-weight:900">Soporte y seguridad</span><div style="height:8px"></div><div style="background:#FFFFFF;border:1px solid #E5E7EB;border-radius:20px;overflow:hidden">{soporte.PROFILE}</div><div style="height:18px"></div><div style="background:#FFFFFF;border:1px solid #E5E7EB;border-radius:20px;overflow:hidden">{cuenta.ROWS}</div><div style="height:18px"></div>{cuenta.SIMROW}<span style="text-align:center;font-size:12px;font-weight:600;color:#4B5563">Versión 1.6.16 (205)</span></div></div></sc-if>

<sc-if value="{{{{showMap}}}}" hint-placeholder-val="{{{{false}}}}">{MAP}</sc-if>

<sc-if value="{{{{isMap}}}}" hint-placeholder-val="{{{{false}}}}">
{cerca.BIG}{cerca.PILL}
<div role="application" aria-label="Mapa: arrástralo para mover el marcador" onPointerDown="{{{{panStart}}}}" onPointerMove="{{{{panMove}}}}" onPointerUp="{{{{panEnd}}}}" onPointerCancel="{{{{panEnd}}}}" style="position:absolute;left:0;right:0;top:0;bottom:0;background:transparent;cursor:grab;z-index:1;touch-action:none"></div>
<div aria-hidden="true" style="position:absolute;left:50%;top:300px;transform:translate(-50%, -100%);display:flex;flex-direction:column;align-items:center;z-index:2;pointer-events:none"><div style="width:30px;height:30px;border-radius:15px;background:{BLUE};display:flex;align-items:center;justify-content:center"><div style="width:7px;height:7px;background:#FFFFFF;border-radius:1px"></div></div><div style="width:3px;height:22px;background:{BLUE}"></div></div>
{backbtn('mapBack')}
<button type="button" onClick="{{{{centerMe}}}}" aria-label="Mi ubicación" style="position:absolute;right:14px;bottom:264px;width:48px;height:48px;border-radius:24px;border:none;background:#FFFFFF;box-shadow:0 4px 12px rgba(17,24,39,0.16);display:flex;align-items:center;justify-content:center;cursor:pointer;z-index:3">{ic("loc",22,"#111827")}</button>
<div style="{SHEET}padding:10px 18px 24px;display:flex;flex-direction:column;z-index:3">
{HANDLE}
<p style="margin:16px 0 0;font-size:20px;font-weight:700;color:#111827">{{{{pinTitle}}}}</p>
<p style="margin:4px 0 18px;font-size:14px;color:#4B5563">Arrastra el mapa para mover el marcador</p>
<button type="button" onClick="{{{{typeHere}}}}" style="min-height:52px;border:1px solid #D1D5DB;border-radius:8px;background:#FFFFFF;display:flex;align-items:center;gap:16px;padding:0 14px;font-size:16px;cursor:pointer;text-align:left"><span style="width:14px;height:14px;border-radius:2px;background:{BLUE};display:flex;align-items:center;justify-content:center;flex:none"><span style="width:4px;height:4px;background:#FFFFFF"></span></span><span style="{{{{pinFieldStyle}}}}">{{{{pinFieldText}}}}</span>{ic("search",20,"#111827")}</button>
<button type="button" onClick="{{{{pinAction}}}}" style="margin-top:16px;min-height:56px;border:none;border-radius:28px;background:{BLUE};color:#FFFFFF;font-size:18px;font-weight:600;cursor:pointer;width:100%">{{{{pinButton}}}}</button>
</div>
</sc-if>

<sc-if value="{{{{isPickup}}}}" hint-placeholder-val="{{{{false}}}}">
<div aria-hidden="true" style="position:absolute;inset:0;background:#FFFFFF;overflow:hidden;z-index:1"><div style="{{{{pkWorld}}}}">{pk_map()}<svg width="2" height="2" viewBox="0 0 2 2" style="position:absolute;left:0;top:0;overflow:visible"><path d="{{{{walkLine}}}}" fill="none" stroke="{BLUE}" stroke-width="3" stroke-linecap="round" stroke-dasharray="0.1 7"></path><circle cx="0" cy="0" r="15" fill="rgba(11,87,208,0.18)"></circle><circle cx="0" cy="0" r="8" fill="{BLUE}" stroke="#FFFFFF" stroke-width="2.5"></circle></svg></div></div>
<div role="application" aria-label="Mapa: arrástralo o toca un punto para elegir dónde te recogen" onPointerDown="{{{{pkDown}}}}" onPointerMove="{{{{pkMove}}}}" onPointerUp="{{{{pkUp}}}}" onPointerCancel="{{{{pkUp}}}}" style="position:absolute;inset:0;background:transparent;cursor:grab;z-index:1;touch-action:none"></div>
<div style="position:absolute;left:185px;top:300px;transform:translate(-50%, -100%);display:flex;flex-direction:column;align-items:center;z-index:2;pointer-events:none"><sc-if value="{{{{pkStill}}}}" hint-placeholder-val="{{{{true}}}}"><div style="background:#0B3E91;color:#FFFFFF;font-size:12px;font-weight:600;padding:7px 12px;border-radius:16px;white-space:nowrap;margin-bottom:6px">{{{{pkMark}}}} · {{{{pickupKind}}}}</div></sc-if><div style="width:26px;height:26px;border-radius:13px;background:{BLUE};display:flex;align-items:center;justify-content:center"><div style="width:7px;height:7px;background:#FFFFFF;border-radius:1px"></div></div><div style="width:3px;height:18px;background:{BLUE}"></div></div>
<sc-if value="{{{{pLimit}}}}" hint-placeholder-val="{{{{false}}}}"><div style="position:absolute;left:16px;right:16px;top:84px;background:#0B3E91;color:#FFFFFF;border-radius:12px;padding:10px 14px;font-size:13px;z-index:3">Puedes mover el punto hasta 200 m de tu ubicación.</div></sc-if>
{backbtn('pickupBack')}
<button type="button" onClick="{{{{pickupCenter}}}}" aria-label="Mi ubicación" style="position:absolute;right:14px;bottom:{{{{pkLocBottom}}}};width:48px;height:48px;border-radius:24px;border:none;background:#FFFFFF;box-shadow:0 4px 12px rgba(17,24,39,0.16);display:flex;align-items:center;justify-content:center;cursor:pointer;z-index:3">{ic("loc",22,"#111827")}</button>
<sc-if value="{{{{pickupSd}}}}" hint-placeholder-val="{{{{false}}}}">{sin_destino.hoja_recogida(VEH)}</sc-if>
<sc-if value="{{{{pickupPlain}}}}" hint-placeholder-val="{{{{true}}}}">
<div style="{SHEET}padding:16px 16px 24px;display:flex;flex-direction:column;gap:12px;z-index:3">
<div style="position:relative;display:flex;align-items:center;justify-content:center;min-height:32px"><p style="margin:0;font-size:17px;font-weight:700;color:#111827">{{{{tx0}}}}</p><button type="button" onClick="{{{{typePickup}}}}" aria-label="Buscar punto de partida" style="position:absolute;right:0;width:44px;height:44px;border:none;background:transparent;display:flex;align-items:center;justify-content:center;cursor:pointer">{ic("search",20,"#111827")}</button></div>
<p style="margin:-6px 0 0;text-align:center;font-size:13px;color:#4B5563">{{{{tx1}}}}</p>
<div style="border:1px solid #E5E7EB;border-radius:10px;padding:10px 14px;display:flex;flex-direction:column;gap:2px;min-height:52px;justify-content:center"><span style="font-size:15px;color:#111827">{{{{pickupStreet}}}}</span><span style="font-size:12px;color:#4B5563">{{{{pickupNear}}}}</span></div>
<button type="button" onClick="{{{{confirmPickup}}}}" style="min-height:56px;border:none;border-radius:28px;background:{BLUE};color:#FFFFFF;font-size:17px;font-weight:600;cursor:pointer;width:100%">{{{{tx2}}}}</button>
</div>
</sc-if>
</sc-if>

<sc-if value="{{{{isRoute}}}}" hint-placeholder-val="{{{{false}}}}">
{ROUTE_SVG}
{backbtn('routeBack')}
<button type="button" onClick="{{{{editTrip}}}}" aria-label="Editar origen y destino" style="position:absolute;left:76px;right:16px;top:20px;min-height:52px;border:none;border-radius:16px;background:#FFFFFF;box-shadow:0 4px 14px rgba(17,24,39,0.14);padding:6px 14px;display:flex;align-items:center;gap:10px;cursor:pointer;text-align:left;z-index:3"><span style="flex:1;display:flex;flex-direction:column;gap:2px;min-width:0"><span style="font-size:12px;color:#4B5563;white-space:nowrap;overflow:hidden;text-overflow:ellipsis">{{{{origin}}}}</span><span style="font-size:15px;font-weight:700;white-space:nowrap;overflow:hidden;text-overflow:ellipsis">{{{{dest}}}}</span></span>{ic("search",18,"#4B5563")}</button>
<div style="position:absolute;left:0;right:0;bottom:0;font-family:Roboto, sans-serif;color:#111827;z-index:3">
<div style="display:flex;gap:8px;padding:0 12px 8px">
<span style="height:32px;display:flex;align-items:center;gap:6px;white-space:nowrap;flex:none;text-shadow:-1px -1px 1px #FFFFFF,1px -1px 1px #FFFFFF,-1px 1px 1px #FFFFFF,1px 1px 1px #FFFFFF,0 0 5px #FFFFFF"><span class="mi" style="font-size:18px;color:{BLUE}">route</span><span style="font-size:13px;font-weight:800">9 min · 3.4 km · Llegada {{{{arrival}}}}</span></span>
<sc-if value="{{{{showDemand}}}}" hint-placeholder-val="{{{{true}}}}"><button type="button" onClick="{{{{openDemand}}}}" aria-label="Demanda en tu zona" style="height:32px;border:none;background:transparent;text-shadow:-1px -1px 1px #FFFFFF,1px -1px 1px #FFFFFF,-1px 1px 1px #FFFFFF,1px 1px 1px #FFFFFF,0 0 5px #FFFFFF;display:flex;align-items:center;gap:6px;padding:0 4px;margin-left:auto;flex:none;cursor:pointer;font-family:inherit">
<span class="mi" style="font-size:19px;color:#111827">{{{{demandVehicle}}}}</span>
<span style="position:relative;width:50px;height:22px;display:flex;align-items:center">
<span style="position:absolute;left:0;right:0;height:6px;box-sizing:border-box;border:1px solid #FFFFFF;border-radius:3px;background:#4B5563"></span>
<span style="{{{{demandFill}}}}"></span>
<span style="{{{{demandKnob}}}}">$<span class="mi" style="font-size:10px;margin-left:-1px">bolt</span></span>
</span>
<span class="mi" style="font-size:19px;color:#111827">emoji_people</span>
</button></sc-if>
</div>
<div style="background:#FFFFFF;border-radius:28px 28px 0 0;box-shadow:0 -6px 28px rgba(0,0,0,0.15), 0 -1px 0 4px rgba(0,0,0,0.12);padding:7px 12px 12px;display:flex;flex-direction:column">
<div role="button" tabindex="0" aria-label="{{{{routeToggleLabel}}}}" onClick="{{{{routeTap}}}}" onPointerDown="{{{{routeDown}}}}" onPointerUp="{{{{routeUp}}}}" style="display:flex;flex-direction:column;align-items:center;cursor:pointer;touch-action:none;user-select:none;-webkit-user-select:none;padding-top:2px">
<div style="width:36px;height:4px;border-radius:2px;background:#D1D5DB"></div>
<div style="display:flex;align-items:center;justify-content:center;gap:4px;margin:6px 0 8px;font-size:11px;font-weight:600;color:#4B5563"><span class="mi" style="font-size:14px">{{{{routeHintIcon}}}}</span>{{{{routeHint}}}}</div>
</div>
<sc-if value="{{{{showCarousel}}}}" hint-placeholder-val="{{{{false}}}}">
<div role="tablist" aria-label="Servicios" style="display:flex;gap:8px;overflow-x:auto;padding:0 2px 8px;scrollbar-width:none;flex:none">
<button type="button" role="tab" aria-selected="{{{{svcSel_0}}}}" onClick="{{{{svcPick_0}}}}" style="{{{{svcTabStyle_0}}}}"><span style="{{{{svcImgStyle_0}}}}">{VEH[0]}</span><span style="line-height:1.15">{{{{svcLab_0}}}}</span></button><sc-if value="{{{{evMore}}}}" hint-placeholder-val="{{{{true}}}}"><button type="button" role="tab" aria-selected="{{{{svcSel_1}}}}" onClick="{{{{svcPick_1}}}}" style="{{{{svcTabStyle_1}}}}"><span style="{{{{svcImgStyle_1}}}}">{VEH[1]}</span><span style="line-height:1.15">{{{{svcLab_1}}}}</span></button><button type="button" role="tab" aria-selected="{{{{svcSel_2}}}}" onClick="{{{{svcPick_2}}}}" style="{{{{svcTabStyle_2}}}}"><span style="{{{{svcImgStyle_2}}}}"><sc-if value="{{{{isRideMode}}}}" hint-placeholder-val="{{{{true}}}}">{VEH[2]}</sc-if><sc-if value="{{{{isParcel}}}}" hint-placeholder-val="{{{{false}}}}"><span class="mi" style="font-size:30px;line-height:1;color:{BLUE};display:block;text-align:center">local_shipping</span></sc-if></span><span style="line-height:1.15">{{{{svcLab_2}}}}</span></button></sc-if>
</div>
</sc-if>
<sc-if value="{{{{showOfferRow}}}}" hint-placeholder-val="{{{{true}}}}"><div role="button" tabindex="0" aria-label="Tú eliges tu precio" onClick="{{{{pickOffer}}}}" style="{{{{rowOffer}}}}"><span style="{{{{tileOffer}}}}"><sc-if value="{{{{svcIs_0}}}}" hint-placeholder-val="{{{{true}}}}"><span style="display:block;width:44px;line-height:0">{VEH[0]}</span></sc-if><sc-if value="{{{{svcIs_1}}}}" hint-placeholder-val="{{{{false}}}}"><span style="display:block;width:44px;line-height:0">{VEH[1]}</span></sc-if><sc-if value="{{{{svcIs_2}}}}" hint-placeholder-val="{{{{false}}}}"><span style="display:block;width:44px;line-height:0"><sc-if value="{{{{isRideMode}}}}" hint-placeholder-val="{{{{true}}}}">{VEH[2]}</sc-if><sc-if value="{{{{isParcel}}}}" hint-placeholder-val="{{{{false}}}}"><span class="mi" style="font-size:30px;line-height:1;color:{BLUE};display:block;text-align:center">local_shipping</span></sc-if></span></sc-if></span><span style="flex:1;min-width:0;display:flex;flex-direction:column;gap:1px"><span style="display:flex;align-items:center;gap:6px;font-size:15.5px;font-weight:800;white-space:nowrap;overflow:hidden;text-overflow:ellipsis">{{{{svcName}}}}<span style="display:flex;align-items:center;font-size:11px;font-weight:700;color:#4B5563"><sc-if value="{{{{isRideMode}}}}" hint-placeholder-val="{{{{true}}}}"><span class="mi" style="font-size:12px">person</span>1</sc-if><sc-if value="{{{{isParcel}}}}" hint-placeholder-val="{{{{false}}}}"><span class="mi" style="font-size:12px;margin-right:3px">inventory_2</span>Paquete</sc-if></span></span><span style="font-size:12.5px;font-weight:500;color:#4B5563;line-height:1.4">Tú eliges tu precio</span></span><sc-if value="{{{{offerOn}}}}" hint-placeholder-val="{{{{true}}}}"><span style="display:flex;align-items:center;gap:5px;flex:none">{precio.stepper()}</span></sc-if><sc-if value="{{{{offerOff}}}}" hint-placeholder-val="{{{{false}}}}"><span style="font-size:15px;font-weight:800;color:#111827;white-space:nowrap">{{{{offerText}}}}</span></sc-if></div></sc-if>
{precio.WARN}
{precio.fila_conductor(VEH)}
<sc-if value="{{{{showFixedRow}}}}" hint-placeholder-val="{{{{true}}}}"><div role="button" tabindex="0" aria-label="Precio fijo" onClick="{{{{pickFixed}}}}" style="{{{{rowFixed}}}}"><span style="{{{{tileFixed}}}}"><sc-if value="{{{{svcIs_0}}}}" hint-placeholder-val="{{{{true}}}}"><span style="display:block;width:44px;line-height:0">{VEH[0]}</span></sc-if><sc-if value="{{{{svcIs_1}}}}" hint-placeholder-val="{{{{false}}}}"><span style="display:block;width:44px;line-height:0">{VEH[1]}</span></sc-if><sc-if value="{{{{svcIs_2}}}}" hint-placeholder-val="{{{{false}}}}"><span style="display:block;width:44px;line-height:0"><sc-if value="{{{{isRideMode}}}}" hint-placeholder-val="{{{{true}}}}">{VEH[2]}</sc-if><sc-if value="{{{{isParcel}}}}" hint-placeholder-val="{{{{false}}}}"><span class="mi" style="font-size:30px;line-height:1;color:{BLUE};display:block;text-align:center">local_shipping</span></sc-if></span></sc-if></span><span style="flex:1;min-width:0;display:flex;flex-direction:column;gap:1px"><span style="display:flex;align-items:center;gap:6px;font-size:15.5px;font-weight:800;white-space:nowrap;overflow:hidden;text-overflow:ellipsis">{{{{svcName}}}}<span style="display:flex;align-items:center;font-size:11px;font-weight:700;color:#4B5563"><sc-if value="{{{{isRideMode}}}}" hint-placeholder-val="{{{{true}}}}"><span class="mi" style="font-size:12px">person</span>1</sc-if><sc-if value="{{{{isParcel}}}}" hint-placeholder-val="{{{{false}}}}"><span class="mi" style="font-size:12px;margin-right:3px">inventory_2</span>Paquete</sc-if></span></span><span style="font-size:12.5px;font-weight:500;color:#4B5563;line-height:1.4">Precio fijo</span></span><sc-if value="{{{{noCoupon}}}}" hint-placeholder-val="{{{{true}}}}"><span style="{{{{fixedPriceStyle}}}}">{{{{fixedText}}}}</span></sc-if><sc-if value="{{{{hasCoupon}}}}" hint-placeholder-val="{{{{false}}}}"><span style="display:flex;flex-direction:column;align-items:flex-end;flex:none"><span style="display:flex;align-items:baseline;gap:5px"><span style="font-size:12px;font-weight:700;color:#4B5563">Pagarás</span><span style="{{{{fixedPriceStyle}}}}">{{{{couponPrice}}}}</span></span><span style="display:flex;align-items:center;gap:5px"><span style="background:#ECFDF3;color:#16A34A;border-radius:6px;padding:1px 5px;font-size:11px;font-weight:800">{{{{couponDisc}}}}</span><span style="font-size:11px;font-weight:700;color:#4B5563;text-decoration:line-through">{{{{couponBase}}}}</span></span></span></sc-if></div></sc-if>
<sc-if value="{{{{routeOpen}}}}" hint-placeholder-val="{{{{true}}}}">
<div style="display:flex;flex-direction:column">
<div style="height:8px"></div>
<sc-if value="{{{{showCouponBar}}}}" hint-placeholder-val="{{{{true}}}}"><button type="button" onClick="{{{{openCoupons}}}}" style="{{{{couponBarStyle}}}}"><span class="mi" style="font-size:16px">local_offer</span>{{{{couponBarText}}}}<sc-if value="{{{{couponAppliedFixed}}}}" hint-placeholder-val="{{{{false}}}}"><span style="color:{BLUE};margin-left:2px">Cambiar</span></sc-if></button></sc-if>
<sc-if value="{{{{offerOn}}}}" hint-placeholder-val="{{{{true}}}}"><span style="margin:8px 6px 8px;font-size:11.5px;font-weight:700;color:#4B5563;display:block">{{{{suggestText}}}}</span></sc-if><sc-if value="{{{{offerOff}}}}" hint-placeholder-val="{{{{false}}}}"><div style="height:10px"></div></sc-if>
<div style="height:1px;background:#E5E7EB;margin:0 2px"></div>
<div style="display:flex;align-items:center;gap:6px;min-height:44px;padding:0 4px">
<button type="button" onClick="{{{{openPay}}}}" style="flex:1;display:flex;align-items:center;gap:10px;border:none;background:transparent;padding:10px 0;cursor:pointer;font-family:inherit;color:#111827;text-align:left"><span class="mi" style="{{{{payIconStyle}}}}">{{{{payIcon}}}}</span><span style="flex:1;display:flex;flex-direction:column;font-size:15px;font-weight:800">{{{{payLabel}}}}<sc-if value="{{{{payUsedOn}}}}" hint-placeholder-val="{{{{false}}}}"><span style="font-size:12px;font-weight:700;color:#16A34A">{{{{payUsed}}}}</span></sc-if></span><span class="mi" style="font-size:18px;color:#4B5563">chevron_right</span></button>
<button type="button" onClick="{{{{openWhen}}}}" aria-label="Cuándo" style="display:flex;align-items:center;gap:4px;border:none;background:transparent;padding:8px 10px;border-radius:99px;cursor:pointer;font-family:inherit;color:#111827"><span class="mi" style="font-size:18px;color:#4B5563">schedule</span><span style="font-size:13px;font-weight:800">{{{{routeWhenLabel}}}}</span></button>
</div>
</div>
<sc-if value="{{{{mixShow}}}}" hint-placeholder-val="{{{{true}}}}"><button type="button" role="switch" aria-checked="{{{{mixOn}}}}" aria-label="Usar mi billetera" onClick="{{{{mixTap}}}}" style="display:flex;align-items:center;gap:12px;border:none;border-radius:14px;background:#E6EEFC;padding:9px 12px;margin:2px 2px 10px;cursor:pointer;font-family:inherit;color:#111827;text-align:left"><span class="mi" style="font-size:22px;color:{BLUE}">account_balance_wallet</span><span style="flex:1;display:flex;flex-direction:column;gap:2px"><span style="font-size:14px;font-weight:800">{{{{mixTitle}}}}</span><sc-if value="{{{{mixOffer}}}}" hint-placeholder-val="{{{{false}}}}"><span style="font-size:12px;line-height:1.3;color:#4B5563">El viaje pasa a precio fijo</span></sc-if></span><span style="{{{{mixTrack}}}}"><span style="{{{{mixKnob}}}}"></span></span></button></sc-if>
</sc-if>
<button type="button" onClick="{{{{request}}}}" style="height:52px;margin:0 2px;border:none;border-radius:26px;background:{BLUE};color:#FFFFFF;font-family:inherit;font-size:16px;font-weight:900;cursor:pointer">{{{{requestLabel}}}}</button>
</div>
</div>

<sc-if value="{{{{demandOpen}}}}" hint-placeholder-val="{{{{false}}}}">
<div aria-hidden="true" onClick="{{{{closeDemand}}}}" style="position:absolute;inset:0;background:rgba(17,24,39,0.35);z-index:8;cursor:pointer"></div>
<div style="position:absolute;left:0;right:0;bottom:0;background:#FFFFFF;border-radius:24px 24px 0 0;padding:18px 20px 16px;z-index:9;font-family:Roboto,sans-serif;color:#111827;display:flex;flex-direction:column">
<div style="display:flex;align-items:center;gap:10px"><span style="{{{{demandBadge}}}}">$<span class="mi" style="font-size:14px">bolt</span></span><span style="font-size:20px;font-weight:900">{{{{demandTitle}}}}</span></div>
<p style="margin:8px 0 0;font-size:14px;line-height:1.4">{{{{demandDetail}}}}</p>
<div style="position:relative;height:16px;margin-top:18px;display:flex;align-items:center"><span style="position:absolute;left:0;right:0;height:8px;border-radius:5px;background:linear-gradient(90deg,#16A34A,#84A60E,#D99A00,#EA6A0A,#DC2626)"></span><span style="{{{{demandScaleKnob}}}}"></span></div>
<div style="display:flex;justify-content:space-between;margin-top:6px;font-size:11px;color:#4B5563"><span>Más conductores</span><span>Más pedidos</span></div>
<p style="margin:12px 0 0;font-size:12px;line-height:1.4;color:#4B5563">Se actualiza solo. Si prefieres no pagar más, puedes esperar un momento o programar el viaje para más tarde.</p>
<button type="button" onClick="{{{{closeDemand}}}}" style="{{{{demandBtn}}}}">Entendido</button>
<button type="button" onClick="{{{{cycleDemand}}}}" style="margin-top:10px;align-self:center;min-height:36px;padding:0 14px;border-radius:18px;border:1px dashed #6B7280;background:#FFFFFF;font-size:12px;font-weight:700;color:#374151;cursor:pointer">Simular otro nivel de demanda ›</button>
</div>
</sc-if>
<sc-if value="{{{{routeModal}}}}" hint-placeholder-val="{{{{false}}}}"><button type="button" aria-label="Cerrar" onClick="{{{{closeModal}}}}" style="position:absolute;inset:0;border:none;background:rgba(17,24,39,0.45);z-index:8;cursor:pointer"></button></sc-if>
<sc-if value="{{{{payOpen}}}}" hint-placeholder-val="{{{{false}}}}">
<div style="position:absolute;left:0;right:0;bottom:0;background:#FFFFFF;border-radius:28px 28px 0 0;padding:10px 18px 22px;z-index:9;font-family:Roboto, sans-serif;display:flex;flex-direction:column;gap:8px">
<div style="width:42px;height:4px;border-radius:2px;background:#D1D5DB;align-self:center"></div>
<p style="margin:10px 0 0;font-size:20px;font-weight:900">Métodos de pago</p>
<p style="margin:0 0 6px;font-size:13px;color:#4B5563">Elige cómo prefieres pagar tu viaje.</p>
<sc-for list="{{{{payOptions}}}}" as="o" hint-placeholder-count="3">
<button type="button" onClick="{{{{o.pick}}}}" style="{{{{o.style}}}}"><span class="mi" style="{{{{o.iconStyle}}}}">{{{{o.icon}}}}</span><span style="flex:1;display:flex;flex-direction:column;gap:2px;text-align:left"><span style="font-size:15px;font-weight:800">{{{{o.label}}}}</span><span style="font-size:12px;color:#4B5563">{{{{o.sub}}}}</span></span><span class="mi" style="{{{{o.checkStyle}}}}">check_circle</span></button>
</sc-for>
</div>
</sc-if>
<sc-if value="{{{{whenOpen}}}}" hint-placeholder-val="{{{{false}}}}">
<div style="position:absolute;left:0;right:0;bottom:0;background:#FFFFFF;border-radius:28px 28px 0 0;padding:10px 18px 22px;z-index:9;font-family:Roboto, sans-serif;display:flex;flex-direction:column;gap:4px">
<div style="width:42px;height:4px;border-radius:2px;background:#D1D5DB;align-self:center;margin-bottom:8px"></div>
<sc-for list="{{{{whenOptions}}}}" as="w" hint-placeholder-count="2">
<button type="button" onClick="{{{{w.pick}}}}" style="display:flex;align-items:center;gap:16px;min-height:56px;border:none;background:transparent;padding:0 6px;cursor:pointer;font-family:inherit;color:#111827;text-align:left"><span class="mi" style="font-size:24px;color:#4B5563">{{{{w.icon}}}}</span><span style="flex:1;font-size:16px">{{{{w.label}}}}</span></button>
</sc-for>
<sc-if value="{{{{whenTimes}}}}" hint-placeholder-val="{{{{false}}}}">
<p style="margin:6px 6px 2px;font-size:13px;color:#4B5563">Programa el viaje con al menos 15 minutos de anticipación.</p>
<div style="display:grid;grid-template-columns:1fr 1fr;gap:8px;padding:4px 6px">
<sc-for list="{{{{slotOptions}}}}" as="t" hint-placeholder-count="4">
<button type="button" onClick="{{{{t.pick}}}}" style="min-height:46px;border:1px solid #D1D5DB;border-radius:12px;background:#FFFFFF;font-family:inherit;font-size:14px;font-weight:700;cursor:pointer">{{{{t.label}}}}</button>
</sc-for>
</div>
</sc-if>
</div>
</sc-if>
<sc-if value="{{{{couponOpen}}}}" hint-placeholder-val="{{{{false}}}}">
<div style="position:absolute;left:0;right:0;bottom:0;background:#FFFFFF;border-radius:28px 28px 0 0;padding:10px 18px 22px;z-index:9;font-family:Roboto, sans-serif;display:flex;flex-direction:column;gap:10px">
<div style="width:42px;height:4px;border-radius:2px;background:#D1D5DB;align-self:center"></div>
<p style="margin:8px 0 0;font-size:20px;font-weight:900">Tus cupones</p>
<div style="display:flex;gap:8px;align-items:flex-start"><div style="flex:1;display:flex;flex-direction:column;gap:4px"><div style="min-height:48px;border:1px solid #D1D5DB;border-radius:12px;display:flex;align-items:center;padding:0 12px;font-size:15px;color:#4B5563">Escribe un código</div><span style="font-size:11.5px;color:#4B5563;padding-left:4px">Con un cupón, el viaje va a precio fijo.</span></div><button type="button" style="min-height:48px;padding:0 16px;border:none;border-radius:12px;background:{BLUE};color:#FFFFFF;font-family:inherit;font-size:14px;font-weight:800;cursor:pointer">Agregar</button></div>
<p style="margin:4px 0 0;font-size:12px;font-weight:800;color:#4B5563">{{{{couponSection}}}}</p>
<sc-for list="{{{{couponList}}}}" as="cp" hint-placeholder-count="2">
<div style="display:flex;align-items:center;gap:12px;border:1px solid #E5E7EB;border-radius:14px;padding:12px"><span class="mi" style="font-size:22px;color:{BLUE}">local_offer</span><span style="flex:1;display:flex;flex-direction:column;gap:2px"><span style="font-size:15px;font-weight:800">{{{{cp.title}}}}</span><span style="font-size:12px;color:#4B5563">{{{{cp.sub}}}}</span></span><button type="button" onClick="{{{{cp.pick}}}}" style="min-height:38px;padding:0 14px;border-radius:19px;border:1px solid {BLUE};background:#FFFFFF;color:{BLUE};font-family:inherit;font-size:13px;font-weight:800;cursor:pointer">{{{{cp.action}}}}</button></div>
</sc-for>
<p style="margin:0;font-size:11.5px;color:#4B5563">Solo se usa un cupón por viaje. Los de regalo se cargan en una sola cuenta.</p>
</div>
</sc-if>
</sc-if>

<sc-if value="{{{{isSearching}}}}" hint-placeholder-val="{{{{false}}}}">
<div aria-hidden="true" style="position:absolute;left:50%;top:330px;width:260px;height:260px;margin-left:-130px;margin-top:-130px;border-radius:50%;background:rgba(11,87,208,0.07);border:1px solid rgba(11,87,208,0.25);pointer-events:none"></div>
<div aria-hidden="true" style="position:absolute;left:50%;top:330px;width:150px;height:150px;margin-left:-75px;margin-top:-75px;border-radius:50%;background:#E6EEFC;border:1px solid rgba(11,87,208,0.25);pointer-events:none"></div>
<div aria-hidden="true" style="position:absolute;left:50%;top:330px;transform:translate(-50%, -100%);display:flex;flex-direction:column;align-items:center;margin-top:9px;pointer-events:none"><div style="width:40px;height:40px;border-radius:10px;background:{BLUE};border:2px solid #FFFFFF;box-shadow:0 4px 10px rgba(11,87,208,0.35);display:flex;align-items:center;justify-content:center"><svg width="20" height="20" viewBox="0 0 24 24" fill="#FFFFFF"><circle cx="12" cy="8" r="4"></circle><path d="M4 20c1-4 4.5-6 8-6s7 2 8 6z"></path></svg></div><div style="width:3px;height:20px;background:{BLUE}"></div><div style="width:16px;height:16px;border-radius:50%;background:{BLUE};border:2px solid #FFFFFF;box-sizing:border-box;margin-top:-4px"></div></div>
{backbtn('cancelSearch')}
<div style="{SHEET}padding:12px 16px 22px;display:flex;flex-direction:column;gap:10px;background:#F1F3F6">
<div style="background:#FFFFFF;border:1px solid #E5E7EB;border-radius:16px;padding:14px 14px 12px;display:flex;flex-direction:column;gap:10px">
<div style="display:flex;align-items:center;gap:12px">
<span style="width:40px;height:40px;border-radius:20px;background:#E6EEFC;display:flex;align-items:center;justify-content:center;flex:none"><svg aria-hidden="true" width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="{BLUE}" stroke-width="2.2"><circle cx="12" cy="12" r="8"></circle><circle cx="12" cy="12" r="3.5"></circle></svg></span>
<span style="flex:1;display:flex;flex-direction:column;gap:2px;min-width:0"><span style="font-size:18px;font-weight:700;color:#111827">{{{{srchTitle}}}}</span><span style="font-size:13px;color:#4B5563">{{{{tx3}}}}</span><sc-if value="{{{{srchFixed}}}}" hint-placeholder-val="{{{{false}}}}"><span style="font-size:15px;font-weight:800;color:#111827;margin-top:4px">{{{{srchFixedText}}}}</span></sc-if></span>
<span style="font-size:16px;font-weight:700;color:#111827;align-self:flex-start">2:53</span>
</div>
<div style="height:4px;border-radius:2px;background:#E5E7EB;overflow:hidden"><div style="height:4px;width:96%;background:{BLUE};border-radius:2px"></div></div>
<span style="font-size:13px;font-weight:700;color:{BLUE}">10 vehículos disponibles cerca</span>
</div>
<sc-if value="{{{{showAuto}}}}" hint-placeholder-val="{{{{true}}}}"><button type="button" onClick="{{{{toggleAuto}}}}" role="switch" aria-checked="{{{{autoChecked}}}}" style="background:#FFFFFF;border:1px solid #E5E7EB;border-radius:16px;padding:12px 14px;display:flex;align-items:center;gap:12px;cursor:pointer;text-align:left">
<span style="flex:1;display:flex;flex-direction:column;gap:3px"><span style="font-size:14px;font-weight:600;color:#111827">Aceptar automáticamente al más cercano</span><span style="font-size:12px;color:#4B5563">Se elegirá la oferta con menor tiempo de llegada.</span></span>
<span style="{{{{autoTrack}}}}"><span style="{{{{autoKnob}}}}"></span></span>
</button></sc-if>
<button type="button" onClick="{{{{cancelSearch}}}}" style="min-height:48px;border:1.5px solid #E8A0A0;border-radius:24px;background:#FFFFFF;font-size:16px;font-weight:600;color:#D92D20;cursor:pointer;display:flex;align-items:center;justify-content:center;gap:10px"><span aria-hidden="true" style="font-size:18px">✕</span>{{{{srchCancel}}}}</button>
</div>
</sc-if>

<sc-if value="{{{{isOffers}}}}" hint-placeholder-val="{{{{false}}}}">
<div style="position:absolute;inset:0;padding:12px 14px 20px;display:flex;flex-direction:column;gap:12px;font-family:Roboto, sans-serif;color:#111827;z-index:3;overflow:auto">
<div style="background:#FFFFFF;border-radius:22px;box-shadow:0 5px 16px rgba(0,0,0,0.15);padding:12px 10px 12px 6px;display:flex;align-items:center;gap:4px">
<button type="button" onClick="{{{{ecOut}}}}" aria-label="Ir al inicio; tu servicio sigue" style="flex:none;width:44px;height:44px;border:none;border-radius:22px;background:transparent;padding:0;display:flex;align-items:center;justify-content:center;cursor:pointer">{ic("back",22,"#111827",2.2)}</button>
<div style="flex:1;min-width:0;display:flex;flex-direction:column;gap:4px"><span style="font-size:20px;font-weight:900">{{{{offersTitle}}}}</span><span style="display:flex;align-items:center;gap:6px;font-size:12px;font-weight:700;color:#4B5563;white-space:nowrap;overflow:hidden"><span class="mi" style="font-size:16px;color:{BLUE}">verified_user</span><span style="overflow:hidden;text-overflow:ellipsis">{{{{tx4}}}}</span></span></div>
<button type="button" onClick="{{{{cancelSearch}}}}" style="flex:none;border:none;border-radius:99px;background:#FEF2F2;color:#D92D20;padding:10px 14px;font-family:inherit;font-size:13px;font-weight:800;cursor:pointer">Cancelar</button>
</div>
<sc-for list="{{{{offerCards}}}}" as="of" hint-placeholder-count="2">
<div style="background:#FFFFFF;border:1px solid #E5E7EB;border-radius:24px;box-shadow:0 5px 16px rgba(0,0,0,0.15);overflow:hidden;flex:none">
<div style="height:4px;background:#E5E7EB"><div style="{{{{of.barStyle}}}}"></div></div>
<div style="padding:14px;display:flex;flex-direction:column">
<div style="display:flex;align-items:flex-start;gap:12px">
<span style="width:62px;height:62px;border-radius:31px;background:#E6EEFC;display:flex;align-items:center;justify-content:center;flex:none"><span class="mi" style="font-size:26px;color:{BLUE}">person</span></span>
<span style="flex:1;min-width:0;display:flex;flex-direction:column;gap:2px"><span style="font-size:16px;font-weight:900">{{{{of.name}}}}</span><span style="font-size:12px;font-weight:700;color:#4B5563">★ {{{{of.rating}}}} · {{{{of.trips}}}} viajes</span><span style="font-size:12px;color:#4B5563">{{{{of.vehicle}}}}</span></span>
<span style="display:flex;flex-direction:column;align-items:flex-end;gap:6px;flex:none"><span style="font-size:26px;font-weight:900;color:{BLUE}">{{{{of.price}}}}</span><sc-if value="{{{{of.yours}}}}" hint-placeholder-val="{{{{true}}}}"><span style="background:#ECFDF3;color:#16A34A;border-radius:99px;padding:4px 8px;font-size:11px;font-weight:800">Tu tarifa</span></sc-if></span>
</div>
<sc-if value="{{{{umbHours}}}}" hint-placeholder-val="{{{{true}}}}"><span style="{{{{of.umbStyle}}}}"><span class="mi" style="{{{{of.umbIconStyle}}}}">{{{{of.umbIcon}}}}</span>{{{{of.umbText}}}}</span></sc-if>
<div style="display:flex;gap:8px;margin-top:10px">
<span style="flex:1;display:flex;align-items:center;justify-content:center;gap:5px;background:#F1F3F6;border-radius:12px;padding:9px 8px;font-size:12.5px;font-weight:800"><span class="mi" style="font-size:15px;color:{BLUE}">schedule</span>{{{{of.eta}}}}</span>
<span style="flex:1;display:flex;align-items:center;justify-content:center;gap:5px;background:#F1F3F6;border-radius:12px;padding:9px 8px;font-size:12.5px;font-weight:800"><span class="mi" style="font-size:15px;color:{BLUE}">near_me</span>{{{{of.km}}}}</span>
</div>
<div style="display:flex;gap:8px;margin-top:12px">
<button type="button" onClick="{{{{of.reject}}}}" style="flex:2;min-height:50px;border:1px solid #D1D5DB;border-radius:16px;background:#FFFFFF;color:#111827;font-family:inherit;font-size:14px;font-weight:600;cursor:pointer">Rechazar</button>
<button type="button" onClick="{{{{of.accept}}}}" style="flex:3;min-height:50px;border:none;border-radius:16px;background:{BLUE};color:#FFFFFF;font-family:inherit;font-size:16px;font-weight:900;cursor:pointer">Aceptar · {{{{of.secs}}}} s</button>
</div>
</div>
</div>
</sc-for>
<sc-if value="{{{{isRideMode}}}}" hint-placeholder-val="{{{{true}}}}"><button type="button" onClick="{{{{toggleNight}}}}" style="align-self:center;flex:none;min-height:36px;padding:0 14px;border-radius:18px;border:1px dashed #6B7280;background:#FFFFFF;font-size:12px;font-weight:700;color:#374151;cursor:pointer">{{{{nightSimLabel}}}}</button></sc-if>
</div>
</sc-if>


<sc-if value="{{{{isParcelForm}}}}" hint-placeholder-val="{{{{false}}}}">{ROUTE_SVG}<button type="button" onClick="{{{{pkgFill}}}}" style="position:absolute;right:14px;top:20px;min-height:40px;padding:0 14px;border-radius:20px;border:1px dashed #6B7280;background:#FFFFFF;font-size:12px;font-weight:700;color:#374151;cursor:pointer;z-index:3">Simular: datos completos ›</button><div style="{SHEET}z-index:3;font-family:Roboto,sans-serif;color:#111827;padding:8px 0 0;display:flex;flex-direction:column"><div style="width:42px;height:4px;border-radius:2px;background:#D1D5DB;align-self:center"></div><div style="display:flex;align-items:center;padding:4px 16px 4px 6px"><button type="button" onClick="{{{{pkgBack}}}}" aria-label="Volver al precio" style="width:44px;height:44px;border:none;background:transparent;display:flex;align-items:center;justify-content:center;cursor:pointer;padding:0"><span class="mi" style="font-size:24px;color:#111827">arrow_back</span></button><span style="font-size:19px;font-weight:900">Detalles de la solicitud</span></div><div class="nosb" style="margin:0 18px 8px;padding:8px 12px;border:1px solid #E5E7EB;border-radius:16px;background:#F1F3F6;max-height:470px;overflow-y:auto"><p style="margin:0;font-size:15px;font-weight:900">Datos del paquete</p><button type="button" onClick="{{{{pkgT0}}}}" aria-expanded="{{{{pkgX0}}}}" style="width:100%;min-height:48px;border:none;background:transparent;padding:4px 0;display:flex;align-items:center;gap:8px;font-family:inherit;color:#111827;text-align:left;cursor:pointer"><span class="mi" style="{{{{pkgI0}}}}">{{{{pkgC0}}}}</span><span style="flex:1;min-width:0;display:flex;flex-direction:column"><span style="font-size:14px;font-weight:800">Remitente</span><sc-if value="{{{{pkgH0}}}}" hint-placeholder-val="{{{{true}}}}"><span style="font-size:12px;color:#4B5563;white-space:nowrap;overflow:hidden;text-overflow:ellipsis">{{{{pkgS0}}}}</span></sc-if></span><span class="mi" style="font-size:24px;color:#4B5563">{{{{pkgA0}}}}</span></button><sc-if value="{{{{pkgO0}}}}" hint-placeholder-val="{{{{false}}}}"><div style="display:flex;flex-direction:column;gap:8px;padding:2px 0 8px"><label for="pk-fn" style="display:flex;flex-direction:column;gap:4px;font-size:12px;color:#4B5563">Nombre del remitente<input id="pk-fn" type="text" value="{{{{pkgFN}}}}" onInput="{{{{pkgSetFN}}}}" onChange="{{{{pkgSetFN}}}}" style="min-height:48px;box-sizing:border-box;width:100%;border:1px solid #D1D5DB;border-radius:12px;padding:0 12px;font-family:inherit;font-size:16px;color:#111827;background:#FFFFFF;outline-color:#0B57D0"></label><label for="pk-fp" style="display:flex;flex-direction:column;gap:4px;font-size:12px;color:#4B5563">Teléfono del remitente<input id="pk-fp" type="tel" value="{{{{pkgFP}}}}" onInput="{{{{pkgSetFP}}}}" onChange="{{{{pkgSetFP}}}}" style="min-height:48px;box-sizing:border-box;width:100%;border:1px solid #D1D5DB;border-radius:12px;padding:0 12px;font-family:inherit;font-size:16px;color:#111827;background:#FFFFFF;outline-color:#0B57D0"></label></div></sc-if><div style="height:1px;background:#E5E7EB;margin:4px 0"></div><button type="button" onClick="{{{{pkgT1}}}}" aria-expanded="{{{{pkgX1}}}}" style="width:100%;min-height:48px;border:none;background:transparent;padding:4px 0;display:flex;align-items:center;gap:8px;font-family:inherit;color:#111827;text-align:left;cursor:pointer"><span class="mi" style="{{{{pkgI1}}}}">{{{{pkgC1}}}}</span><span style="flex:1;min-width:0;display:flex;flex-direction:column"><span style="font-size:14px;font-weight:800">Destinatario</span><sc-if value="{{{{pkgH1}}}}" hint-placeholder-val="{{{{true}}}}"><span style="font-size:12px;color:#4B5563;white-space:nowrap;overflow:hidden;text-overflow:ellipsis">{{{{pkgS1}}}}</span></sc-if></span><span class="mi" style="font-size:24px;color:#4B5563">{{{{pkgA1}}}}</span></button><sc-if value="{{{{pkgO1}}}}" hint-placeholder-val="{{{{false}}}}"><div style="display:flex;flex-direction:column;gap:8px;padding:2px 0 8px"><label for="pk-tn" style="display:flex;flex-direction:column;gap:4px;font-size:12px;color:#4B5563">Nombre del destinatario<input id="pk-tn" type="text" value="{{{{pkgTN}}}}" onInput="{{{{pkgSetTN}}}}" onChange="{{{{pkgSetTN}}}}" style="min-height:48px;box-sizing:border-box;width:100%;border:1px solid #D1D5DB;border-radius:12px;padding:0 12px;font-family:inherit;font-size:16px;color:#111827;background:#FFFFFF;outline-color:#0B57D0"></label><label for="pk-tp" style="display:flex;flex-direction:column;gap:4px;font-size:12px;color:#4B5563">Teléfono del destinatario<input id="pk-tp" type="tel" value="{{{{pkgTP}}}}" onInput="{{{{pkgSetTP}}}}" onChange="{{{{pkgSetTP}}}}" style="min-height:48px;box-sizing:border-box;width:100%;border:1px solid #D1D5DB;border-radius:12px;padding:0 12px;font-family:inherit;font-size:16px;color:#111827;background:#FFFFFF;outline-color:#0B57D0"></label></div></sc-if><div style="height:1px;background:#E5E7EB;margin:4px 0"></div><button type="button" onClick="{{{{pkgT2}}}}" aria-expanded="{{{{pkgX2}}}}" style="width:100%;min-height:48px;border:none;background:transparent;padding:4px 0;display:flex;align-items:center;gap:8px;font-family:inherit;color:#111827;text-align:left;cursor:pointer"><span class="mi" style="{{{{pkgI2}}}}">{{{{pkgC2}}}}</span><span style="flex:1;min-width:0;display:flex;flex-direction:column"><span style="font-size:14px;font-weight:800">Descripción y fotos (opcional)</span><sc-if value="{{{{pkgH2}}}}" hint-placeholder-val="{{{{true}}}}"><span style="font-size:12px;color:#4B5563;white-space:nowrap;overflow:hidden;text-overflow:ellipsis">{{{{pkgS2}}}}</span></sc-if></span><span class="mi" style="font-size:24px;color:#4B5563">{{{{pkgA2}}}}</span></button><sc-if value="{{{{pkgO2}}}}" hint-placeholder-val="{{{{false}}}}"><div style="display:flex;flex-direction:column;gap:8px;padding:2px 0 8px"><label for="pk-d" style="display:flex;flex-direction:column;gap:4px;font-size:12px;color:#4B5563">Descripción del paquete<input id="pk-d" type="text" value="{{{{pkgD}}}}" onInput="{{{{pkgSetD}}}}" onChange="{{{{pkgSetD}}}}" style="min-height:48px;box-sizing:border-box;width:100%;border:1px solid #D1D5DB;border-radius:12px;padding:0 12px;font-family:inherit;font-size:16px;color:#111827;background:#FFFFFF;outline-color:#0B57D0"></label><button type="button" onClick="{{{{pkgPhoto}}}}" style="min-height:48px;border:1px solid #D1D5DB;border-radius:24px;background:#FFFFFF;color:#0B57D0;font-family:inherit;font-size:14px;font-weight:700;display:flex;align-items:center;justify-content:center;gap:8px;cursor:pointer"><span class="mi" style="font-size:20px">add_a_photo</span>Tomar foto del paquete ({{{{pkgN}}}}/4)</button></div></sc-if></div><sc-if value="{{{{pkgErr}}}}" hint-placeholder-val="{{{{false}}}}"><p role="alert" style="margin:0 18px 8px;font-size:13px;font-weight:700;color:#D92D20">Completa remitente y destinatario para el envío.</p></sc-if><div style="border-top:1px solid #E5E7EB;padding:10px 18px 18px"><button type="button" onClick="{{{{pkgNext}}}}" style="width:100%;height:54px;border:none;border-radius:27px;background:#0B57D0;color:#FFFFFF;font-family:inherit;font-size:16px;font-weight:900;cursor:pointer">Continuar</button></div></div></sc-if>
<sc-if value="{{{{isTripState}}}}" hint-placeholder-val="{{{{false}}}}">
<sc-if value="{{{{routeKnown}}}}" hint-placeholder-val="{{{{true}}}}">{ROUTE_SVG}</sc-if>
<div aria-hidden="true" style="{{{{motoStyle}}}}"><svg width="34" height="34" viewBox="0 0 24 24"><circle cx="12" cy="12" r="11" fill="#FFFFFF"></circle><circle cx="7" cy="15" r="2.6" fill="none" stroke="#0B3E91" stroke-width="1.8"></circle><circle cx="17" cy="15" r="2.6" fill="none" stroke="#0B3E91" stroke-width="1.8"></circle><path d="M7 15l4-5h3l3 5M11 10l-1.6-2.4H8" fill="none" stroke="{BLUE}" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"></path></svg></div>
<button type="button" onClick="{{{{nextStep}}}}" style="position:absolute;right:14px;top:20px;min-height:40px;padding:0 14px;border-radius:20px;border:1px dashed #6B7280;background:#FFFFFF;font-size:12px;font-weight:700;color:#374151;cursor:pointer;z-index:3">Simular siguiente paso ›</button>
<div style="position:absolute;left:0;right:0;bottom:0;background:transparent;padding:0 12px 14px;z-index:3;font-family:Roboto,sans-serif;color:#111827">
<sc-if value="{{{{showQr}}}}" hint-placeholder-val="{{{{true}}}}"><div style="display:flex;justify-content:flex-end;padding:0 6px 12px 0">
<button type="button" aria-label="QR de pago" onClick="{{{{openQr}}}}" style="border:none;background:transparent;padding:0;display:flex;flex-direction:column;align-items:center;gap:5px;cursor:pointer">
<span style="width:60px;height:60px;border-radius:30px;background:#FFFFFF;box-shadow:0 3px 12px rgba(0,0,0,0.25);display:flex;align-items:center;justify-content:center"><span class="mi" style="font-size:36px;color:#111827">qr_code_2</span></span>
<span style="background:#FFFFFF;border-radius:99px;padding:3px 8px;box-shadow:0 0 6px rgba(0,0,0,0.2);font-size:11.5px;font-weight:800;color:#111827">QR de pago</span>
</button>
</div></sc-if>
<div onPointerDown="{{{{sheetDown}}}}" onPointerUp="{{{{sheetUp}}}}" style="background:#FFFFFF;border:1px solid #E5E7EB;border-radius:24px;padding:14px;box-shadow:0 8px 24px rgba(0,0,0,0.18);touch-action:none;user-select:none;-webkit-user-select:none">
<div role="button" tabindex="0" aria-expanded="{{{{tripOpenAria}}}}" data-hint="1" aria-label="{{{{tripToggleLabel}}}}" onClick="{{{{tripToggleTap}}}}" style="height:34px;display:flex;flex-direction:column;align-items:center;justify-content:center;gap:3px;cursor:pointer">
<div style="width:38px;height:4px;border-radius:9px;background:#E5E7EB"></div>
<div style="display:flex;align-items:center;gap:3px;color:#4B5563;font-size:11px;font-weight:600"><span class="mi" style="font-size:15px">{{{{sheetHintIcon}}}}</span>{{{{sheetHint}}}}</div>
</div>
<div style="display:flex;align-items:center">
<span style="position:relative;width:50px;height:50px;flex:none"><span style="width:50px;height:50px;border-radius:25px;background:#E6EEFC;display:flex;align-items:center;justify-content:center"><span class="mi" style="font-size:26px;color:{BLUE}">person</span></span><span style="position:absolute;right:-3px;bottom:-3px;width:18px;height:18px;border-radius:9px;background:#FFFFFF;border:1px solid #D1D5DB;display:flex;align-items:center;justify-content:center"><span class="mi" style="font-size:11px;color:#4B5563">open_in_full</span></span></span>
<div style="flex:1;min-width:0;margin-left:12px;display:flex;flex-direction:column;gap:2px">
<span style="font-size:16px;font-weight:900;white-space:nowrap;overflow:hidden;text-overflow:ellipsis">{{{{tripTitle}}}}</span>
<span style="font-size:12.5px;font-weight:600;color:#4B5563;white-space:nowrap;overflow:hidden;text-overflow:ellipsis">{{{{drvLine}}}}</span>
</div>
<sc-if value="{{{{showPin}}}}" hint-placeholder-val="{{{{true}}}}"><span style="margin-left:8px;flex:none;display:flex;flex-direction:column;align-items:center;padding:6px 10px;border-radius:12px;background:#E6EEFC;color:{BLUE}"><span style="font-size:9px;font-weight:900;letter-spacing:0.8px">PIN</span><span style="font-size:18px;font-weight:900;letter-spacing:2px">4826</span></span></sc-if>
<sc-if value="{{{{showFarePill}}}}" hint-placeholder-val="{{{{false}}}}"><span style="margin-left:8px;flex:none;padding:6px 10px;border-radius:12px;background:#E6EEFC;color:{BLUE};font-size:15px;font-weight:900">{{{{tripFare}}}}</span></sc-if>
</div>
<div style="display:grid;grid-template-columns:repeat(4,minmax(0,1fr));gap:7px;margin-top:10px">
<sc-for list="{{{{tripActions}}}}" as="a" hint-placeholder-count="4">
<button type="button" aria-label="{{{{a.label}}}}" style="{{{{a.style}}}}"><span class="mio" style="font-size:19px">{{{{a.icon}}}}</span><span style="font-size:10.5px;font-weight:800">{{{{a.label}}}}</span></button>
</sc-for>
</div>
{sin_destino.AVISO}
<sc-if value="{{{{eArrived}}}}" hint-placeholder-val="{{{{false}}}}"><p style="margin:10px 0 0;font-size:13px;line-height:1.4;color:#4B5563">Cuando el repartidor reciba el paquete, comenzará la ruta de entrega.</p></sc-if><sc-if value="{{{{isArrived}}}}" hint-placeholder-val="{{{{false}}}}">
<div style="margin-top:11px;padding:13px;border-radius:16px;background:#E6EEFC;border:1px solid #A9C2F0;display:flex;align-items:center">
<span class="mio" style="font-size:24px;color:{BLUE}">timer</span>
<div style="flex:1;margin-left:10px;display:flex;flex-direction:column;gap:2px"><span style="font-size:14px;font-weight:900">Tienes 4:23 para abordar</span><span style="font-size:11px;color:#4B5563">{{{{waitText}}}}</span></div>
<button type="button" onClick="{{{{ackWait}}}}" style="{{{{ackStyle}}}}">{{{{ackLabel}}}}</button>
</div>
</sc-if>
<sc-if value="{{{{tripOpen}}}}" hint-placeholder-val="{{{{false}}}}">
<sc-if value="{{{{showSupporting}}}}" hint-placeholder-val="{{{{false}}}}"><p style="margin:12px 0 0;font-size:12px;font-weight:600;color:#4B5563">{{{{tripText}}}}</p></sc-if>
<sc-if value="{{{{showTripFare}}}}" hint-placeholder-val="{{{{true}}}}">
<div style="margin-top:11px;padding:11px 14px;border-radius:16px;background:#E6EEFC;border:1px solid #A9C2F0;display:flex;align-items:center"><span class="mio" style="font-size:24px;color:{BLUE}">payments</span><span style="flex:1;margin-left:9px;font-size:14px;font-weight:800">{{{{txFare}}}}</span><span style="font-size:18px;font-weight:900;color:{BLUE}">{{{{tripFare}}}}</span></div>
</sc-if>
<div style="margin-top:13px;padding:12px;border-radius:18px;background:#F1F3F6;border:1px solid #E5E7EB;display:flex;align-items:center">
<div style="flex:1;min-width:0;display:flex;flex-direction:column">
<span style="font-size:16px;font-weight:900;white-space:nowrap;overflow:hidden;text-overflow:ellipsis">{{{{drvName}}}}</span>
<span style="margin-top:2px;font-size:11px;color:#4B5563">{{{{drvRating}}}}</span>
<sc-if value="{{{{drvPlus}}}}" hint-placeholder-val="{{{{false}}}}"><span style="margin-top:4px;display:flex;align-items:center;gap:4px;font-size:11px;font-weight:800;color:{BLUE}"><span class="mi" style="font-size:14px">beach_access</span>Moto Plus · con sombrilla</span></sc-if>
</div>
<button type="button" aria-label="Abrir en Waze" style="margin-left:10px;border:none;border-radius:14px;background:#E6EEFC;padding:9px 12px;display:flex;flex-direction:column;align-items:center;gap:2px;color:{BLUE};cursor:pointer"><span class="mi" style="font-size:20px">navigation</span><span style="font-size:11px;font-weight:800">Waze</span></button>
</div>
<sc-if value="{{{{canCancel}}}}" hint-placeholder-val="{{{{true}}}}">
<button type="button" onClick="{{{{cancelTrip}}}}" style="margin-top:10px;width:100%;height:48px;border-radius:999px;border:1.2px solid #D92D20;background:transparent;color:#D92D20;font-size:14px;font-weight:800;cursor:pointer">{{{{tx5}}}}</button>
</sc-if>
</sc-if>
</div>
</div>
<sc-if value="{{{{qrOpen}}}}" hint-placeholder-val="{{{{false}}}}">
<div style="position:absolute;inset:0;background:#FFFFFF;z-index:6;display:flex;flex-direction:column;padding:8px 16px 20px;box-sizing:border-box;font-family:Roboto,sans-serif;color:#111827">
<div style="display:flex;align-items:center;gap:4px"><button type="button" aria-label="Cerrar" onClick="{{{{closeQr}}}}" style="width:48px;height:48px;border:none;background:transparent;cursor:pointer;display:flex;align-items:center;justify-content:center"><span class="mi" style="font-size:28px;color:#111827">close</span></button><span style="font-size:20px;font-weight:900">QR de pago</span></div>
<div style="flex:1;overflow:auto;display:flex;flex-direction:column;align-items:center;text-align:center">
<sc-if value="{{{{qrSmall}}}}" hint-placeholder-val="{{{{true}}}}"><div style="display:flex;flex-direction:column;align-items:center;margin-top:20px;margin-bottom:20px"><span style="font-size:13px;font-weight:700;color:#4B5563">Pagar a</span><span style="font-size:18px;font-weight:900">{{{{drvName}}}}</span><span style="margin-top:4px;font-size:13px;font-weight:600;color:#4B5563">{{{{drvLine}}}}</span></div></sc-if>
<div style="{{{{qrBoxStyle}}}}"><svg aria-hidden="true" viewBox="-1 -1 27 27" style="width:100%;height:100%" fill="#111827" shape-rendering="crispEdges"><rect x="0" y="0" width="7" height="7"></rect><rect x="1" y="1" width="5" height="5" fill="#FFFFFF"></rect><rect x="2" y="2" width="3" height="3"></rect><rect x="18" y="0" width="7" height="7"></rect><rect x="19" y="1" width="5" height="5" fill="#FFFFFF"></rect><rect x="20" y="2" width="3" height="3"></rect><rect x="0" y="18" width="7" height="7"></rect><rect x="1" y="19" width="5" height="5" fill="#FFFFFF"></rect><rect x="2" y="20" width="3" height="3"></rect><rect x="8" y="0" width="1" height="1"></rect><rect x="10" y="0" width="1" height="1"></rect><rect x="13" y="0" width="1" height="1"></rect><rect x="15" y="0" width="1" height="1"></rect><rect x="9" y="1" width="1" height="1"></rect><rect x="11" y="1" width="1" height="1"></rect><rect x="14" y="1" width="1" height="1"></rect><rect x="16" y="1" width="1" height="1"></rect><rect x="10" y="2" width="1" height="1"></rect><rect x="11" y="2" width="1" height="1"></rect><rect x="15" y="2" width="1" height="1"></rect><rect x="16" y="2" width="1" height="1"></rect><rect x="8" y="4" width="1" height="1"></rect><rect x="9" y="4" width="1" height="1"></rect><rect x="13" y="4" width="1" height="1"></rect><rect x="14" y="4" width="1" height="1"></rect><rect x="8" y="5" width="1" height="1"></rect><rect x="10" y="5" width="1" height="1"></rect><rect x="13" y="5" width="1" height="1"></rect><rect x="15" y="5" width="1" height="1"></rect><rect x="9" y="6" width="1" height="1"></rect><rect x="11" y="6" width="1" height="1"></rect><rect x="14" y="6" width="1" height="1"></rect><rect x="16" y="6" width="1" height="1"></rect><rect x="10" y="7" width="1" height="1"></rect><rect x="11" y="7" width="1" height="1"></rect><rect x="15" y="7" width="1" height="1"></rect><rect x="16" y="7" width="1" height="1"></rect><rect x="3" y="9" width="1" height="1"></rect><rect x="4" y="9" width="1" height="1"></rect><rect x="8" y="9" width="1" height="1"></rect><rect x="9" y="9" width="1" height="1"></rect><rect x="13" y="9" width="1" height="1"></rect><rect x="14" y="9" width="1" height="1"></rect><rect x="18" y="9" width="1" height="1"></rect><rect x="19" y="9" width="1" height="1"></rect><rect x="23" y="9" width="1" height="1"></rect><rect x="24" y="9" width="1" height="1"></rect><rect x="0" y="10" width="1" height="1"></rect><rect x="3" y="10" width="1" height="1"></rect><rect x="5" y="10" width="1" height="1"></rect><rect x="8" y="10" width="1" height="1"></rect><rect x="10" y="10" width="1" height="1"></rect><rect x="13" y="10" width="1" height="1"></rect><rect x="15" y="10" width="1" height="1"></rect><rect x="18" y="10" width="1" height="1"></rect><rect x="20" y="10" width="1" height="1"></rect><rect x="23" y="10" width="1" height="1"></rect><rect x="1" y="11" width="1" height="1"></rect><rect x="4" y="11" width="1" height="1"></rect><rect x="6" y="11" width="1" height="1"></rect><rect x="9" y="11" width="1" height="1"></rect><rect x="11" y="11" width="1" height="1"></rect><rect x="14" y="11" width="1" height="1"></rect><rect x="16" y="11" width="1" height="1"></rect><rect x="19" y="11" width="1" height="1"></rect><rect x="21" y="11" width="1" height="1"></rect><rect x="24" y="11" width="1" height="1"></rect><rect x="0" y="12" width="1" height="1"></rect><rect x="1" y="12" width="1" height="1"></rect><rect x="5" y="12" width="1" height="1"></rect><rect x="6" y="12" width="1" height="1"></rect><rect x="10" y="12" width="1" height="1"></rect><rect x="11" y="12" width="1" height="1"></rect><rect x="15" y="12" width="1" height="1"></rect><rect x="16" y="12" width="1" height="1"></rect><rect x="20" y="12" width="1" height="1"></rect><rect x="21" y="12" width="1" height="1"></rect><rect x="3" y="14" width="1" height="1"></rect><rect x="4" y="14" width="1" height="1"></rect><rect x="8" y="14" width="1" height="1"></rect><rect x="9" y="14" width="1" height="1"></rect><rect x="13" y="14" width="1" height="1"></rect><rect x="14" y="14" width="1" height="1"></rect><rect x="18" y="14" width="1" height="1"></rect><rect x="19" y="14" width="1" height="1"></rect><rect x="23" y="14" width="1" height="1"></rect><rect x="24" y="14" width="1" height="1"></rect><rect x="0" y="15" width="1" height="1"></rect><rect x="3" y="15" width="1" height="1"></rect><rect x="5" y="15" width="1" height="1"></rect><rect x="8" y="15" width="1" height="1"></rect><rect x="10" y="15" width="1" height="1"></rect><rect x="13" y="15" width="1" height="1"></rect><rect x="15" y="15" width="1" height="1"></rect><rect x="18" y="15" width="1" height="1"></rect><rect x="20" y="15" width="1" height="1"></rect><rect x="23" y="15" width="1" height="1"></rect><rect x="1" y="16" width="1" height="1"></rect><rect x="4" y="16" width="1" height="1"></rect><rect x="6" y="16" width="1" height="1"></rect><rect x="9" y="16" width="1" height="1"></rect><rect x="11" y="16" width="1" height="1"></rect><rect x="14" y="16" width="1" height="1"></rect><rect x="16" y="16" width="1" height="1"></rect><rect x="19" y="16" width="1" height="1"></rect><rect x="21" y="16" width="1" height="1"></rect><rect x="24" y="16" width="1" height="1"></rect><rect x="10" y="17" width="1" height="1"></rect><rect x="11" y="17" width="1" height="1"></rect><rect x="15" y="17" width="1" height="1"></rect><rect x="16" y="17" width="1" height="1"></rect><rect x="20" y="17" width="1" height="1"></rect><rect x="21" y="17" width="1" height="1"></rect><rect x="8" y="19" width="1" height="1"></rect><rect x="9" y="19" width="1" height="1"></rect><rect x="13" y="19" width="1" height="1"></rect><rect x="14" y="19" width="1" height="1"></rect><rect x="18" y="19" width="1" height="1"></rect><rect x="19" y="19" width="1" height="1"></rect><rect x="23" y="19" width="1" height="1"></rect><rect x="24" y="19" width="1" height="1"></rect><rect x="8" y="20" width="1" height="1"></rect><rect x="10" y="20" width="1" height="1"></rect><rect x="13" y="20" width="1" height="1"></rect><rect x="15" y="20" width="1" height="1"></rect><rect x="18" y="20" width="1" height="1"></rect><rect x="20" y="20" width="1" height="1"></rect><rect x="23" y="20" width="1" height="1"></rect><rect x="9" y="21" width="1" height="1"></rect><rect x="11" y="21" width="1" height="1"></rect><rect x="14" y="21" width="1" height="1"></rect><rect x="16" y="21" width="1" height="1"></rect><rect x="19" y="21" width="1" height="1"></rect><rect x="21" y="21" width="1" height="1"></rect><rect x="24" y="21" width="1" height="1"></rect><rect x="10" y="22" width="1" height="1"></rect><rect x="11" y="22" width="1" height="1"></rect><rect x="15" y="22" width="1" height="1"></rect><rect x="16" y="22" width="1" height="1"></rect><rect x="20" y="22" width="1" height="1"></rect><rect x="21" y="22" width="1" height="1"></rect><rect x="8" y="24" width="1" height="1"></rect><rect x="9" y="24" width="1" height="1"></rect><rect x="13" y="24" width="1" height="1"></rect><rect x="14" y="24" width="1" height="1"></rect><rect x="18" y="24" width="1" height="1"></rect><rect x="19" y="24" width="1" height="1"></rect><rect x="23" y="24" width="1" height="1"></rect><rect x="24" y="24" width="1" height="1"></rect></svg></div>
<sc-if value="{{{{qrBig}}}}" hint-placeholder-val="{{{{false}}}}"><span style="margin-top:16px;font-size:17px;font-weight:900">{{{{drvName}}}}</span></sc-if>
<span style="margin-top:16px;background:#E6EEFC;color:{BLUE};border-radius:99px;padding:9px 14px;font-size:14.5px;font-weight:900">{{{{txFare}}}} · {{{{tripFare}}}}</span>
<sc-if value="{{{{qrSmall}}}}" hint-placeholder-val="{{{{true}}}}"><p style="margin:12px 8px 0;font-size:12.5px;line-height:1.4;color:#4B5563;font-weight:500">Puedes pagar antes de subir o al llegar. Escanea este código con la app de tu banco.</p></sc-if>
</div>
<div style="display:flex;gap:10px">
<button type="button" onClick="{{{{toggleQrBig}}}}" style="flex:1;height:50px;border-radius:16px;border:1px solid #D1D5DB;background:#FFFFFF;color:#111827;font-size:14.5px;font-weight:800;display:flex;align-items:center;justify-content:center;gap:8px;cursor:pointer"><span class="mi" style="font-size:20px">{{{{qrZoomIcon}}}}</span>{{{{qrZoomLabel}}}}</button>
<button type="button" style="flex:1;height:50px;border-radius:16px;border:none;background:{BLUE};color:#FFFFFF;font-size:14.5px;font-weight:800;display:flex;align-items:center;justify-content:center;gap:8px;cursor:pointer"><span class="mi" style="font-size:20px">download</span>Descargar</button>
</div>
</div>
</sc-if>
</sc-if>

<sc-if value="{{{{isScheduled}}}}" hint-placeholder-val="{{{{false}}}}">
{ROUTE_SVG}
<sc-if value="{{{{schedNotReserved}}}}" hint-placeholder-val="{{{{true}}}}"><button type="button" onClick="{{{{simReserve}}}}" style="position:absolute;right:14px;top:20px;min-height:40px;padding:0 14px;border-radius:20px;border:1px dashed #6B7280;background:#FFFFFF;font-size:12px;font-weight:700;color:#374151;cursor:pointer;z-index:3">Simular: un conductor acepta ›</button></sc-if>
<sc-if value="{{{{schedReserved}}}}" hint-placeholder-val="{{{{false}}}}"><button type="button" onClick="{{{{simActivate}}}}" style="position:absolute;right:14px;top:20px;min-height:40px;padding:0 14px;border-radius:20px;border:1px dashed #6B7280;background:#FFFFFF;font-size:12px;font-weight:700;color:#374151;cursor:pointer;z-index:3">Simular: llega la hora ›</button></sc-if>
<div style="position:absolute;left:0;right:0;bottom:0;background:#FFFFFF;border-radius:24px 24px 0 0;box-shadow:0 -5px 24px rgba(0,0,0,0.13);padding:6px 16px 18px;z-index:3;font-family:Roboto,sans-serif;color:#111827">
<div style="width:34px;height:4px;border-radius:99px;background:#D1D5DB;margin:0 auto 14px"></div>
<sc-if value="{{{{schedNotReserved}}}}" hint-placeholder-val="{{{{true}}}}">
<div style="padding:18px;border-radius:22px;background:#E6EEFC;border:1px solid #A9C2F0;display:flex;flex-direction:column">
<div style="display:flex;align-items:center;gap:12px"><span style="width:40px;height:40px;border-radius:20px;background:{BLUE};display:flex;align-items:center;justify-content:center;flex:none"><span class="mi" style="font-size:24px;color:#FFFFFF">event_available</span></span><span style="font-size:19px;font-weight:900">{{{{tx9}}}}</span></div>
<span style="margin-top:12px;font-size:18px;font-weight:900;color:{BLUE}">{{{{schedFull}}}}</span>
<span style="margin-top:5px;font-size:14px;color:#4B5563">{{{{schedRoute}}}}</span>
<span style="margin-top:8px;font-size:14px;color:#4B5563">{{{{tx10}}}}</span>
</div>
</sc-if>
<sc-if value="{{{{schedReserved}}}}" hint-placeholder-val="{{{{false}}}}">
<div style="padding:18px;border-radius:22px;background:#ECFDF3;border:1px solid #B5E1C8;display:flex;flex-direction:column;color:#111827">
<div style="display:flex;align-items:center;gap:12px"><span style="width:40px;height:40px;border-radius:20px;background:#16A34A;display:flex;align-items:center;justify-content:center;flex:none"><span class="mi" style="font-size:24px;color:#FFFFFF">verified</span></span><span style="font-size:18px;font-weight:900">Juan Pérez aceptó tu viaje programado</span></div>
<span style="margin-top:8px;font-size:14px;color:#4B5563">Honda CB 125 · ★ 4.9</span>
<div style="margin-top:12px;padding:9px 12px;border-radius:12px;background:#DCFCE7;display:flex;align-items:center;gap:8px;color:#16A34A"><span class="mi" style="font-size:20px">schedule</span><span style="display:flex;flex-direction:column"><span style="font-size:15px;font-weight:900">Tu viaje comenzará a las {{{{schedShort}}}}</span><span style="font-size:12.5px;font-weight:700">Tu conductor saldrá hacia ti unos minutos antes.</span></span></div>
<span style="margin-top:10px;font-size:14px;color:#4B5563">{{{{schedRoute}}}}</span>
</div>
</sc-if>
<button type="button" onClick="{{{{cancelScheduled}}}}" style="margin-top:8px;width:100%;height:48px;border-radius:999px;border:1px solid #D1D5DB;background:#FFFFFF;color:{BLUE};font-size:14px;font-weight:700;display:flex;align-items:center;justify-content:center;gap:8px;cursor:pointer"><span class="mi" style="font-size:18px">close</span>{{{{tx11}}}}</button>
</div>
</sc-if>

<sc-if value="{{{{isDone}}}}" hint-placeholder-val="{{{{false}}}}">
<div style="position:absolute;inset:0;background:#FFFFFF;padding:28px 20px 22px;display:flex;flex-direction:column;gap:16px;box-sizing:border-box">
<div style="display:flex;flex-direction:column;gap:6px;align-items:center;text-align:center;margin-top:10px">
<span style="width:64px;height:64px;border-radius:32px;background:#ECFDF3;display:flex;align-items:center;justify-content:center"><svg aria-hidden="true" width="32" height="32" viewBox="0 0 24 24" fill="none" stroke="#16A34A" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"><path d="M5 12l5 5 9-10"></path></svg></span>
<p style="margin:6px 0 0;font-size:24px;font-weight:800">{{{{doneTitle}}}}</p>
<p style="margin:0;font-size:14px;color:#4B5563">{{{{tx6}}}}</p>
</div>
<sc-if value="{{{{donePay}}}}" hint-placeholder-val="{{{{true}}}}"><div style="border:1px solid #E5E7EB;border-radius:14px;padding:14px;display:flex;flex-direction:column;gap:8px">
<div style="display:flex;justify-content:space-between;font-size:14px"><span>Tarifa</span><span>{{{{doneFare}}}}</span></div>
<sc-if value="{{{{doneFree}}}}" hint-placeholder-val="{{{{true}}}}"><div style="display:flex;justify-content:space-between;font-size:14px;color:#16A34A;font-weight:700"><span>{{{{doneCutName}}}}</span><span>{{{{doneCut}}}}</span></div></sc-if>
<div style="height:1px;background:#E5E7EB"></div>
<div style="display:flex;justify-content:space-between;font-size:16px;font-weight:800"><span>{{{{tx7}}}}</span><span>{{{{doneTotal}}}}</span></div>
</div></sc-if>
<sc-if value="{{{{donePhoto}}}}" hint-placeholder-val="{{{{false}}}}"><div style="background:#FFFFFF;border:1px solid #E5E7EB;border-radius:14px;padding:12px;display:flex;flex-direction:column;gap:8px"><span style="font-size:14px;font-weight:800">Foto de la entrega · 11:36</span><div role="img" aria-label="Foto de la entrega (ejemplo)" style="height:120px;border-radius:12px;background:#E5E7EB;display:flex;align-items:center;justify-content:center"><svg aria-hidden="true" width="40" height="40" viewBox="0 0 24 24" fill="none" stroke="#6B7280" stroke-width="1.8" stroke-linejoin="round"><path d="M4 8h3l2-3h6l2 3h3v11H4zM12 10a3.5 3.5 0 1 0 0 7 3.5 3.5 0 0 0 0-7z"></path></svg></div></div></sc-if>
<div style="display:flex;flex-direction:column;gap:10px;align-items:center">
<p style="margin:0;font-size:16px;font-weight:700">{{{{tx8}}}}</p>
<div style="display:flex;gap:6px">
<sc-for list="{{{{stars}}}}" as="st" hint-placeholder-count="5">
<button type="button" onClick="{{{{st.pick}}}}" aria-label="{{{{st.label}}}}" style="width:48px;height:48px;border:none;background:transparent;cursor:pointer;display:flex;align-items:center;justify-content:center"><svg aria-hidden="true" width="34" height="34" viewBox="0 0 24 24" fill="{{{{st.fill}}}}" stroke="#F59E0B" stroke-width="1.6" stroke-linejoin="round"><path d="M12 3l2.7 5.6 6.1.9-4.4 4.3 1 6.1L12 17l-5.4 2.9 1-6.1-4.4-4.3 6.1-.9z"></path></svg></button>
</sc-for>
</div>
</div>
<sc-if value="{{{{askUmbrella}}}}" hint-placeholder-val="{{{{true}}}}">
<div style="border:1px solid #E5E7EB;border-radius:14px;padding:14px;display:flex;flex-direction:column;gap:10px">
<p style="margin:0;font-size:16px;font-weight:700">¿El conductor tenía sombrilla?</p>
<p style="margin:0;font-size:13px;color:#4B5563;line-height:1.4">El conductor se ofreció con sombrilla. Tu respuesta ayuda a que el servicio sea confiable.</p>
<div style="display:grid;grid-template-columns:1fr 1fr;gap:8px">
<button type="button" onClick="{{{{umbNo}}}}" style="{{{{umbNoStyle}}}}">No tenía</button>
<button type="button" onClick="{{{{umbYes}}}}" style="{{{{umbYesStyle}}}}">Sí, tenía</button>
</div>
</div>
</sc-if>
<div style="margin-top:auto;display:flex;flex-direction:column;gap:8px">
<sc-if value="{{{{doneMissing}}}}" hint-placeholder-val="{{{{true}}}}"><p style="margin:0;font-size:13px;color:#4B5563;text-align:center">{{{{doneHint}}}}</p></sc-if>
<button type="button" onClick="{{{{finish}}}}" aria-disabled="{{{{doneDisabled}}}}" style="{{{{doneStyle}}}}">Listo</button>
</div>
<sc-if value="{{{{isRideMode}}}}" hint-placeholder-val="{{{{true}}}}"><button type="button" onClick="{{{{togglePlus}}}}" style="position:absolute;right:14px;top:14px;min-height:36px;padding:0 12px;border-radius:18px;border:1px dashed #6B7280;background:#FFFFFF;font-size:12px;font-weight:700;color:#374151;cursor:pointer">{{{{plusSimLabel}}}}</button></sc-if>
</div>
</sc-if>
{pedidos.HTML}
{soporte.HTML}
{lugares.HTML}
{beneficios.HTML}
{perfil.HTML}
{pagos.HTML}
{cuenta.HTML}
{vehdoc.HTML}
{esqueletos.HTML}
{registro.HTML}
{arranque.HTML}
{en_curso.BACK(backbtn)}

<sc-if value="{{{{showTabs}}}}" hint-placeholder-val="{{{{true}}}}">
<nav aria-label="Barra inferior" style="transform:{{{{navMove}}}};transition:transform .24s cubic-bezier(.22,.61,.36,1);position:absolute;left:12px;right:12px;bottom:16px;height:72px;box-sizing:border-box;background:#FFFFFF;border-radius:36px;box-shadow:0 6px 18px rgba(0,0,0,0.15);padding:6px;display:flex;gap:4px;z-index:4">{tab('home','Inicio')}{tab('wallet','Billetera')}{tab('history','Historial')}{tab('profile','Perfil')}</nav>
</sc-if>
{en_curso.sheet(VEH, TILE_D)}
{TERMS}{llamada.HTML}{lejos.HTML}

<div class="slide" style="{{{{planStyle}}}}">
<div style="padding:22px 16px 16px;display:flex;flex-direction:column;gap:12px;height:100%;box-sizing:border-box">
<div style="display:flex;align-items:center;gap:8px">
<button type="button" onClick="{{{{closePlan}}}}" aria-label="Cerrar" style="width:44px;height:44px;border:none;background:transparent;border-radius:22px;display:flex;align-items:center;justify-content:center;cursor:pointer">{ic("back",22,"#111827",2.2)}</button>
<p style="margin:0;font-size:19px;font-weight:700">{{{{planTitle}}}}</p>
</div>
<div style="display:flex;align-items:center;gap:8px">
<div style="flex:1;min-width:0;border:2px solid {BLUE};border-radius:14px;padding:4px 6px 4px 14px;display:flex;gap:12px">
<div aria-hidden="true" style="display:flex;flex-direction:column;align-items:center;padding:18px 0"><div style="width:9px;height:9px;border-radius:50%;border:3px solid {BLUE}"></div><div style="width:2px;flex:1;min-height:26px;background:{BLUE}"></div><div style="width:11px;height:11px;border-radius:2px;background:{BLUE}"></div></div>
<div style="flex:1;min-width:0;display:flex;flex-direction:column">
<label for="p-origen" style="position:absolute;width:1px;height:1px;overflow:hidden">Origen</label>
<input id="p-origen" value="{{{{originInput}}}}" onChange="{{{{typeQ}}}}" onFocus="{{{{focusOrigin}}}}" placeholder="¿Dónde te recogemos?" style="{{{{originStyle}}}}">
<div style="height:1px;background:#E5E7EB"></div>
<label for="p-destino" style="position:absolute;width:1px;height:1px;overflow:hidden">Destino</label>
<input id="p-destino" value="{{{{destInput}}}}" onChange="{{{{typeQ}}}}" onFocus="{{{{focusDest}}}}" placeholder="{{{{destPlaceholder}}}}" style="{{{{destStyle}}}}">
</div>
</div>
<button type="button" onClick="{{{{swap}}}}" aria-label="Intercambiar origen y destino" style="width:44px;height:44px;flex:none;border-radius:22px;border:1px solid #D1D5DB;background:#FFFFFF;display:flex;align-items:center;justify-content:center;cursor:pointer">{ic("swap",20)}</button>
</div>
<p style="margin:0;font-size:12px;font-weight:700;color:{BLUE}">{{{{editingLabel}}}}</p>
<div style="flex:1;min-height:0;overflow-y:auto;display:flex;flex-direction:column">
<sc-for list="{{{{results}}}}" as="r" hint-placeholder-count="5">
<button type="button" onClick="{{{{r.pick}}}}" style="min-height:56px;border:none;border-bottom:1px solid #F0F1F3;background:transparent;display:flex;align-items:center;gap:14px;padding:8px 4px;cursor:pointer;text-align:left">{ic("pin",20,"#4B5563")}<span style="display:flex;flex-direction:column;gap:2px;min-width:0"><span style="font-size:15px;font-weight:600;color:#111827">{{{{r.name}}}}</span><span style="font-size:13px;color:#4B5563;white-space:nowrap;overflow:hidden;text-overflow:ellipsis">{{{{r.addr}}}}</span></span></button>
</sc-for>
<sc-if value="{{{{noResults}}}}" hint-placeholder-val="{{{{false}}}}"><p style="margin:12px 4px;font-size:14px;color:#4B5563">Sin resultados. Prueba con otra dirección o fíjala en el mapa.</p></sc-if>
<button type="button" onClick="{{{{pinOnMap}}}}" style="min-height:56px;border:none;background:transparent;display:flex;align-items:center;gap:14px;padding:8px 4px;cursor:pointer;text-align:left;font-size:15px;font-weight:700;color:{BLUE}">{ic("target",20,BLUE)}Fijar en el mapa</button>
</div>
</div>
</div>

<sc-if value="{{{{schedOpen}}}}" hint-placeholder-val="{{{{false}}}}"><div aria-hidden="true" data-scrim="1" onClick="{{{{closeSched}}}}" style="position:absolute;inset:0;background:rgba(17,24,39,0.35);z-index:5;cursor:pointer"></div></sc-if>
<div class="slide" style="{{{{schedStyle}}}}">
<div style="padding:10px 20px 22px;display:flex;flex-direction:column;gap:12px">
<div role="button" tabindex="0" aria-label="Cerrar horarios" onClick="{{{{closeSched}}}}" onPointerDown="{{{{schedDown}}}}" onPointerUp="{{{{schedUp}}}}" style="display:flex;justify-content:center;padding:6px 0 10px;margin:-6px 0 -10px;cursor:pointer;touch-action:none">{HANDLE}</div>
<p style="margin:6px 0 0;font-size:20px;font-weight:800">¿Cuándo lo necesitas?</p>
<sc-for list="{{{{times}}}}" as="t" hint-placeholder-count="4">
<button type="button" onClick="{{{{t.pick}}}}" style="{{{{t.style}}}}">{{{{t.label}}}}</button>
</sc-for>
</div>
</div>

</div>
</div>
</x-dc>
<script type="text/x-dc" data-dc-script data-props='{{"$preview":{{"width":920,"height":900}}}}'>
class Component extends DCLogic {{
  constructor(props) {{
    super(props);
    this.state = {{ ...this.fresh(), ln: 2, lnN: 2 }};
  }}
  // al abrir la maqueta se ve la animación de inicio, como en la app
  componentDidMount() {{ this.lnT = setTimeout(() => this.setState({{ ln: 0 }}), 2500); this.nbI = setInterval(() => this.nbTick(), 1000);
    // La barra inferior se oculta al deslizar para ver más abajo y vuelve al deslizar hacia arriba.
    this.navSc = (e) => {{ const t = e.target, nav = document.querySelector('nav[aria-label="Barra inferior"]'); if (!nav || !t.scrollHeight || !nav.parentElement.contains(t)) return;
      const y = Math.max(0, Math.min(t.scrollTop, t.scrollHeight - t.clientHeight)), d = y - (t.navY || 0); if (!d || (y > 0 && Math.abs(d) < 6)) return; t.navY = y;
      const hid = d > 0; if (hid !== !!this.navHid) {{ this.navHid = hid; this.setState({{ navT: Date.now() }}); }} }};
    document.addEventListener('scroll', this.navSc, true); this.fxStart(); }}
{efectos.CLASS}
{cerca.CLASS}
  componentWillUnmount() {{ document.removeEventListener('scroll', this.navSc, true); clearTimeout(this.lnT); clearInterval(this.nbI); clearInterval(this.callI); this.fxStop(); }}
  fresh() {{
    return {{ screen: 'home', plan: false, sched: false, origin: 'Calle Arturo Pérez Canto 2062', dest: '', focus: 'dest', query: '', when: 'Ahora', service: 'ride' }};
  }}
  renderVals() {{
    const st = this.state;
    if (this.navScr !== st.screen) {{ this.navScr = st.screen; this.navHid = false; }}
    const set = (p) => this.setState(p);
    const PLACES = [
      {{ name: 'Calle Arturo Pérez Canto 2062', addr: 'Tu ubicación actual · Iquique' }},
      {{ name: 'Mall Zofri', addr: 'Recinto Amurallado, Zona Franca, Iquique' }},
      {{ name: 'Mallplaza Iquique', addr: 'Av. Héroes de la Concepción 2555, Iquique' }},
      {{ name: 'Playa Cavancha', addr: 'Av. Arturo Prat, Iquique' }},
      {{ name: 'Hospital Regional de Iquique', addr: 'Av. Héroes de la Concepción 502, Iquique' }},
      {{ name: 'Terminal Rodoviario', addr: 'Av. Patricio Lynch, Iquique' }},
    ];
    const inTrip = ['assigned', 'arrived', 'ontrip'].includes(st.screen) || !!st.back;
    // Puntos de recogida: las 4 esquinas y la mitad de los 4 lados de cada cuadra (100 m = 110 px), hasta 200 m
    const PK = [];
    const PKH = {PK_H!r}, PKV = {PK_V!r};
    for (let i = -3; i < 4; i++) for (let j = -3; j < 4; j++) for (const [a, b] of [[0, 0], [0.5, 0], [0, 0.5]]) {{
      const X = {PK_X} + {PK_S} * (i + a), Y = {PK_Y} + {PK_S} * (j + b), t = {PK_A} * Math.PI / 180;
      if (Math.hypot(X, Y) > 220) continue;
      const H = PKH[j + 3], V = PKV[i + 3];
      PK.push({{ x: Math.round((X * Math.cos(t) - Y * Math.sin(t)) * 10) / 10, y: Math.round((X * Math.sin(t) + Y * Math.cos(t)) * 10) / 10,
        kind: a || b ? 'Mitad de cuadra' : 'Esquina', name: a ? H + ', entre ' + V + ' y ' + (PKV[i + 4] || 'la esquina') : b ? V + ', entre ' + H + ' y ' + (PKH[j + 4] || 'la esquina') : H + ' con ' + V }});
    }}
    const pkNear = (c) => PK.reduce((m, q, n) => Math.hypot(q.x - c.x, q.y - c.y) < Math.hypot(PK[m].x - c.x, PK[m].y - c.y) ? n : m, 0);
    const pkSel = PK[st.pk === null || st.pk === undefined ? pkNear({{ x: 0, y: 0 }}) : st.pk];
    const pkCam = st.pcam || pkSel;
    const toRoute = (dest) => set({{ dest, screen: 'route', pm: null, plan: false, query: '', service: 'ride' }});
    const choose = (name) => () => {{
      const next = {{ query: '' }};
      const field = st.focus === 'origin' ? 'origin' : 'dest';
      next[field] = name;
      const origin = field === 'origin' ? name : st.origin;
      const dest = field === 'dest' ? name : st.dest;
      if (st.back) {{ next.plan = false; next.screen = st.back === 'pickup' && field === 'dest' ? 'route' : st.back; next.back = null; next.pk = null; next.pcam = null; next.pLimit = false; }}
      else if (['assigned', 'arrived', 'ontrip'].includes(st.screen)) next.plan = false;
      else if (origin && dest) {{ next.plan = false; next.screen = 'route'; }}
      else next.focus = origin ? 'dest' : 'origin';
      set(next);
    }};
    const q = st.query.trim().toLowerCase();
    const results = PLACES.filter((p) => !q || (p.name + ' ' + p.addr).toLowerCase().includes(q)).map((p) => ({{ ...p, pick: choose(p.name) }}));
    const field = (on) => 'border: none; outline: none; background: ' + (on ? '#E6EEFC' : 'transparent') + '; border-radius: 8px; min-height: 46px; padding: 0 10px; font-size: 15px; color: #111827; width: 100%; box-sizing: border-box; font-weight: ' + (on ? '600' : '400');
    const delivery = st.service === 'delivery';
    const PKG0 = {{ pkgO: undefined, pkgE: false, pkgFN: undefined, pkgFP: undefined, pkgTN: '', pkgTP: '', pkgD: '', pkgN: 0 }};
    const cat = st.cat || 'express';
    const payZ = [['cash', 'driver_qr', 'wallet'], ['cash']][st.pgSim || 0] || ['cash', 'driver_qr', 'wallet'], payPref = payZ.includes(st.payPref) ? st.payPref : payZ[0]; let pay = payZ.includes(st.pay) ? st.pay : payPref;
    const OFFERS = [
      {{ id: 1, name: 'Juan Pérez', rating: '4.90', trips: 312, vehicle: 'Honda CB 125 · ABCD12', vline: 'Roja Honda CB 125 · ABCD12', etaN: 3, fare: 2500, umb: true, eta: 'Llega en 3 min', km: 'a 0.8 km', secs: 24 }},
      {{ id: 2, name: 'Carlos Rojas', rating: '4.70', trips: 88, vehicle: 'Yamaha YBR · XYZW34', vline: 'Negra Yamaha YBR · XYZW34', etaN: 2, fare: 3000, umb: false, eta: 'Llega en 2 min', km: 'a 0.5 km', secs: 7 }},
    ];
    const SFULL = {{ 'Hoy 18:00': '21/12/2026 · 18:00', 'Hoy 18:30': '21/12/2026 · 18:30', 'Hoy 19:00': '21/12/2026 · 19:00', 'Hoy 19:30': '21/12/2026 · 19:30', 'Mañana 8:00': '22/12/2026 · 08:00' }};
    const SSHORT = {{ 'Hoy 18:00': '18:00', 'Hoy 18:30': '18:30', 'Hoy 19:00': '19:00', 'Hoy 19:30': '19:30', 'Mañana 8:00': 'mañana 08:00' }};
    const DEMAND = [
      {{ k: 'low', pos: 0.06, color: '#16A34A', title: 'Hay conductores de sobra', detail: 'Hay más conductores que pedidos en tu zona, por eso el precio baja un poco.' }},
      {{ k: 'normal', pos: 0.14, color: '#16A34A', title: 'Precio normal', detail: 'Hay conductores suficientes para los pedidos de tu zona, por eso el precio es el habitual.' }},
      {{ k: 'elevated', pos: 0.34, color: '#84A60E', title: 'Algo más de pedidos', detail: 'Hay un poco más de pedidos que conductores en tu zona. El precio sube ligeramente y es temporal.' }},
      {{ k: 'medium', pos: 0.56, color: '#D99A00', title: 'Precio un poco mayor', detail: 'Ahora hay más pedidos que conductores disponibles en tu zona. Subimos el precio para que más conductores vengan hacia ti. Es temporal.' }},
      {{ k: 'high', pos: 0.78, color: '#EA6A0A', title: 'Alta demanda', detail: 'Hay muchos más pedidos que conductores en tu zona. El precio aumentó para atraer conductores. Este aumento es temporal.' }},
      {{ k: 'critical', pos: 0.95, color: '#DC2626', title: 'Demanda muy alta', detail: 'Casi no hay conductores libres para tantos pedidos. El precio está en su punto más alto para traer conductores a tu zona. Es temporal.' }},
    ];
    const DL = DEMAND[st.demand == null ? 4 : st.demand];
    const DRV = OFFERS.find((o) => o.id === st.drv) || OFFERS[0];
    const offersLeft = OFFERS.filter((o) => !(st.rejected || []).includes(o.id));
    const PAY = {{ cash: {{ label: 'Efectivo', icon: 'payments', color: '#16A34A', sub: 'Pagas al conductor al llegar' }}, driver_qr: {{ label: 'QR del conductor', icon: 'qr_code_2', color: '{BLUE}', sub: 'Escaneas el QR del conductor' }}, wallet: {{ label: 'Billetera Express', icon: 'account_balance_wallet', color: '{BLUE}', sub: 'Saldo $ 4.500' }} }};
    const SVCS = [
      {{ name: 'Mototaxi', tab: 'Mototaxi', icon: 'two_wheeler', base: 2500, min: 2000 }},
      {{ name: 'Económico', tab: 'Económico', icon: 'directions_car', base: 3500, min: 3000 }},
      {{ name: 'Confort', tab: 'Confort', icon: 'local_taxi', base: 4500, min: 4000 }},
    ];
    const EVS = [
      {{ name: 'Moto', icon: 'two_wheeler', base: 2500, min: 2000 }},
      {{ name: 'Auto', icon: 'directions_car', base: 3500, min: 3000 }},
      {{ name: 'Carga', icon: 'local_shipping', base: 6000, min: 5000 }},
    ];
    const SI = st.multi || delivery ? (st.svc || 0) : 0;
    const SV = (delivery ? EVS : SVCS)[SI];
    const fare = st.fare || SV.base;
    const offerOnly = !!st.offerOnly && !delivery;
    // Viajes: fijo y oferta cuestan lo mismo en el ejemplo; el precio fijo solo sale con cupón, billetera o viaje gratis.
    const both = !delivery && !offerOnly;
    const FIXED = SV.base;
    const CD = !st.coupon || delivery ? 0 : st.coupon === 'free' ? Math.min(3000, FIXED) : st.coupon === 'first' ? Math.round(FIXED * 0.3) : 1000;
    // Los envíos van a precio fijo. En los viajes manda un motivo para precio fijo (cupón,
    // billetera); sin motivo vale la fila que tocó el pasajero o, si no tocó, la oferta.
    if (offerOnly && pay === 'wallet') pay = 'cash';
    const fixedMode = delivery || (!offerOnly && (!!st.coupon || pay === 'wallet' || !!st.mixW || st.pm === 'fixed'));
    // Billetera y cupones: solo con precio fijo. En ofertado no se descuenta nada.
    const walAmt = delivery || offerOnly ? 0 : Math.min(st.walBal == null ? 1200 : st.walBal, FIXED - CD), mixAmt = pay === 'wallet' ? 0 : walAmt;
    const mixDisc = pay === 'wallet' ? walAmt : st.mixW ? mixAmt : 0, DISC = CD + mixDisc;
    // «Que el conductor ponga el precio»: sin monto sugerido; cada conductor dice cuánto cobra.
    const driverMode = !delivery && !fixedMode && st.pm === 'driver';
    if (!delivery) OFFERS.forEach((o, n) => {{ if (driverMode) o.fare = SV.base + 300 + n * 400; else if (!fixedMode) o.fare = fare + n * 500; }});
    if (delivery) OFFERS.forEach((o, n) => {{ o.fare = fixedMode ? FIXED : fare + n * 500; if (SI) {{ o.vline = (SI === 1 ? ['Blanco Toyota Yaris', 'Gris Kia Rio'] : ['Blanca Kia Frontier', 'Azul Hyundai Porter'])[n] + o.vline.slice(o.vline.indexOf(' · ')); o.vehicle = o.vline.split(' ').slice(1).join(' '); }} }});
    const money = (n) => '$ ' + n.toLocaleString('es-CL');
    const rowSt = (on) => 'box-sizing: border-box; display: flex; align-items: center; gap: 10px; width: 100%; text-align: left; font-family: inherit; color: #111827; padding: 10px 10px 10px 8px; margin-bottom: 4px; border-radius: 18px; background: #FFFFFF; ' + (on ? 'border: 2px solid #A9C2F0; box-shadow: 0 0 0 3px #E6EEFC;' : 'border: 2px solid transparent;');
    const tileSt = (on) => 'width: 54px; height: 44px; border-radius: 12px; flex: none; display: flex; align-items: center; justify-content: center; background: ' + (on ? '#E6EEFC' : '#F1F3F6');
    const priceSt = (on) => 'white-space: nowrap; ' + (on ? 'font-size: 20px; font-weight: 900; color: {BLUE};' : 'font-size: 15px; font-weight: 800; color: #111827;');
    const HOME_SETS = [['ride', 'restaurants', 'delivery', 'markets'], ['ride'], ['delivery', 'restaurants'], ['ride', 'delivery', 'restaurants'], ['ride', 'delivery'], ['restaurants', 'markets'], ['ride'], ['ride'], ['delivery', 'markets']];
    // 4: «Muy pronto» puesto en el panel. 5: sin Viajes ni Envíos no hay inicio; la portada trae el selector.
    const homeSoon = st.homeSet === 4, duo = st.homeSet === 5;
    const duoSt = (on) => 'flex: 1; min-height: 44px; border: none; border-radius: 22px; display: flex; align-items: center; justify-content: center; gap: 8px; font-family: inherit; font-size: 15px; cursor: pointer; ' + (on ? 'background: #FFFFFF; color: {BLUE}; font-weight: 800; box-shadow: 0 1px 2px rgba(17,24,39,0.18)' : 'background: transparent; color: #4B5563; font-weight: 600');
    const mkR = HOME_SETS[st.homeSet || 0].includes('restaurants'), mkS = HOME_SETS[st.homeSet || 0].includes('markets');
    const tabScreens = ['home', 'wallet', 'history', 'profile', 'market'];
    const onTabs = tabScreens.includes(st.screen);
    const tabOf = st.screen === 'market' ? 'home' : st.screen;
    const v = {{
      isHome: st.screen === 'home', isMarket: st.screen === 'market', isWallet: st.screen === 'wallet', isHistory: st.screen === 'history', isProfile: st.screen === 'profile',
      isMap: st.screen === 'map', isRoute: st.screen === 'route', isSearching: st.screen === 'searching',
      showMap: ['pickup', 'parcel', 'route', 'searching', 'offers', 'assigned', 'arrived', 'ontrip', 'scheduled'].includes(st.screen),
      isTripState: ['assigned', 'arrived', 'ontrip'].includes(st.screen),
      isDone: st.screen === 'done',
      tripTitle: delivery ? {{ assigned: 'Repartidor camino a recoger', arrived: 'Repartidor en la recogida', ontrip: 'Paquete en camino' }}[st.screen] || '' : {{ assigned: 'Conductor en camino · ' + DRV.etaN + ' min', arrived: 'Tu conductor llegó', ontrip: 'Viaje en curso' }}[st.screen] || '',
      drvLine: DRV.vline, drvName: DRV.name, drvRating: '★ ' + Number(DRV.rating) + ' · ' + DRV.trips + ' viajes', drvPlus: !delivery && st.plus !== false && DRV.umb,
      tripFare: money(fixedMode && DISC > 0 ? FIXED - DISC : DRV.fare), openQr: () => set({{ qrOpen: true, qrBig: false }}), closeQr: () => set({{ qrOpen: false }}), qrOpen: !!st.qrOpen, qrBig: !!st.qrBig, qrSmall: !st.qrBig, toggleQrBig: () => set({{ qrBig: !st.qrBig }}), qrZoomIcon: st.qrBig ? 'zoom_in_map' : 'zoom_out_map', qrZoomLabel: st.qrBig ? 'Reducir' : 'Ampliar QR', qrBoxStyle: 'box-sizing: border-box; background: #FFFFFF; border: 1.5px solid #D1D5DB; border-radius: 18px; ' + (st.qrBig ? 'width: 100%; aspect-ratio: 1; padding: 5%; margin-top: 8px;' : 'width: 220px; height: 220px; padding: 11px;'), showFarePill: st.screen === 'ontrip', showTripFare: st.screen !== 'ontrip', txFare: delivery ? 'Tarifa del envío' : 'Tarifa del viaje', isArrived: !delivery && (st.screen === 'arrived'), eArrived: delivery && st.screen === 'arrived',
      showSupporting: delivery || st.screen !== 'assigned',
      // con PIN el monto va en la caja «Tarifa del viaje»; sin PIN, en la píldora de arriba
      showFarePill: !delivery && st.screen === 'ontrip', showTripFare: (!delivery && st.screen !== 'ontrip') || (fixedMode && DISC > 0),
      txFare: fixedMode && DISC > 0 ? 'Pagas al conductor' : 'Tarifa del viaje',
      sheetHintIcon: st.tripOpen ? 'keyboard_arrow_down' : 'keyboard_arrow_up',
      waitText: st.ack ? 'El conductor ya sabe que vas.' : 'Confirma para avisarle que estás bajando.',
      ackLabel: st.ack ? 'Avisado' : 'Ya voy', ackWait: () => set({{ ack: true }}),
      ackStyle: 'margin-left: 8px; flex: none; min-height: 56px; padding: 0 24px; border: none; border-radius: 12px; font-size: 17px; font-weight: 700; ' + (st.ack ? 'background: #F1F3F6; color: #9CA3AF; cursor: default;' : 'background: {BLUE}; color: #FFFFFF; cursor: pointer;'),
      tripText: delivery ? {{ assigned: 'Llegará a recoger en aproximadamente ' + DRV.etaN + ' min', arrived: 'Entrega el paquete al conductor asignado', ontrip: 'Tu envío se dirige al destinatario' }}[st.screen] || '' : {{ assigned: 'Llega en aproximadamente ' + DRV.etaN + ' min', arrived: 'Dirígete al punto de encuentro', ontrip: 'Vas camino a tu destino' }}[st.screen] || '',
      showPin: !delivery && (st.screen === 'assigned' || st.screen === 'arrived'),
      tripOpen: !!st.tripOpen, tripClosed: !st.tripOpen,
      tripOpenAria: st.tripOpen ? 'true' : 'false',
      tripToggleLabel: st.tripOpen ? 'Achicar la tarjeta' : 'Agrandar la tarjeta',
      pinChip: !st.tripOpen && (st.screen === 'assigned' || st.screen === 'arrived'),
      tripToggleTap: () => {{ if (this.swiped) {{ this.swiped = false; return; }} set({{ tripOpen: !st.tripOpen }}); }},
      sheetHint: st.tripOpen ? 'Desliza hacia abajo para ocultar' : 'Desliza hacia arriba para ver más',
      tripCollapse: () => set({{ tripOpen: false }}),
      sheetDown: (e) => {{ this.sy = e.clientY; this.hintTap = !!(e.target.closest && e.target.closest('[data-hint]')); if (e.target.closest && e.target.closest('button')) {{ this.sy = null; return; }} try {{ e.currentTarget.setPointerCapture(e.pointerId); }} catch (_) {{}} }},
      sheetUp: (e) => {{ if (this.sy == null) return; const dy = e.clientY - this.sy; this.sy = null; if (Math.abs(dy) > 20) {{ this.swiped = true; set({{ tripOpen: dy < 0 }}); }} else if (this.hintTap) {{ this.swiped = true; set({{ tripOpen: !st.tripOpen }}); }} }},
      canCancel: st.screen !== 'ontrip',
      motoStyle: 'position: absolute; z-index: 2; ' + ({{ assigned: 'left: 150px; top: 280px;', arrived: 'left: 95px; top: 370px;', ontrip: 'left: 225px; top: 300px;' }}[st.screen] || 'display: none;'),
      tripActions: [['chat_bubble_outline', 'Chat'], ['phone', 'Llamar'], ['share', 'Compartir'], ['warning_amber', 'SOS']].map(([ic, l]) => ({{ icon: ic, label: l, style: 'height: 46px; border: none; border-radius: 14px; display: flex; flex-direction: column; align-items: center; justify-content: center; gap: 2px; cursor: pointer; padding: 0; ' + (l === 'SOS' ? 'background: #FEF2F2; color: #D92D20;' : 'background: #F1F3F6; color: #111827;') }})),
      nextStep: () => set({{ qrOpen: false, screen: {{ assigned: 'arrived', arrived: 'ontrip', ontrip: 'done' }}[st.screen] || 'done' }}),
      cancelTrip: () => set({{ cxO: true, cxPaid: false }}),
      stars: [1, 2, 3, 4, 5].map((n) => ({{ label: n + ' estrellas', fill: n <= (st.rating || 0) ? '#F59E0B' : 'none', pick: () => set({{ rating: n }}) }})),
      tips: ['Sin propina', '$500', '$1.000', '$2.000'].map((t) => ({{ label: t, pick: () => set({{ tip: t }}), style: 'min-height: 48px; border-radius: 12px; font-size: 13px; font-weight: 700; cursor: pointer; border: 2px solid ' + ((st.tip || 'Sin propina') === t ? '{BLUE}' : '#E5E7EB') + '; background: ' + ((st.tip || 'Sin propina') === t ? '#E6EEFC' : '#FFFFFF') }})),
      finish: () => (!(st.rating > 0) || (st.plus !== false && !st.umb)) ? null : set({{ screen: 'home', dest: '', rating: 0, tip: 'Sin propina', umb: null }}),
      showTabs: onTabs, cartMove: this.navHid ? 'translateY(80px)' : 'none', navMove: this.navHid ? 'translateY(120%)' : 'none',
      whenLabel: st.when,
      demandVehicle: SV.icon, demandOpen: !!st.demandOpen,
      openDemand: () => set({{ demandOpen: true }}), closeDemand: () => set({{ demandOpen: false }}),
      cycleDemand: () => set({{ demand: ((st.demand == null ? 4 : st.demand) + 1) % DEMAND.length }}),
      demandTitle: DL.title, demandDetail: DL.detail,
      demandFill: 'position: absolute; left: 0; height: 6px; border-radius: 3px; background: ' + DL.color + '; width: ' + Math.round(11 + 28 * DL.pos) + 'px;',
      demandKnob: 'position: absolute; top: 0; left: ' + Math.round(28 * DL.pos) + 'px; width: 22px; height: 22px; border-radius: 11px; background: ' + DL.color + '; color: #FFFFFF; display: flex; align-items: center; justify-content: center; font-size: 11px; font-weight: 900; text-shadow: none; box-shadow: 0 0 0 2px #FFFFFF;',
      demandBadge: 'width: 30px; height: 30px; border-radius: 15px; flex: none; background: ' + DL.color + '; color: #FFFFFF; display: flex; align-items: center; justify-content: center; font-size: 14px; font-weight: 900;',
      demandScaleKnob: 'position: absolute; left: calc((100% - 16px) * ' + DL.pos + '); width: 16px; height: 16px; border-radius: 8px; box-sizing: border-box; background: #FFFFFF; border: 4px solid ' + DL.color + ';',
      demandBtn: 'margin-top: 14px; width: 100%; min-height: 50px; border: none; border-radius: 14px; background: ' + DL.color + '; color: #FFFFFF; font-size: 15px; font-weight: 800; cursor: pointer;',
      routeWhenLabel: SFULL[st.when] || 'Ahora',
      isScheduled: st.screen === 'scheduled', schedReserved: !!st.reserved, schedNotReserved: !st.reserved,
      schedFull: SFULL[st.when] || '', schedShort: SSHORT[st.when] || '',
      schedRoute: (st.origin || 'Tu ubicación') + ' → ' + (st.dest || 'Mall Zofri'),
      simReserve: () => set({{ reserved: true }}), simActivate: () => set({{ tripStart: true, screen: 'assigned', reserved: false, when: 'Ahora', tripOpen: false, ack: false }}),
      cancelScheduled: () => set({{ screen: 'home', reserved: false, when: 'Ahora' }}),
      origin: st.origin || 'Elige el origen', dest: st.dest || 'Elige el destino',
      originInput: st.focus === 'origin' ? st.query : st.origin,
      destInput: st.focus === 'dest' ? st.query : st.dest,
      originStyle: field(st.focus === 'origin'), destStyle: field(st.focus === 'dest'),
      destPlaceholder: delivery ? '¿A dónde enviamos?' : '¿A dónde vas?',
      planTitle: delivery ? 'Planifica tu envío' : 'Planifica tu viaje',
      editingLabel: st.focus === 'origin' ? (delivery ? 'Cambiando dónde retiramos' : 'Cambiando el origen') : (delivery ? 'Cambiando dónde entregamos' : 'Cambiando el destino'),
      results, noResults: results.length === 0,
      pinTitle: delivery ? (st.focus === 'origin' ? 'Fija el punto de recogida' : 'Fija la dirección de entrega') : st.focus === 'origin' ? 'Fija el punto de encuentro' : 'Fija tu destino',
      pinButton: delivery ? (!st.pinMoved ? 'Buscar dirección' : st.focus === 'origin' ? 'Confirmar punto de recogida' : 'Confirmar entrega') : !st.pinMoved ? (st.focus === 'origin' ? 'Buscar dirección' : 'Buscar destino') : (st.focus === 'origin' ? 'Confirmar punto de encuentro' : 'Confirmar destino'),
      pinFieldText: st.pinMoved ? 'Calle Ernesto Riquelme 1360' : (st.focus === 'origin' ? '¿Dónde te recogemos?' : delivery ? '¿A dónde enviamos?' : '¿A dónde vas?'),
      pinFieldStyle: 'flex: 1; color: ' + (st.pinMoved ? '#111827' : '#6B7280'),
      mapPan: 'position: absolute; inset: 0; transform: translate(' + (['map', 'pickup'].includes(st.screen) ? (st.mx || 0) : 0) + 'px, ' + (['map', 'pickup'].includes(st.screen) ? (st.my || 0) : 0) + 'px);',
      panStart: (e) => {{ try {{ e.currentTarget.setPointerCapture(e.pointerId); }} catch (_) {{}} this.drag = {{ x: e.clientX, y: e.clientY, mx: st.mx || 0, my: st.my || 0, moved: false }}; }},
      panMove: (e) => {{ const d = this.drag; if (!d) return; const dx = e.clientX - d.x, dy = e.clientY - d.y; if (Math.abs(dx) + Math.abs(dy) > 3) d.moved = true; this.setState({{ mx: Math.max(-420, Math.min(420, d.mx + dx)), my: Math.max(-420, Math.min(420, d.my + dy)), pinMoved: true }}); }},
      panEnd: () => {{ this.drag = null; set({{ pinMoved: true }}); }},
      centerMe: () => set({{ pinMoved: false, mx: 0, my: 0 }}),
      pinAction: () => st.pinMoved ? v.confirmPin() : set({{ plan: true, query: '' }}),
      routeTitle: delivery ? 'Tu envío' : 'Tu viaje',
      optionName: delivery ? 'Envío en moto' : 'Mototaxi',
      requestLabel: delivery ? 'Ingresar detalles' : fixedMode ? (DISC > 0 ? 'Confirmar · pagas ' + money(FIXED - DISC) : 'Confirmar · precio fijo ' + money(FIXED)) : 'Confirmar · ofreces ' + money(fare),
      mixShow: mixAmt > 0, mixOn: fixedMode && !!st.mixW, mixOffer: !fixedMode, mixTitle: 'Usar mi billetera · ' + money(mixAmt),
      mixTap: () => set({{ mixW: !st.mixW }}),
      mixTrack: 'width: 46px; height: 28px; border-radius: 14px; flex: none; position: relative; transition: background .15s; background: ' + (fixedMode && st.mixW ? '{BLUE}' : '#D1D5DB') + ';',
      mixKnob: 'position: absolute; top: 3px; left: ' + (fixedMode && st.mixW ? 21 : 3) + 'px; width: 22px; height: 22px; border-radius: 11px; background: #FFFFFF; transition: left .15s;',
      offerOn: !fixedMode, offerOff: fixedMode, couponAppliedFixed: !!st.coupon && !delivery,
      showOfferRow: !fixedMode || (both && st.routeOpen !== false), showFixedRow: fixedMode || (both && st.routeOpen !== false),
      // Tocar la oferta quita el cupón y la billetera.
      pickOffer: () => {{ if (both && fixedMode) set({{ pm: 'offer', coupon: false, mixW: false, pay: pay === 'wallet' ? 'cash' : pay, fare: null }}); }},
      pickFixed: () => {{ if (both && !fixedMode) set({{ pm: 'fixed', fare: null }}); }},
      offerText: money(SV.base), showCouponBar: !delivery && !offerOnly,
      rowOffer: rowSt(!fixedMode), rowFixed: rowSt(fixedMode), tileOffer: tileSt(!fixedMode), tileFixed: tileSt(fixedMode),
      fixedText: money(FIXED), fixedPriceStyle: priceSt(fixedMode),
      pickExpress: () => set({{ cat: 'express', fare: 2500 }}), pickPlus: () => set({{ cat: 'plus', fare: 3000 }}),
      rowExpress: rowSt(cat === 'express'), rowPlus: rowSt(cat === 'plus'),
      tileExpress: tileSt(cat === 'express'), tilePlus: tileSt(cat === 'plus'),
      priceExpress: cat === 'express' ? money(fare) : 'Aprox. $ 2.500', pricePlus: cat === 'plus' ? money(fare) : 'Aprox. $ 3.000',
      priceExpressStyle: priceSt(cat === 'express'), pricePlusStyle: priceSt(cat === 'plus'),
      arrival: cat === 'plus' ? '6:09 pm' : '6:07 pm',
      fareText: money(fare),
      routeOpen: st.routeOpen !== false,
      routeHint: st.routeOpen !== false ? 'Desliza hacia abajo para ver menos' : 'Desliza hacia arriba para ver más',
      routeHintIcon: st.routeOpen !== false ? 'expand_more' : 'expand_less',
      routeToggleLabel: st.routeOpen !== false ? 'Achicar la tarjeta' : 'Agrandar la tarjeta',
      routeTap: () => {{ if (this.rswiped) {{ this.rswiped = false; return; }} set({{ routeOpen: st.routeOpen === false }}); }},
      routeDown: (e) => {{ this.ry = e.clientY; try {{ e.currentTarget.setPointerCapture(e.pointerId); }} catch (_) {{}} }},
      routeUp: (e) => {{ const dy = e.clientY - (this.ry ?? e.clientY); this.ry = null; if (Math.abs(dy) > 20) {{ this.rswiped = true; set({{ routeOpen: dy < 0 }}); }} }},
      routeModal: !!st.modal, payOpen: st.modal === 'pay', whenOpen: st.modal === 'when', couponOpen: st.modal === 'coupon',
      closeModal: () => set({{ modal: null, whenTimes: false }}),
      openPay: () => set({{ modal: 'pay' }}), openWhen: () => set({{ modal: 'when', whenTimes: false }}), openCoupons: () => set({{ modal: 'coupon' }}),
      payLabel: PAY[pay].label, payUsedOn: pay === 'wallet' && walAmt > 0, payUsed: '−' + money(walAmt) + ' de tu saldo' + (FIXED > DISC ? ' · ' + money(FIXED - DISC) + ' en efectivo' : ''), payIcon: 'payments', payIconStyle: 'font-size: 22px; color: #16A34A',
      payOptions: payZ.map((k) => ({{ label: PAY[k].label, sub: k === 'wallet' && !fixedMode ? 'El viaje pasa a precio fijo' : PAY[k].sub, icon: PAY[k].icon, iconStyle: 'font-size: 24px; color: ' + PAY[k].color, checkStyle: 'font-size: 22px; color: {BLUE}; visibility: ' + (pay === k ? 'visible' : 'hidden'), pick: () => set({{ pay: k, modal: null }}), style: 'display: flex; align-items: center; gap: 14px; min-height: 60px; padding: 8px 12px; border-radius: 16px; cursor: pointer; font-family: inherit; color: #111827; background: #FFFFFF; border: ' + (pay === k ? '2px solid {BLUE}' : '1px solid #E5E7EB') }})),
      whenOptions: [{{ label: 'Ahora', icon: 'flash_on', pick: () => set({{ when: 'Ahora', modal: null, whenTimes: false }}) }}, {{ label: 'Programar viaje', icon: 'event', pick: () => set({{ whenTimes: true }}) }}],
      whenTimes: !!st.whenTimes,
      slotOptions: ['Hoy 18:30', 'Hoy 19:00', 'Hoy 19:30', 'Mañana 8:00'].map((t) => ({{ label: t, pick: () => set({{ when: t, modal: null, whenTimes: false }}) }})),
      couponBarText: st.coupon ? (st.coupon === 'first' ? 'Cupón de primer viaje · −' : st.coupon === 'free' ? 'Viaje gratis · −' : 'Cupón BIENVENIDA · −') + money(CD) : 'Disfruta los cupones disponibles',
      couponBarStyle: 'height: 35px; margin: 0 2px; border: none; border-radius: 12px; display: flex; align-items: center; justify-content: center; gap: 8px; font-family: inherit; font-size: 13.5px; font-weight: 800; cursor: pointer; ' + (st.coupon ? 'background: #ECFDF3; color: #16A34A; margin-top: 6px; height: 37px;' : 'background: #E6EEFC; color: {BLUE}; margin-top: 6px; height: 37px;'),
      hasCoupon: DISC > 0, noCoupon: DISC === 0, couponBase: money(FIXED), couponDisc: '−' + money(DISC), couponPrice: money(FIXED - DISC),
      couponSection: st.coupon ? 'Puesto en este viaje' : 'Tus cupones',
      couponList: st.coupon ? [{{ title: st.coupon === 'free' ? 'VIAJE GRATIS · −' + money(CD) : st.coupon === 'first' ? 'MIPRIMERVIAJE · 30 %' : 'BIENVENIDA · −' + money(1000), sub: st.coupon === 'first' ? 'Se puso solo por ser tu primer viaje' : st.coupon === 'free' ? 'Solo efectivo' : 'Vence el 31 de diciembre', action: 'Quitar', pick: () => set({{ coupon: false, modal: null }}) }}] : [{{ title: 'BIENVENIDA · −' + money(1000), sub: 'Vence el 31 de diciembre', action: 'Poner', pick: () => set({{ coupon: true, modal: null }}) }}, {{ title: 'VIAJE GRATIS · hasta ' + money(3000), sub: 'Solo efectivo', action: 'Efectivo', pick: () => set({{ coupon: 'free', pay: 'cash', modal: null, mixW: false }}) }}],
      svcIs_0: SI === 0, svcIs_1: SI === 1, svcIs_2: SI === 2, svcLab_0: (delivery ? EVS : SVCS)[0].name, svcLab_1: (delivery ? EVS : SVCS)[1].name, svcLab_2: (delivery ? EVS : SVCS)[2].name,
      svcName: SV.name, svcIcon: SV.icon, showCarousel: (!!st.multi || delivery) && st.routeOpen !== false,
      svcTabs: SVCS.map((v, i) => {{ const on = i === (st.svc || 0); return {{ label: v.tab, icon: v.icon, sel: on ? 'true' : 'false', pick: () => {{ if (!on) set({{ svc: i, fare: null }}); }}, style: 'flex: none; width: 78px; min-height: 62px; padding: 7px 4px; border-radius: 14px; display: flex; flex-direction: column; align-items: center; justify-content: center; gap: 4px; font-family: inherit; font-size: 11.5px; font-weight: 800; text-align: center; cursor: pointer; box-sizing: border-box; ' + (on ? 'background: #E6EEFC; color: {BLUE}; border: 1.5px solid {BLUE};' : 'background: #F1F3F6; color: #111827; border: 1.5px solid transparent;') }}; }}),
      svcSel_0: (st.svc || 0) === 0 ? 'true' : 'false', svcPick_0: () => {{ if ((st.svc || 0) !== 0) set({{ svc: 0, fare: null }}); }},
      svcTabStyle_0: 'flex: none; min-width: 64px; min-height: 52px; padding: 4px 10px 5px; white-space: nowrap; border-radius: 14px; display: flex; flex-direction: column; align-items: center; justify-content: flex-end; gap: 1px; font-family: inherit; font-size: 11px; font-weight: 800; text-align: center; cursor: pointer; box-sizing: border-box; ' + ((st.svc || 0) === 0 ? 'background: #E6EEFC; color: {BLUE}; border: 1.5px solid {BLUE};' : 'background: #F1F3F6; color: #4B5563; border: 1.5px solid transparent;'),
      svcImgStyle_0: 'display: block; width: 44px; line-height: 0; ' + ((st.svc || 0) === 0 ? '' : 'filter: grayscale(1); opacity: 0.55;'),
      svcSel_1: (st.svc || 0) === 1 ? 'true' : 'false', svcPick_1: () => {{ if ((st.svc || 0) !== 1) set({{ svc: 1, fare: null }}); }},
      svcTabStyle_1: 'flex: none; min-width: 64px; min-height: 52px; padding: 4px 10px 5px; white-space: nowrap; border-radius: 14px; display: flex; flex-direction: column; align-items: center; justify-content: flex-end; gap: 1px; font-family: inherit; font-size: 11px; font-weight: 800; text-align: center; cursor: pointer; box-sizing: border-box; ' + ((st.svc || 0) === 1 ? 'background: #E6EEFC; color: {BLUE}; border: 1.5px solid {BLUE};' : 'background: #F1F3F6; color: #4B5563; border: 1.5px solid transparent;'),
      svcImgStyle_1: 'display: block; width: 44px; line-height: 0; ' + ((st.svc || 0) === 1 ? '' : 'filter: grayscale(1); opacity: 0.55;'),
      svcSel_2: (st.svc || 0) === 2 ? 'true' : 'false', svcPick_2: () => {{ if ((st.svc || 0) !== 2) set({{ svc: 2, fare: null }}); }},
      svcTabStyle_2: 'flex: none; min-width: 64px; min-height: 52px; padding: 4px 10px 5px; white-space: nowrap; border-radius: 14px; display: flex; flex-direction: column; align-items: center; justify-content: flex-end; gap: 1px; font-family: inherit; font-size: 11px; font-weight: 800; text-align: center; cursor: pointer; box-sizing: border-box; ' + ((st.svc || 0) === 2 ? 'background: #E6EEFC; color: {BLUE}; border: 1.5px solid {BLUE};' : 'background: #F1F3F6; color: #4B5563; border: 1.5px solid transparent;'),
      svcImgStyle_2: 'display: block; width: 44px; line-height: 0; ' + ((st.svc || 0) === 2 ? '' : 'filter: grayscale(1); opacity: 0.55;'),
      planStyle: 'position: absolute; inset: 0; background: #FFFFFF; z-index: 5; transform: translateY(' + (st.plan ? '0' : '100%') + ');',
      schedStyle: 'position: absolute; left: 0; right: 0; bottom: 0; background: #FFFFFF; border-radius: 28px 28px 0 0; box-shadow: 0 -10px 40px rgba(17,24,39,0.25); z-index: 6; user-select: none; -webkit-user-select: none; transform: translateY(' + (st.sched ? '0' : '110%') + ');',
      times: ['Ahora', 'Hoy 18:00', 'Hoy 18:30', 'Hoy 19:00'].map((t) => ({{ label: t, pick: () => set(t === 'Ahora' ? {{ when: t, sched: false }} : {{ when: t, sched: false, service: 'ride', screen: 'map', plan: false, focus: 'dest', back: null, pinMoved: false, mx: 0, my: 0 }}), style: 'min-height: 52px; border-radius: 14px; font-size: 16px; font-weight: 700; cursor: pointer; text-align: left; padding: 0 16px; border: 2px solid ' + (st.when === t ? '{BLUE}' : '#E5E7EB') + '; background: ' + (st.when === t ? '#E6EEFC' : '#FFFFFF') }})),
      openPlan: () => set({{ screen: 'map', plan: false, focus: 'dest', query: '', service: st.homeSet === 2 || st.homeSet === 8 ? 'delivery' : 'ride', termsAsk: st.homeSet === 2 || st.homeSet === 8, termsCheck: false, back: null, pinMoved: false, mx: 0, my: 0 }}),
      typeHere: () => set({{ plan: true, query: '' }}),
      typeOther: () => set({{ plan: true, query: '', focus: st.focus === 'origin' ? 'dest' : 'origin' }}),
      otherLabel: st.focus === 'origin' ? 'Hasta' : 'Desde',
      otherValue: st.focus === 'origin' ? (st.dest || 'Elige el destino') : (st.origin || 'Tu ubicación'),
      editTripDest: () => set({{ plan: true, focus: 'dest', query: '' }}),
      typePickup: () => set({{ plan: true, query: '', focus: 'origin', back: 'pickup' }}),
      closePlan: () => set({{ plan: false, query: '' }}),
      inTrip,
      openSchedule: () => set({{ sched: true }}), schedOpen: !!st.sched, closeSched: () => {{ this.qSwiped = false; set({{ sched: false }}); }}, schedDown: (e) => {{ this.qy = e.clientY; try {{ e.currentTarget.setPointerCapture(e.pointerId); }} catch (_) {{}} }}, schedUp: (e) => {{ if (this.qy != null && e.clientY - this.qy > 20) {{ this.qSwiped = true; set({{ sched: false }}); }} this.qy = null; }},
      pickCasa: () => toRoute('Casa · Bolívar 471'), pickTrabajo: () => toRoute('Trabajo · Av. Arturo Prat 1050'), pickZofri: () => toRoute('Mall Zofri'),
      go_ride: () => set({{ screen: 'map', plan: false, focus: 'dest', query: '', service: 'ride', back: null, pinMoved: false, mx: 0, my: 0 }}),
      termsAsk: !!st.termsAsk, termsChecked: st.termsCheck ? 'true' : 'false', termsOff: st.termsCheck ? 'false' : 'true',
      toggleTerms: () => set({{ termsCheck: !st.termsCheck }}), acceptTerms: () => {{ if (st.termsCheck) set({{ termsAsk: false }}); }}, leaveTerms: () => set({{ termsAsk: false, screen: 'home', service: 'ride' }}),
      termsBoxStyle: 'flex: none; width: 24px; height: 24px; box-sizing: border-box; border-radius: 7px; display: flex; align-items: center; justify-content: center; color: #FFFFFF; border: 2px solid ' + (st.termsCheck ? '{BLUE}' : '#6B7280') + '; background: ' + (st.termsCheck ? '{BLUE}' : '#FFFFFF'),
      termsBtnStyle: 'width: 100%; min-height: 52px; border: none; border-radius: 26px; font-size: 16px; font-weight: 700; cursor: ' + (st.termsCheck ? 'pointer' : 'default') + '; background: ' + (st.termsCheck ? '{BLUE}' : '#E5E7EB') + '; color: ' + (st.termsCheck ? '#FFFFFF' : '#6B7280'),
      go_delivery: () => set({{ termsAsk: true, termsCheck: false, svc: 0, fare: null, coupon: false, plus: false, ...PKG0, screen: 'map', plan: false, focus: 'dest', query: '', service: 'delivery', dest: '', back: null, pinMoved: false, mx: 0, my: 0 }}),
      go_restaurants: () => set({{ screen: 'market', mkSvc: 'restaurants', mkCat: '', mkQ: '', mkSort: 0, mkD: false, mkP: false, mkEta: 0, mkSh: '' }}),
      go_markets: () => set({{ screen: 'market', mkSvc: 'markets', mkCat: '', mkQ: '', mkSort: 0, mkD: false, mkP: false, mkEta: 0, mkSh: '' }}),
      typeQ: (e) => set({{ query: e.target.value }}),
      focusOrigin: () => {{ if (st.focus !== 'origin') set({{ focus: 'origin', query: '' }}); }},
      focusDest: () => {{ if (st.focus !== 'dest') set({{ focus: 'dest', query: '' }}); }},
      swap: () => set({{ origin: st.dest, dest: st.origin, query: '' }}),
      pinOnMap: () => set({{ plan: false, screen: 'map', query: '', pinMoved: false, back: ['assigned', 'arrived', 'ontrip'].includes(st.screen) ? st.screen : (st.back || null) }}),
      mapBack: () => set({{ plan: false, screen: st.back || 'home', back: null }}),
      confirmPin: () => {{
        const next = {{}};
        const f = st.focus === 'origin' ? 'origin' : 'dest';
        next[f] = 'Calle Ernesto Riquelme 1360';
        const origin = f === 'origin' ? 'Calle Ernesto Riquelme 1360' : st.origin;
        const dest = f === 'dest' ? 'Calle Ernesto Riquelme 1360' : st.dest;
        if (st.back) {{ next.screen = st.back === 'pickup' && f === 'dest' ? 'route' : st.back; next.back = null; next.plan = false; next.pk = null; next.pcam = null; next.pLimit = false; }}
        else if (origin && dest) {{ next.screen = 'route'; next.plan = false; }}
        else {{ next.plan = true; next.focus = origin ? 'dest' : 'origin'; }}
        set(next);
      }},
      routeBack: () => set({{ screen: 'home', dest: '', plan: false }}),
      editTrip: () => set({{ plan: true, focus: 'origin', query: '', back: null }}),
      request: () => delivery ? set({{ screen: 'parcel', back: null, pkgE: false }}) : set({{ screen: 'pickup', pk: null, pcam: null, pLimit: false, back: null }}),
      cancelSearch: () => set({{ screen: 'route' }}),
      isPickup: st.screen === 'pickup',
      pickupCenter: () => set({{ pk: null, pcam: null, pLimit: false }}),
      pkStill: !st.pcam,
      pkWorld: 'position: absolute; left: 185px; top: 300px; width: 0; height: 0; transform: translate(' + (-pkCam.x) + 'px, ' + (-pkCam.y) + 'px); ' + (st.pcam ? '' : 'transition: transform .22s ease-out'),
      pkDown: (e) => {{ try {{ e.currentTarget.setPointerCapture(e.pointerId); }} catch (_) {{}} const el = e.currentTarget, b = el.getBoundingClientRect(), k = el.offsetWidth / b.width; this.pd = {{ x: e.clientX, y: e.clientY, k, cx: pkCam.x, cy: pkCam.y, tx: (e.clientX - b.left) * k - 185, ty: (e.clientY - b.top) * k - 300, moved: false }}; }},
      pkMove: (e) => {{ const d = this.pd; if (!d) return; const dx = (e.clientX - d.x) * d.k, dy = (e.clientY - d.y) * d.k; if (!d.moved && Math.abs(dx) + Math.abs(dy) < 6) return; d.moved = true; d.at = {{ x: Math.max(-320, Math.min(320, d.cx - dx)), y: Math.max(-320, Math.min(320, d.cy - dy)) }}; this.setState({{ pcam: d.at }}); }},
      pkUp: () => {{ const d = this.pd; this.pd = null; if (!d) return; const at = d.moved ? d.at : {{ x: d.cx + d.tx, y: d.cy + d.ty }}; set({{ pk: pkNear(at), pcam: null, pLimit: Math.hypot(at.x, at.y) > 235 }}); }},
      pickupStreet: pkSel.name, pickupKind: pkSel.kind, pickupNear: pkSel.kind + ' · a ' + Math.max(5, Math.round(Math.hypot(pkSel.x, pkSel.y) / 1.1 / 5) * 5) + ' m de ti',
      walkLine: 'M0 0 L' + pkSel.x + ' ' + pkSel.y,
      pLimit: !!st.pLimit && !st.pcam,
      confirmPickup: () => {{ const origin = pkSel.name; if (st.when && st.when !== 'Ahora') {{ set({{ screen: 'scheduled', origin, reserved: false }}); return; }} set({{ screen: 'searching', origin }}); clearTimeout(this.t); this.t = setTimeout(() => {{ if (this.state.screen === 'searching') this.setState({{ screen: 'offers', rejected: [] }}); }}, 3000); }},
      pickupBack: () => set({{ screen: delivery ? 'parcel' : 'route', back: null }}),
      doneTitle: delivery ? 'Paquete entregado en ' + st.dest : 'Llegaste a ' + st.dest, doneFare: money(fixedMode && DISC > 0 ? FIXED : DRV.fare), doneTotal: money(fixedMode && DISC > 0 ? FIXED - DISC : DRV.fare), pkMark: delivery ? 'Recogida' : 'Inicio de viaje',
      donePhoto: delivery,
      doneMissing: !(st.rating > 0) || (st.plus !== false && !st.umb),
      doneDisabled: (!(st.rating > 0) || (st.plus !== false && !st.umb)) ? 'true' : 'false',
      doneHint: !(st.rating > 0) && st.plus !== false && !st.umb ? 'Califica el viaje y responde lo de la sombrilla para continuar.' : !(st.rating > 0) ? (delivery ? 'Califica el envío para continuar.' : 'Califica el viaje para continuar.') : 'Responde si el conductor tenía sombrilla para continuar.',
      doneStyle: 'min-height: 56px; border: none; border-radius: 28px; font-size: 17px; font-weight: 700; width: 100%; ' + ((!(st.rating > 0) || (st.plus !== false && !st.umb)) ? 'background: #E5E7EB; color: #6B7280; cursor: not-allowed;' : 'background: {BLUE}; color: #FFFFFF; cursor: pointer;'),
      umbChip: 'flex: none; font-size: 11px; font-weight: 800; padding: 4px 8px; border-radius: 10px; ' + (st.plus !== false ? 'background: #E6EEFC; color: {BLUE};' : 'background: #F1F3F6; color: #4B5563;'),
      umbChipText: st.plus !== false ? 'Con sombrilla' : 'Sin sombrilla',
      askUmbrella: st.plus !== false,
      togglePlus: () => set({{ plus: st.plus === false, umb: null }}),
      plusSimLabel: st.plus !== false ? 'Simular: ofreció sombrilla ✓' : 'Simular: sin sombrilla',
      umbNo: () => set({{ umb: 'no' }}), umbYes: () => set({{ umb: 'si' }}),
      umbNoStyle: 'min-height: 48px; border-radius: 12px; font-size: 14px; font-weight: 700; cursor: pointer; border: 2px solid ' + (st.umb === 'no' ? '#D92D20' : '#E5E7EB') + '; background: ' + (st.umb === 'no' ? '#FEF2F2' : '#FFFFFF') + '; color: ' + (st.umb === 'no' ? '#D92D20' : '#111827'),
      umbYesStyle: 'min-height: 48px; border-radius: 12px; font-size: 14px; font-weight: 700; cursor: pointer; border: 2px solid ' + (st.umb === 'si' ? '{BLUE}' : '#E5E7EB') + '; background: ' + (st.umb === 'si' ? '#E6EEFC' : '#FFFFFF') + '; color: #111827',
      isOffers: st.screen === 'offers',
      offersTitle: offersLeft.length === 1 ? 'Tienes 1 oferta' : 'Tienes ' + offersLeft.length + ' ofertas',
      offerCards: offersLeft.map((o) => ({{ ...o, price: money(o.fare), yours: !driverMode && o.fare === fare,
        barStyle: 'height: 4px; width: ' + Math.round(o.secs / 30 * 100) + '%; background: ' + (o.secs <= 8 ? '#F79009' : '{BLUE}'),
        umbStyle: 'align-self: flex-start; display: inline-flex; align-items: center; gap: 5px; margin-top: 10px; padding: 5px 10px; border-radius: 99px; font-size: 12px; font-weight: 800; ' + (o.umb ? 'background: #E6EEFC; color: {BLUE};' : 'background: #F1F3F6; color: #111827;'),
        umbIcon: o.umb ? 'beach_access' : 'two_wheeler', umbIconStyle: 'font-size: 15px; color: ' + (o.umb ? '{BLUE}' : '#111827'),
        umbText: o.umb ? 'Moto con sombrilla' : 'Moto sin sombrilla',
        accept: () => set({{ tripStart: true, screen: 'assigned', plus: !delivery && !st.night && o.umb, drv: o.id, tripOpen: false, ack: false }}),
        reject: () => {{ const r = [...(st.rejected || []), o.id]; set(r.length >= OFFERS.length ? {{ rejected: r, screen: 'searching' }} : {{ rejected: r }}); }} }})),
      umbHours: !st.night && !delivery, toggleNight: () => set({{ night: !st.night }}),
      nightSimLabel: st.night ? 'Simular: de día (6:00 a 18:00) ›' : 'Simular: de noche (después de las 18:00) ›',
      homeSearchText: HOME_SETS[st.homeSet || 0].includes('delivery') && !HOME_SETS[st.homeSet || 0].includes('ride') ? '¿A dónde enviamos?' : '¿A dónde vas?', homeSearchSize: st.homeSet === 2 || st.homeSet === 8 ? '16px' : '18px', svcTri: HOME_SETS[st.homeSet || 0].length === 3 ? 'tri' : '', svcCols: HOME_SETS[st.homeSet || 0].length === 3 ? 'repeat(3, minmax(0, 1fr))' : 'repeat(2, minmax(0, 1fr))',
      showServices: HOME_SETS[st.homeSet || 0].length >= 2,
      svcOn_ride: HOME_SETS[st.homeSet || 0].includes('ride'), svcOn_delivery: HOME_SETS[st.homeSet || 0].includes('delivery'), svcOn_restaurants: mkR, svcOn_markets: mkS,
      svcSoon: homeSoon, evMore: !(delivery && homeSoon), mkDuo: duo, mkHasHome: !duo, mkDuoR: () => {{ if (st.mkSvc !== 'restaurants') v.go_restaurants(); }}, mkDuoS: () => {{ if (st.mkSvc !== 'markets') v.go_markets(); }},
      mkDuoRSt: duoSt(st.mkSvc !== 'markets'), mkDuoSSt: duoSt(st.mkSvc === 'markets'), mkDuoRSel: st.mkSvc !== 'markets' ? 'true' : 'false', mkDuoSSel: st.mkSvc === 'markets' ? 'true' : 'false', duoOut: () => set({{ homeSet: 6, screen: 'home', ncSheet: false }}),
      cycleSvcs: () => {{ const n = ((st.homeSet || 0) + 1) % HOME_SETS.length; set({{ homeSet: n, ...(n === 5 ? {{ screen: 'market', mkSvc: 'restaurants', mkCat: '', mkQ: '', mkSh: '' }} : {{}}) }}); }},
      svcSimLabel: ['Simular: todos los servicios ›', 'Simular: solo Viajes activo ›', 'Simular: Envíos y Restaurante ›', 'Simular: sin Súper ›', 'Simular: muy pronto ›', '', 'Simular: sin cobertura ›', 'Simular: sin servicios ›', 'Simular: Envíos y Súper ›'][st.homeSet || 0],
      toggleAuto: () => set({{ auto: !st.auto }}),
      autoChecked: st.auto ? 'true' : 'false',
      autoTrack: 'width: 48px; height: 28px; border-radius: 14px; flex: none; box-sizing: border-box; display: flex; align-items: center; padding: 0 4px; border: 2px solid ' + (st.auto ? '{BLUE}' : '#6B7280') + '; background: ' + (st.auto ? '{BLUE}' : '#F1F3F6') + '; justify-content: ' + (st.auto ? 'flex-end' : 'flex-start'),
      autoKnob: 'width: 16px; height: 16px; border-radius: 8px; background: ' + (st.auto ? '#FFFFFF' : '#6B7280'),
    }};
    for (const k of ['home', 'wallet', 'history', 'profile']) {{
      const on = tabOf === k;
      const c = on ? '{BLUE}' : '#4B5563';
      v['tab_' + k] = () => set({{ screen: k, plan: false, sched: false, hId: null, wlMet: false }});
      v['cur_' + k] = on ? 'page' : 'false';
      v['tabColor_' + k] = c;
      v['tabStyle_' + k] = 'flex: 1; min-width: 0; height: 60px; border: none; border-radius: 30px; font-family: inherit; display: flex; flex-direction: column; align-items: center; justify-content: center; gap: 2px; cursor: pointer; background: ' + (on ? '#E6EEFC' : 'transparent');
      v['tabLabel_' + k] = 'font-size: 11px; color: ' + c + '; font-weight: ' + (on ? '900' : '700');
    }}
    const EK = ['map', 'route', 'parcel', 'pickup', 'searching', 'offers', 'assigned', 'arrived', 'ontrip', 'done'];
    let oHist;
    let current = delivery && !st.sched && EK.includes(st.screen) ? 'e_' + st.screen : st.sched ? 'schedule' : st.plan ? 'plan' : (st.screen === 'home' && st.homeSet === 1) ? 'homeone' : (st.screen === 'home' && homeSoon) ? 'homesoon' : (st.screen === 'home' && st.homeSet === 6) ? 'nocov' : (st.screen === 'home' && st.homeSet === 7) ? 'nosvc' : (st.screen === 'market' && duo) ? 'marketduo' : (st.screen === 'history' && st.homeSet === 1) ? 'historyone' : (st.screen === 'route' && st.offerOnly) ? 'routeoffer' : (st.screen === 'route' && !st.multi && st.coupon === 'first') ? 'routefirst' : (st.screen === 'route' && !st.multi && st.coupon === 'free') ? 'routefree' : (st.screen === 'route' && st.multi) ? 'routemulti' : (st.screen === 'market' && st.mkSvc === 'markets') ? 'market2' : st.screen;
    const jumps = {{
      home: {{ screen: 'home', plan: false, sched: false, homeSet: 0 }},
      homeone: {{ screen: 'home', plan: false, sched: false, homeSet: 1 }},
      homesoon: {{ screen: 'home', plan: false, sched: false, homeSet: 4, service: 'ride' }},
      nocov: {{ screen: 'home', plan: false, sched: false, homeSet: 6, ncSheet: false }},
      nosvc: {{ screen: 'home', plan: false, sched: false, homeSet: 7, ncSheet: false }},
      marketduo: {{ screen: 'market', plan: false, sched: false, homeSet: 5, mkSvc: 'restaurants', mkCat: '', mkQ: '', mkSort: 0, mkD: false, mkP: false, mkEta: 0, mkSh: '', mkSmall: false }},
      plan: {{ screen: 'map', plan: true, sched: false, focus: 'dest', query: '', back: null }},
      map: {{ screen: 'map', plan: false, sched: false, focus: 'dest', back: null, pinMoved: false, mx: 0, my: 0 }},
      pickup: {{ screen: 'pickup', plan: false, sched: false, dest: st.dest || 'Mall Zofri', pk: null, pcam: null, pLimit: false }},
      route: {{ screen: 'route', pm: null, offerOnly: false, coupon: st.coupon === true, mixW: false, plan: false, sched: false, multi: false, svc: 0, fare: null, dest: st.dest || 'Mall Zofri' }},
      routemulti: {{ screen: 'route', pm: null, offerOnly: false, plan: false, sched: false, multi: true, svc: 0, fare: null, routeOpen: true, dest: st.dest || 'Mall Zofri' }},
      routefirst: {{ screen: 'route', pm: null, offerOnly: false, coupon: 'first', pay: 'cash', mixW: false, plan: false, sched: false, multi: false, svc: 0, fare: null, routeOpen: true, dest: st.dest || 'Mall Zofri' }},
      routefree: {{ screen: 'route', pm: null, offerOnly: false, coupon: 'free', pay: 'cash', mixW: false, plan: false, sched: false, multi: false, svc: 0, fare: null, routeOpen: true, dest: st.dest || 'Mall Zofri' }},
      routeoffer: {{ screen: 'route', pm: null, mixW: false, offerOnly: true, coupon: false, plan: false, sched: false, multi: false, svc: 0, fare: null, routeOpen: true, dest: st.dest || 'Mall Zofri' }},
      searching: {{ screen: 'searching', plan: false, sched: false, dest: st.dest || 'Mall Zofri' }},
      offers: {{ screen: 'offers', plan: false, sched: false, dest: st.dest || 'Mall Zofri', rejected: [] }},
      schedule: {{ screen: 'home', plan: false, sched: true }},
      scheduled: {{ screen: 'scheduled', plan: false, sched: false, reserved: false, when: (st.when && st.when !== 'Ahora') ? st.when : 'Hoy 19:00', dest: st.dest || 'Mall Zofri' }},
      assigned: {{ screen: 'assigned', plan: false, sched: false, dest: st.dest || 'Mall Zofri' }},
      arrived: {{ screen: 'arrived', plan: false, sched: false, dest: st.dest || 'Mall Zofri' }},
      ontrip: {{ screen: 'ontrip', plan: false, sched: false, dest: st.dest || 'Mall Zofri' }},
      done: {{ screen: 'done', plan: false, sched: false, dest: st.dest || 'Mall Zofri' }},
      market: {{ screen: 'market', plan: false, sched: false, homeSet: 0, mkSvc: 'restaurants', mkCat: '', mkQ: '', mkSort: 0, mkD: false, mkP: false, mkEta: 0, mkSh: '', mkSmall: false }},
      market2: {{ screen: 'market', plan: false, sched: false, homeSet: 0, mkSvc: 'markets', mkCat: '', mkQ: '', mkSort: 0, mkD: false, mkP: false, mkEta: 0, mkSh: '', mkSmall: false }},
      wallet: {{ screen: 'wallet', plan: false, sched: false, wlMet: false, wlSim: 0 }},
      historyone: {{ screen: 'history', homeSet: 1, plan: false, sched: false, hId: null, hSvc: 'all', hSvcOpen: false, hCount: 10, hLoad: false, hFail: false, hSim: 0 }},
      history: {{ screen: 'history', homeSet: 0, plan: false, sched: false, hId: null, hSvc: 'all', hSvcOpen: false, hCount: 10, hLoad: false, hFail: false, hSim: 0 }},
      profile: {{ screen: 'profile', plan: false, sched: false }},
    }};
    for (const k of ['home', 'homeone', 'plan', 'map', 'pickup', 'route', 'routemulti', 'searching', 'offers', 'schedule', 'scheduled', 'assigned', 'arrived', 'ontrip', 'done']) jumps[k] = {{ ...jumps[k], service: 'ride', ...(delivery ? {{ plus: true, svc: 0, fare: null, dest: '' }} : {{}}), ...(delivery && jumps[k].dest ? {{ dest: jumps[k].dest }} : {{}}) }};
    for (const k of EK) jumps['e_' + k] = {{ ...(jumps[k] || {{ screen: 'parcel', plan: false, sched: false, dest: st.dest || 'Mall Zofri' }}), service: 'delivery', multi: false, routeOpen: true, coupon: false, plus: false, svc: delivery ? (st.svc || 0) : 0, fare: delivery ? (st.fare || null) : null, ...(delivery ? {{}} : PKG0) }};
    // Datos de ejemplo: [grupo, tipo, título, destino o productos, fecha, precio, estado, origen, km, min]
    const HP = [
      ['p', 'restaurants', 'Sabores del Puerto', '2 productos', 'Hoy 20:05', 9800, 'En camino'],
      ['p', 'moto', 'Mototaxi', 'Terminal Agropecuario', 'Mañana 07:00', 2500, 'Programado', 'Playa Cavancha', '4.1', 11],
    ];
    const HH = [
      ['Hoy', 'restaurants', 'Sabores del Puerto', '2 productos', 'Hoy 13:20', 11900],
      ['Hoy', 'moto', 'Mototaxi', 'Mall Zofri', 'Hoy 08:42', 2500, '', 'Av. Arturo Prat 2120', '3.4', 9],
      ['Hoy', 'auto', 'Económico', 'Hospital Regional', 'Hoy 07:55', 3500, 'Cancelado', 'Baquedano 1050', '2.8', 8],
      ['Este mes', 'markets', 'Súper Central', '8 productos', '19/12 18:10', 24300],
      ['Este mes', 'delivery', 'Envío', 'Tarapacá 1320', '18/12 13:05', 3000, '', 'Sotomayor 640', '2.1', 7],
      ['Este mes', 'moto', 'Mototaxi', 'Playa Cavancha', '17/12 21:15', 2500, '', 'Mall Zofri', '3.6', 10],
      ['Este mes', 'restaurants', 'Pizzería Don Luis', '1 producto', '15/12 21:10', 8900],
      ['Este mes', 'auto', 'Económico', 'Plaza Prat', '14/12 19:30', 3500, '', 'Los Rieles 3500', '5.2', 14],
      ['Este mes', 'restaurants', 'Sabores del Puerto', '3 productos', '11/12 13:40', 14200],
      ['Este mes', 'markets', 'Súper Central', '5 productos', '09/12 12:00', 15700],
      ['Este mes', 'restaurants', 'Pollos El Norte', '2 productos', '06/12 20:30', 0, 'Cancelado'],
      ['Este mes', 'moto', 'Mototaxi', 'Universidad Arturo Prat', '02/12 06:30', 2500, '', 'Los Rieles 3500', '5.0', 12],
      ['Noviembre', 'restaurants', 'Pizzería Don Luis', '2 productos', '28/11 20:15', 15600],
      ['Noviembre', 'delivery', 'Envío', 'Baquedano 1050', '25/11 10:40', 3000, '', 'Tarapacá 1320', '1.9', 6],
      ['Noviembre', 'moto', 'Mototaxi', 'Mall Zofri', '22/11 17:05', 2500, '', 'Av. Arturo Prat 2120', '3.4', 9],
      ['Noviembre', 'auto', 'Económico', 'Playa Cavancha', '18/11 22:10', 3500, '', 'Plaza Prat', '3.0', 9],
      ['Noviembre', 'markets', 'Súper Central', '12 productos', '15/11 11:25', 31400],
      ['Noviembre', 'moto', 'Mototaxi', 'Hospital Regional', '10/11 08:20', 2500, '', 'Playa Cavancha', '3.1', 9],
      ['Noviembre', 'restaurants', 'Sabores del Puerto', '2 productos', '07/11 14:00', 10800],
      ['Noviembre', 'moto', 'Mototaxi', 'Plaza Prat', '03/11 19:45', 2000, 'Cancelado', 'Mall Zofri', '2.9', 8],
      ['Octubre', 'auto', 'Económico', 'Mall Zofri', '21/10 05:30', 3500, '', 'Baquedano 1050', '3.8', 10],
      ['Octubre', 'delivery', 'Envío', 'Sotomayor 640', '14/10 11:20', 3000, '', 'Baquedano 1050', '1.2', 5],
      ['Octubre', 'moto', 'Mototaxi', 'Mall Zofri', '09/10 18:45', 2500, '', 'Plaza Prat', '2.9', 8],
      ['Septiembre', 'moto', 'Mototaxi', 'Plaza Prat', '30/09 09:10', 2000, '', 'Playa Cavancha', '2.4', 7],
    ];
    const HIST = [...HP, ...HH].map((a, n) => {{
      const ride = ['moto', 'auto', 'delivery'].includes(a[1]);
      const fd = a[4].replace('Hoy', '21/12').replace('Mañana', '22/12').split(' ');
      return {{ id: 'h' + n, g: a[0], ty: a[1], svc: ['moto', 'auto'].includes(a[1]) ? 'ride' : a[1], title: a[2], to: a[3], sub: ride ? 'A ' + a[3] : a[3], when: a[4], fare: money(a[5]), st: a[6] || '', from: a[7], km: a[8] + ' km', min: a[9] + ' min', ride,
        date: fd[0] + '/2026 · ' + fd[1], code: (0x7F3A91C2 - n * 48271533).toString(16).toUpperCase(), pay: 'Efectivo', drv: a[6] ? '' : 'Carlos Rojas', reason: 'Sin motivo registrado' }};
    }});
    // Solo existen los servicios activos de la ciudad; en la app, además, lo que ya estaba en curso se ve hasta terminar.
    const hAct = HOME_SETS[st.homeSet || 0];
    const HSV = [['all', 'Todos los servicios'], ['ride', 'Viajes'], ['delivery', 'Envíos'], ['restaurants', 'Restaurante'], ['markets', 'Súper']].filter(([k]) => k === 'all' || hAct.includes(k));
    const hS = st.hSvc && hAct.includes(st.hSvc) ? st.hSvc : 'all', hSim = st.hSim || 0, hC = st.hCount === undefined ? 10 : st.hCount;
    const hBy = (h) => hS === 'all' || h.svc === hS;
    const hPend = hSim === 1 ? [] : HIST.filter((h) => h.g === 'p' && hAct.includes(h.svc) && hBy(h));
    const hPast = hSim === 1 ? [] : HIST.filter((h) => h.g !== 'p' && hAct.includes(h.svc) && hBy(h));
    const hSeen = hPast.slice(0, hC);
    const hMore = (n) => {{ set({{ hLoad: true, hFail: false }}); clearTimeout(this.ht); this.ht = setTimeout(() => this.setState((this.state.hSim === 3) ? {{ hLoad: false, hFail: true }} : {{ hLoad: false, hCount: n }}), 1100); }};
    const hFresh = (x) => {{ set({{ hSvcOpen: false, hCount: 0, ...x }}); hMore(10); }};
    const hIco = (t) => ({{ i_moto: t === 'moto' || t === 'ride', i_auto: t === 'auto', i_delivery: t === 'delivery', i_restaurants: t === 'restaurants', i_markets: t === 'markets', i_all: t === 'all' }});
    const hRow = (h, n) => ({{ ...h, ...hIco(h.ty), price: h.st === 'Cancelado' ? '' : h.fare, pillText: h.st, open: () => {{ if (h.ride) set({{ hId: h.id }}); else set(oHist(h)); }},
      style: 'display: flex; align-items: center; gap: 12px; width: 100%; box-sizing: border-box; padding: 12px 14px; border: none; border-top: ' + (n ? '1px solid #E5E7EB' : 'none') + '; background: #FFFFFF; font-family: inherit; color: #111827; text-align: left; cursor: pointer',
      pill: 'padding: 4px 8px; border-radius: 9px; font-size: 11px; font-weight: 900; white-space: nowrap; ' + (h.st === 'Cancelado' ? 'color: #D92D20; background: #FEF2F2' : 'color: #0B57D0; background: #E6EEFC') }});
    const hGroups = hPend.length ? [{{ title: 'En curso y programados', rows: hPend.map(hRow) }}] : [];
    for (const t of ['Hoy', 'Este mes', 'Noviembre', 'Octubre', 'Septiembre']) {{ const l = hSeen.filter((h) => h.g === t); if (l.length) hGroups.push({{ title: t, rows: l.map(hRow) }}); }}
    const hd = st.hId ? HIST.find((h) => h.id === st.hId) : null;
    const hdOk = hd && !hd.st, hdNo = hd && hd.st === 'Cancelado', hCol = hdOk ? '22,163,74' : hdNo ? '217,45,32' : '11,87,208';
    const hEnv = hd && hd.ty === 'delivery';
    Object.assign(v, {{
      hError: hSim === 2, hOk: hSim !== 2, hGroups, hLoading: !!st.hLoad, hMoreError: !!st.hFail && !st.hLoad,
      hEmpty: !st.hLoad && hPend.length + hPast.length === 0, hEnd: !st.hLoad && !st.hFail && hPast.length > 0 && hC >= hPast.length,
      hEmptyTitle: 'Todavía no hay nada aquí', hEmptyText: 'Lo que pidas aparecerá aquí.', hCanF: hAct.length >= 2,
      hScroll: (e) => {{ const el = e.currentTarget || e.target; if (!st.hLoad && !st.hFail && !this.state.hLoad && hC < hPast.length && el.scrollTop + el.clientHeight > el.scrollHeight - 260) hMore(hC + 10); }},
      hRetry: () => {{ set({{ hSim: 0 }}); hMore(hSim === 2 ? 10 : hC + 10); }},
      hReload: () => hFresh({{ hSim: hSim === 2 ? 0 : hSim }}),
      hSim: () => {{ clearTimeout(this.ht); set({{ hSim: (hSim + 1) % 4, hLoad: false, hFail: false, hCount: 10 }}); }}, hSimLabel: ['Simular: normal ›', 'Simular: vacío ›', 'Simular: error ›', 'Simular: falla al bajar ›'][hSim],
      hOpenSvc: () => set({{ hSvcOpen: true }}), hCloseSvc: () => set({{ hSvcOpen: false }}), hSvcOpen: !!st.hSvcOpen, hOnlySvc: hS !== 'all', hSvcName: HSV.find((x) => x[0] === hS)[1], hClear: () => hFresh({{ hSvc: 'all' }}),
      hSvcBtn: 'width: 44px; height: 44px; border: none; border-radius: 22px; padding: 0; display: flex; align-items: center; justify-content: center; cursor: pointer; ' + (hS === 'all' ? 'background: transparent; color: #111827' : 'background: #E6EEFC; color: #0B57D0'),
      hSvcList: HSV.map(([k, name]) => ({{ ...hIco(k), name, on: k === hS, pick: () => hFresh({{ hSvc: k }}),
        style: 'display: flex; align-items: center; gap: 14px; min-height: 62px; padding: 0 10px 0 8px; border: none; border-radius: 16px; font-family: inherit; font-size: 16px; text-align: left; cursor: pointer; ' + (k === hS ? 'background: #E6EEFC; color: #0B57D0; font-weight: 900' : 'background: transparent; color: #111827; font-weight: 700') }})),
      hBack: () => set({{ hId: null }}), hNoop: () => {{}}, hDetail: !!hd,
      hRepeat: () => set({{ ...(hEnv ? jumps.e_route : jumps.route), dest: hd.to, hId: null }}), hReturn: () => set({{ ...(hEnv ? jumps.e_route : jumps.route), dest: hd.from, hId: null }}),
      hd: hd ? {{ ...hd, status: hd.st || 'Completado', done: hdOk, notDone: !hdOk, cancelled: hdNo, hasDrv: !!hd.drv, icon: hdOk ? 'check' : hdNo ? 'close' : 'schedule',
        photo: !!(hEnv && hdOk), photoAt: hd.when.split(' ').pop(),
        tMap: hEnv ? 'Mapa del envío' : 'Mapa del viaje', tDet: hEnv ? 'Detalles del envío' : 'Detalles del viaje', tCode: hEnv ? 'Código de envío' : 'Código de viaje', tRep: hEnv ? 'Repetir envío' : 'Repetir viaje',
        head: 'display: flex; align-items: center; padding: 17px; border-radius: 20px; background: rgba(' + hCol + ',0.09)',
        circle: 'width: 40px; height: 40px; border-radius: 20px; flex: none; display: flex; align-items: center; justify-content: center; color: rgb(' + hCol + '); background: rgba(' + hCol + ',0.14)',
        stStyle: 'font-size: 17px; font-weight: 900; color: rgb(' + hCol + ')' }} : {{}},
    }});
    // Datos del paquete
    // El remitente sale con el nombre y teléfono de la cuenta; se puede borrar o cambiar.
    const pkgAcc = st.pr || {{ name: 'Juan Soto', dial: '+56', phone: '912345678' }};
    const pkgMine = {{ pkgFN: pkgAcc.name, pkgFP: pkgAcc.dial + pkgAcc.phone }};
    const pkgV = (k) => (st[k] === undefined ? pkgMine[k] : st[k]) || '';
    const pkgR = [!!pkgV('pkgFN').trim() && !!pkgV('pkgFP').trim(), !!pkgV('pkgTN').trim() && !!pkgV('pkgTP').trim(), !!pkgV('pkgD').trim() || (st.pkgN || 0) > 0];
    const pkgS = [pkgR[0] ? pkgV('pkgFN') : 'Completar contacto de recogida', pkgR[1] ? pkgV('pkgTN') : 'Completar contacto de entrega', pkgR[2] ? 'Información guardada' : 'Agregar solo si es necesario'];
    const pkgOp = st.pkgO === undefined ? (pkgR[0] ? 1 : 0) : st.pkgO;
    for (const n of [0, 1, 2]) {{ const o = pkgOp === n; v['pkgT' + n] = () => set({{ pkgO: o ? -1 : n }}); v['pkgX' + n] = o ? 'true' : 'false'; v['pkgO' + n] = o; v['pkgH' + n] = !o; v['pkgS' + n] = pkgS[n]; v['pkgA' + n] = o ? 'expand_less' : 'expand_more'; v['pkgC' + n] = pkgR[n] ? 'check_circle' : 'radio_button_unchecked'; v['pkgI' + n] = 'font-size: 19px; color: ' + (pkgR[n] ? '#16A34A' : '{BLUE}'); }}
    for (const k of ['FN', 'FP', 'TN', 'TP', 'D']) {{ v['pkg' + k] = pkgV('pkg' + k); v['pkgSet' + k] = (e) => set({{ ['pkg' + k]: e.target.value, pkgE: false }}); }}
    Object.assign(v, {{
      isRideMode: !delivery, isParcel: delivery, isParcelForm: st.screen === 'parcel', pkgN: String(st.pkgN || 0), pkgPhoto: () => set({{ pkgN: Math.min(4, (st.pkgN || 0) + 1) }}), pkgErr: !!st.pkgE,
      pkgBack: () => set({{ screen: 'route' }}), pkgFill: () => set({{ pkgFN: 'Ana Soto', pkgFP: '+56 9 1234 5678', pkgTN: 'Luis Vera', pkgTP: '+56 9 8765 4321', pkgD: 'Caja pequeña con documentos', pkgN: 1, pkgO: -1, pkgE: false }}),
      pkgNext: () => set(pkgR[0] && pkgR[1] ? {{ screen: 'pickup', pk: null, pcam: null, pLimit: false, back: null }} : {{ pkgE: true, pkgO: pkgR[0] ? 1 : 0 }}),
      tx0: delivery ? 'Confirma el punto de recogida' : 'Confirma el punto de partida',
      tx1: delivery ? 'El repartidor recoge el paquete en la calle' : 'El conductor te espera en la calle',
      tx2: delivery ? 'Solicitar envío' : 'Confirma el inicio de viaje',
      tx3: delivery ? '10 repartidores están cerca' : '10 conductores están cerca',
      tx4: delivery ? 'Elige a tu repartidor · todos verificados' : 'Elige a tu conductor · todos verificados',
      tx5: delivery ? 'Cancelar envío' : 'Cancelar viaje',
      tx6: delivery ? 'Gracias por enviar con Express' : 'Gracias por viajar con Express',
      tx7: delivery ? 'Total del envío' : 'Total del viaje',
      tx8: delivery ? 'Califica al repartidor' : '¿Cómo estuvo tu viaje?',
      tx9: delivery ? 'Envío programado' : 'Viaje programado',
      tx10: delivery ? 'Los repartidores recibirán tu envío 10 minutos antes de la hora programada.' : 'Los conductores recibirán tu viaje 10 minutos antes de la hora programada.',
      tx11: delivery ? 'Cancelar envío programado' : 'Cancelar viaje programado',
    }});
    // Restaurante y Súper, cada uno con su pantalla (datos de ejemplo): [servicio, nombre, nota, demora, envío, promo, plus, categorías]
    const MKM = [
      ['restaurants', 'Sabores del Puerto', '4.8', [20, 35], 1500, true, true, ['Comida casera']],
      ['markets', 'Súper Central', '4.7', [30, 45], 2000, true, false, ['Abarrotes', 'Lácteos', 'Frutas y verduras', 'Bebidas', 'Carnes', 'Limpieza']],
      ['restaurants', 'Pizzería Don Luis', '4.6', [25, 40], 1500, false, true, ['Pizza']],
      ['restaurants', 'Pollos El Norte', '4.5', [20, 30], 0, false, false, ['Hamburguesas', 'Pollo']],
      ['restaurants', 'Sushi Cavancha', '4.9', [30, 45], 2000, true, true, ['Sushi']],
      ['restaurants', 'Dulce Norte', '4.7', [15, 25], 1000, false, false, ['Postres']],
      ['markets', 'Frutería La Vega', '4.8', [20, 35], 1500, true, false, ['Frutas y verduras']],
      ['markets', 'Minimarket Prat', '4.5', [15, 25], 1000, false, true, ['Panadería', 'Abarrotes']],
    ];
    const MKP = [
      ['restaurants', 'Almuerzo del día', 'Sabores del Puerto', 5900, 4900, 'Comida casera'],
      ['markets', 'Leche entera 1 L', 'Súper Central', 1190, 990, 'Lácteos'],
      ['restaurants', 'Pizza familiar', 'Pizzería Don Luis', 9900, 0, 'Pizza'],
      ['markets', 'Plátanos 1 kg', 'Súper Central', 1390, 0, 'Frutas y verduras'],
      ['restaurants', 'Hamburguesa con papas', 'Pollos El Norte', 4500, 0, 'Hamburguesas'],
    ];
    const MKC = [...['Pizza', 'Hamburguesas', 'Sushi', 'Pollo', 'Comida casera', 'Postres'].map((c) => ['restaurants', c]), ...['Frutas y verduras', 'Lácteos', 'Abarrotes', 'Carnes', 'Panadería', 'Bebidas', 'Limpieza'].map((c) => ['markets', c])];
    const mkV = st.mkSvc || 'restaurants';
    const mkIn = (k) => mkV === k;
    const mkOpen = (name) => () => set(oGo(name));
    const mkProd = (name) => () => oOpenP(OP.find((p) => p.name === name).id)();
    const mkSorts = ['Recomendados', 'Mejor calificados', 'Más rápido', 'Menor costo de envío'], mkEtas = [0, 20, 30, 45, 60];
    const mkSo = st.mkSort || 0, mkE = st.mkEta || 0, mkN = (st.mkQ || '').trim().toLowerCase();
    const mkList = MKM.filter((m) => mkIn(m[0]) && (!st.mkCat || m[7].includes(st.mkCat)) && (!st.mkD || m[5]) && (!st.mkP || m[6]) && (!mkE || m[3][0] <= mkE));
    if (mkSo) mkList.sort((a, b) => mkSo === 1 ? b[2] - a[2] : mkSo === 2 ? a[3][0] - b[3][0] : a[4] - b[4]);
    const mkNames = mkList.map((m) => m[1]);
    const mkPr = MKP.filter((x) => mkNames.includes(x[2]) && (!st.mkCat || x[5] === st.mkCat) && (!st.mkD || x[4]));
    const mkHits = mkN ? [...MKM.filter((m) => mkIn(m[0]) && m[1].toLowerCase().includes(mkN)).map((m) => ({{ icon: 'storefront', name: m[1], sub: 'Local', open: mkOpen(m[1]) }})), ...MKP.filter((x) => mkIn(x[0]) && (x[1] + ' ' + x[2]).toLowerCase().includes(mkN)).map((x) => ({{ icon: x[0] === 'markets' ? 'local_grocery_store' : 'fastfood', name: x[1], sub: x[2], open: mkProd(x[1]) }}))] : [];
    const mkCh = (on) => 'flex: none; min-height: 40px; padding: 0 14px; border-radius: 10px; font-family: inherit; font-size: 13px; font-weight: 700; display: flex; align-items: center; gap: 6px; cursor: pointer; white-space: nowrap; border: 1px solid ' + (on ? '#A9C2F0' : '#D1D5DB') + '; background: ' + (on ? '#E6EEFC' : '#FFFFFF') + '; color: ' + (on ? '{BLUE}' : '#111827');
    const mkTg = (on) => 'width: 44px; height: 34px; border: none; border-radius: 12px; padding: 0; display: flex; align-items: center; justify-content: center; cursor: pointer; background: ' + (on ? '{BLUE}' : 'transparent') + '; color: ' + (on ? '#FFFFFF' : '#4B5563');
    const mkWord = mkV === 'markets' ? 'Súper' : 'Restaurante';
    Object.assign(v, {{
      mkTitle: mkWord, mkHint: 'Buscar en ' + mkWord, mkQ: st.mkQ || '', mkType: (e) => set({{ mkQ: e.target.value }}),
      mkBack: () => set({{ screen: 'home' }}),
      mkSearching: !!mkN, mkHits, mkNoHits: !!mkN && !mkHits.length,
      mkBanners: [['restaurants', 'Pide lo que se te antoja'], ['markets', 'Ofertas de la semana']].filter((b) => mkIn(b[0])).map((b) => ({{ title: b[1] }})),
      mkCats: MKC.filter((c) => mkIn(c[0])).map((c) => {{ const on = st.mkCat === c[1]; return {{ name: c[1], ini: c[1][0], on: on ? 'true' : 'false', pick: () => set({{ mkCat: on ? '' : c[1] }}),
        ring: 'width: 62px; height: 62px; box-sizing: border-box; border-radius: 31px; background: #E6EEFC; color: {BLUE}; font-size: 24px; font-weight: 900; display: flex; align-items: center; justify-content: center; border: 2.5px solid ' + (on ? '{BLUE}' : 'transparent'),
        txt: 'font-size: 11.5px; line-height: 1.1; text-align: center; font-weight: ' + (on ? '900' : '700') + '; color: ' + (on ? '{BLUE}' : '#111827') }}; }}),
      mkSortSt: mkCh(mkSo > 0), mkSortName: mkSo ? ['', 'Mejor calificados', 'Más rápido', 'Menor envío'][mkSo] : 'Ordenar', mkEtaSt: mkCh(mkE > 0), mkEtaName: mkE ? '≤ ' + mkE + ' min' : 'Tiempo',
      mkDealsSt: mkCh(!!st.mkD), mkPlusSt: mkCh(!!st.mkP), mkDeals: () => set({{ mkD: !st.mkD }}), mkPlus: () => set({{ mkP: !st.mkP }}),
      mkOpenSort: () => set({{ mkSh: 'sort' }}), mkOpenEta: () => set({{ mkSh: 'eta' }}), mkSheet: !!st.mkSh, mkSheetTitle: st.mkSh === 'eta' ? 'Tiempo' : 'Ordenar', mkClose: () => set({{ mkSh: '' }}), mkStop: (e) => e.stopPropagation(),
      mkOpts: st.mkSh === 'eta' ? mkEtas.map((n) => ({{ name: n ? 'Hasta ' + n + ' min' : 'Cualquier tiempo', on: n === mkE, pick: () => set({{ mkEta: n, mkSh: '' }}) }})) : mkSorts.map((name, n) => ({{ name, on: n === mkSo, pick: () => set({{ mkSort: n, mkSh: '' }}) }})),
      mkHasProds: mkPr.length > 0, mkProds: mkPr.map((x) => ({{ food: x[0] !== 'markets', sup: x[0] === 'markets', name: x[1], shop: x[2], price: money(x[4] || x[3]), old: x[4] ? money(x[3]) : '', off: x[4] ? Math.round((1 - x[4] / x[3]) * 100) + '% DCTO' : '', open: mkProd(x[1]) }})),
      mkCount: mkList.length + (mkList.length === 1 ? ' disponible' : ' disponibles'), mkNone: !mkList.length, mkBig: () => set({{ mkSmall: false }}), mkSmall: () => set({{ mkSmall: true }}), mkBigSt: mkTg(!st.mkSmall), mkSmallSt: mkTg(!!st.mkSmall),
      mkShops: mkList.map((m) => ({{ food: m[0] !== 'markets', sup: m[0] === 'markets', name: m[1], rating: m[2], eta: m[3].join('-') + ' min', fee: m[4] ? money(m[4]) : 'Envío según zona', feeLong: m[4] ? 'Envío ' + money(m[4]) : 'Envío según zona', feeIcon: m[4] ? 'delivery_dining' : 'local_shipping', promo: m[5], plus: m[6], tags: m[5] || m[6], big: !st.mkSmall, small: !!st.mkSmall, open: mkOpen(m[1]) }})),
    }});
{pedidos.JS}{soporte.JS}{lugares.JS}{beneficios.JS}{portada.JS}{inicio4.JS}{perfil.JS}{pagos.JS}{cuenta.JS}{registro.JS}{vehdoc.JS}{cerca.JS}{arranque.JS}{esqueletos.JS}{en_curso.JS}{precio.JS}{sin_destino.JS}    // Billetera (datos de ejemplo): [tipo que muestra la app, referencia, monto]
    const wS = st.wlSim || 0;
    const WM = [[], [['Ajuste de billetera', 'Ajuste administrativo: deuda pendiente', -2000]]];
    const WR = wS === 1 ? WM[0] : wS === 2 ? WM[1] : [
      ['Pago de servicio', 'Pago de servicio Express', -2500],
      ['Pago de servicio', 'Pago de servicio Express', -3000],
      ['Ajuste de billetera', 'Ajuste administrativo: pago de taxi', 1500],
      ['Recarga', 'Recarga pasarela:3f9c1a52-7b0e-4d61-9a2f-58c1e07db64a', 8500],
    ];
    const wBal = WR.reduce((n, r) => n + r[2], 0);
    Object.assign(v, {{
      wlBal: money(wBal), wlBalText: wBal < 0 ? 'Saldo por regularizar' : 'Saldo disponible',
      wlError: wS === 3, wlOk: wS !== 3, wlDebt: wS === 2, wlEmpty: WR.length === 0,
      wlSim: () => set({{ wlSim: (wS + 1) % 4 }}), wlSimLabel: ['Simular: normal ›', 'Simular: vacía ›', 'Simular: con deudas ›', 'Simular: error ›'][wS], wlRetry: () => set({{ wlSim: 0 }}),
      wlRows: WR.map((r) => {{ const c = r[2] >= 0 ? '22,163,74' : '217,45,32'; return {{ label: r[0], sub: r[1], icon: r[2] >= 0 ? 'add' : 'remove', amount: (r[2] >= 0 ? '+' : '-') + money(Math.abs(r[2])),
        circle: 'width: 40px; height: 40px; border-radius: 20px; flex: none; display: flex; align-items: center; justify-content: center; color: rgb(' + c + '); background: rgba(' + c + ',0.10)', amt: 'flex: none; font-size: 14px; font-weight: 900; color: rgb(' + c + ')' }}; }}),
      
    }});
    const callPeer = DRV.name;
{llamada.JS}    for (const k of Object.keys(jumps)) jumps[k] = {{ call: null, tripStart: false, termsAsk: false, ...jumps[k] }};
    // la llamada sale encima de la pantalla del viaje en camino
    for (const k of Object.keys(callJumps)) jumps[k] = {{ ...jumps.assigned, ...callJumps[k] }};
    if (callCur) current = callCur;
{lejos.JS_P}    for (const k of Object.keys(jumps)) {{
      const on = current === k;
      v['jump_' + k] = k === 'open' ? () => {{ this.setState(jumps.home); lnPlay(st.lnPick || 2); }} : () => set(jumps[k]);
      v['stepStyle_' + k] = 'min-height: 34px; border: none; border-radius: 10px; text-align: left; padding: 0 12px; font-size: 14px; cursor: pointer; font-weight: ' + (on ? '800' : '500') + '; color: ' + (on ? '{BLUE}' : '#111827') + '; background: ' + (on ? '#E6EEFC' : 'transparent');
    }}
    return v;
  }}
}}
</script>
</body>
</html>
'''
open(os.path.join(root,'Prototipo.dc.html'),'w').write(html)
# canvas.json lo guarda la página del lienzo; solo se toca si falta el tablero.
c=json.load(open(os.path.join(root,'canvas.json')))
if 'Prototipo.dc.html' not in c['boards']:
    c['boards']['Prototipo.dc.html']={'x':0,'y':2440,'w':920,'h':900,'title':'Prototipo interactivo · modelo E','is_interactive':True}
    c['order'].append('Prototipo.dc.html')
    c['notes']['proto']={'x':0,'y':2210,'text':'Prototipo del modelo E','kind':'title1','maxW':920}
    json.dump(c,open(os.path.join(root,'canvas.json'),'w'),ensure_ascii=False,indent=2)
print('ok', len(html))
