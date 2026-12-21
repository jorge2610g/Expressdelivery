import json, os
root=os.path.join(os.path.dirname(os.path.abspath(__file__)),'..','proyecto')
BLUE='#0B57D0'
def moto(x,y,r):
    return f'<svg aria-hidden="true" width="26" height="26" viewBox="0 0 24 24" style="position:absolute;left:{x}px;top:{y}px;transform:rotate({r}deg)"><circle cx="6" cy="16" r="3.2" fill="none" stroke="#1E3A8A" stroke-width="2"></circle><circle cx="18" cy="16" r="3.2" fill="none" stroke="#1E3A8A" stroke-width="2"></circle><path d="M6 16l5-6h4l3 6M11 10l-2-3h-2" fill="none" stroke="{BLUE}" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"></path></svg>'
MAP = f'''<div aria-hidden="true" style="position:absolute;inset:0;background:#ECEEF1;overflow:hidden">
<div style="position:absolute;left:-120px;top:420px;width:240px;height:520px;border-radius:50%;background:#CFE3F5"></div>
<div style="position:absolute;left:-40px;top:150px;width:520px;height:14px;background:#FFFFFF;transform:rotate(-10deg)"></div>
<div style="position:absolute;left:-40px;top:330px;width:520px;height:12px;background:#FFFFFF;transform:rotate(-6deg)"></div>
<div style="position:absolute;left:-40px;top:520px;width:520px;height:16px;background:#FFFFFF;transform:rotate(4deg)"></div>
<div style="position:absolute;left:150px;top:-20px;width:12px;height:900px;background:#FFFFFF;transform:rotate(7deg)"></div>
<div style="position:absolute;left:250px;top:-20px;width:10px;height:900px;background:#FFFFFF;transform:rotate(-12deg)"></div>
<div style="position:absolute;left:320px;top:-20px;width:14px;height:900px;background:#F6D58E;transform:rotate(14deg)"></div>
{moto(90,120,20)}{moto(190,150,-30)}{moto(70,260,60)}{moto(120,360,15)}{moto(250,420,-50)}{moto(290,230,30)}
<div style="position:absolute;left:184px;top:290px;width:20px;height:20px;border-radius:50%;box-sizing:border-box;background:{BLUE};border:3px solid #FFFFFF;box-shadow:0 0 0 8px rgba(11,87,208,0.18)"></div>
</div>'''
ICON = {
 'menu':'<path d="M4 7h16M4 12h16M4 17h16"></path>',
 'user':'<circle cx="12" cy="8" r="4"></circle><path d="M4 21c1.5-4 4.5-6 8-6s6.5 2 8 6"></path>',
 'loc':'<circle cx="12" cy="12" r="7"></circle><circle cx="12" cy="12" r="2.5"></circle><path d="M12 2v3M12 19v3M2 12h3M19 12h3"></path>',
 'search':'<circle cx="11" cy="11" r="7"></circle><path d="M20 20l-4-4"></path>',
 'home':'<path d="M3 11l9-7 9 7v9a1 1 0 0 1-1 1h-5v-6h-6v6H4a1 1 0 0 1-1-1z"></path>',
 'work':'<rect x="3" y="7" width="18" height="13" rx="2"></rect><path d="M9 7V5h6v2"></path>',
 'gift':'<rect x="3" y="9" width="18" height="12" rx="2"></rect><path d="M3 13h18M12 9v12M12 9c-2-4-6-4-6-1s6 1 6 1zm0 0c2-4 6-4 6-1s-6 1-6 1z"></path>',
 'clock':'<circle cx="12" cy="12" r="9"></circle><path d="M12 7v5l3 2"></path>',
 'chev':'<path d="M9 6l6 6-6 6"></path>',
 'star':'<path d="M12 3l2.7 5.6 6.1.9-4.4 4.3 1 6.1L12 17l-5.4 2.9 1-6.1-4.4-4.3 6.1-.9z"></path>',
}
def ic(name,size=22,color='#111827',w=2):
    return f'<svg aria-hidden="true" width="{size}" height="{size}" viewBox="0 0 24 24" fill="none" stroke="{color}" stroke-width="{w}" stroke-linecap="round" stroke-linejoin="round" style="flex:none">{ICON[name]}</svg>'
def circbtn(name,label,pos):
    return f'<button type="button" aria-label="{label}" style="position:absolute;{pos};width:52px;height:52px;border-radius:26px;border:none;background:#FFFFFF;box-shadow:0 4px 12px rgba(17,24,39,0.16);display:flex;align-items:center;justify-content:center;cursor:pointer">{ic(name)}</button>'
TABS=[('Viajes','M5 17h14l-1.5-6a2 2 0 0 0-2-1.5h-7a2 2 0 0 0-2 1.5zM7 17v2M17 17v2'),('Restaurante','M7 3v8M5 3v5a2 2 0 0 0 4 0V3M7 11v10M17 3c-2 1-3 4-3 7h3v11'),('Envíos','M3 7l9-4 9 4v10l-9 4-9-4zM3 7l9 4 9-4M12 11v10'),('Supermercado','M3 4h2l2.4 11h10.8L21 7H6')]
def bar(style='flat'):
    items=''
    for i,(l,d) in enumerate(TABS):
        on=i==0; c=BLUE if on else '#4B5563'
        bg=('#E6EEFC' if on else 'transparent')
        items+=f'<button type="button" style="flex:1;min-width:0;min-height:56px;border:none;border-radius:28px;background:{bg};display:flex;flex-direction:column;align-items:center;justify-content:center;gap:2px;cursor:pointer"><svg aria-hidden="true" width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="{c}" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="{d}"></path></svg><span style="font-size:11px;font-weight:{800 if on else 600};color:{c};white-space:nowrap;overflow:hidden;text-overflow:ellipsis;max-width:100%">{l}</span></button>'
    if style=='float':
        return f'<nav aria-label="Barra inferior" style="position:absolute;left:12px;right:12px;bottom:12px;background:#FFFFFF;border-radius:32px;box-shadow:0 6px 20px rgba(17,24,39,0.14);padding:6px;display:flex;gap:4px">{items}</nav>'
    return f'<nav aria-label="Barra inferior" style="position:absolute;left:0;right:0;bottom:0;background:#FFFFFF;border-top:1px solid #E5E7EB;padding:6px 6px 14px;display:flex;gap:4px">{items}</nav>'
def page(title, body):
    return f'''<!doctype html>
<html lang="es">
<head>
<meta charset="utf-8">
<title>{title}</title>
<script src="./support.js"></script>
</head>
<body>
<x-dc>
<helmet>
<link rel="preconnect" href="https://fonts.googleapis.com">
<link href="https://fonts.googleapis.com/css2?family=Inter:wght@400;500;600;700;800&display=swap" rel="stylesheet">
<style>
body{{margin:0}}
button{{font-family:inherit}}
a{{color:{BLUE}}}a:hover{{color:#083f99}}
</style>
</helmet>
<div style="width:390px;height:844px;position:relative;overflow:hidden;font-family:Inter, system-ui, sans-serif;color:#111827;background:#ECEEF1">
{MAP}
{body}
</div>
</x-dc>
<script type="text/x-dc" data-dc-script data-props='{{"$preview":{{"width":390,"height":844}}}}'>
class Component extends DCLogic {{
  renderVals() {{ return {{}}; }}
}}
</script>
</body>
</html>
'''
def saved_card(icon,name,addr):
    return f'<button type="button" style="flex:1;min-width:0;min-height:64px;border:1px solid #E5E7EB;border-radius:14px;background:#FFFFFF;display:flex;align-items:center;gap:10px;padding:10px 12px;cursor:pointer;text-align:left"><span style="width:36px;height:36px;border-radius:10px;background:#F1F3F6;display:flex;align-items:center;justify-content:center;flex:none">{ic(icon,18)}</span><span style="display:flex;flex-direction:column;min-width:0"><span style="font-size:14px;font-weight:700">{name}</span><span style="font-size:12px;color:#4B5563;white-space:nowrap;overflow:hidden;text-overflow:ellipsis">{addr}</span></span></button>'
def row(icon,name,addr,bg='#F1F3F6'):
    return f'<button type="button" style="min-height:56px;border:none;border-bottom:1px solid #F0F1F3;background:transparent;display:flex;align-items:center;gap:14px;padding:6px 2px;cursor:pointer;text-align:left;width:100%"><span style="width:38px;height:38px;flex:none;border-radius:19px;background:{bg};display:flex;align-items:center;justify-content:center">{ic(icon,18)}</span><span style="display:flex;flex-direction:column;gap:2px;min-width:0;flex:1"><span style="font-size:15px;font-weight:600">{name}</span><span style="font-size:13px;color:#4B5563;white-space:nowrap;overflow:hidden;text-overflow:ellipsis">{addr}</span></span>{ic("chev",18,"#9CA3AF")}</button>'
TOP = circbtn('menu','Menú','left:16px;top:20px') + circbtn('user','Perfil','right:16px;top:20px')
SHEET = 'position:absolute;left:0;right:0;background:#FFFFFF;border-radius:28px 28px 0 0;box-shadow:0 -6px 24px rgba(17,24,39,0.12);'
HANDLE = '<div style="width:44px;height:5px;border-radius:3px;background:#D1D5DB;align-self:center"></div>'
CASA=('home','Casa','Bolívar 471, Iquique'); TRAB=('work','Trabajo','Av. Arturo Prat 1050, Iquique')

# A: Compacta
A = TOP + circbtn('loc','Mi ubicación','right:16px;top:380px') + f'''
<div style="{SHEET}bottom:76px;padding:10px 18px 16px;display:flex;flex-direction:column;gap:12px">
{HANDLE}
<button type="button" style="min-height:58px;border:none;border-radius:29px;background:#F1F3F6;display:flex;align-items:center;gap:12px;padding:0 8px 0 18px;cursor:pointer;text-align:left">{ic("search",22)}<span style="flex:1;font-size:18px;font-weight:700">¿A dónde vas?</span><span style="min-height:42px;padding:0 14px;border-radius:21px;background:#FFFFFF;display:flex;align-items:center;gap:6px;font-size:13px;font-weight:700">{ic("clock",16)}Ahora</span></button>
<div style="display:flex;gap:10px">{saved_card(*CASA)}{saved_card(*TRAB)}</div>
<button type="button" style="min-height:48px;border:none;border-radius:12px;background:#ECFDF3;display:flex;align-items:center;gap:10px;padding:0 14px;cursor:pointer;text-align:left">{ic("gift",20,"#047857")}<span style="flex:1;font-size:14px;font-weight:700;color:#065F46">Tienes un viaje gratis</span><span style="font-size:13px;font-weight:700;color:#047857">Usar</span></button>
</div>''' + bar()

# B: Tarjeta flotante sobre el mapa, barra flotante
B = TOP + f'''
<div style="position:absolute;left:12px;right:12px;bottom:92px;background:#FFFFFF;border-radius:24px;box-shadow:0 8px 28px rgba(17,24,39,0.16);padding:16px;display:flex;flex-direction:column;gap:12px">
<p style="margin:0;font-size:13px;font-weight:600;color:#4B5563">Buenas tardes</p>
<button type="button" style="min-height:56px;border:2px solid #111827;border-radius:14px;background:#FFFFFF;display:flex;align-items:center;gap:12px;padding:0 14px;cursor:pointer;text-align:left">{ic("search",22)}<span style="flex:1;font-size:18px;font-weight:700">¿A dónde vas?</span></button>
<div style="display:flex;gap:8px;flex-wrap:wrap">
<button type="button" style="min-height:44px;padding:0 14px;border-radius:22px;border:1px solid #E5E7EB;background:#FFFFFF;display:flex;align-items:center;gap:8px;font-size:14px;font-weight:600;cursor:pointer">{ic("home",18)}Casa</button>
<button type="button" style="min-height:44px;padding:0 14px;border-radius:22px;border:1px solid #E5E7EB;background:#FFFFFF;display:flex;align-items:center;gap:8px;font-size:14px;font-weight:600;cursor:pointer">{ic("work",18)}Trabajo</button>
<button type="button" style="min-height:44px;padding:0 14px;border-radius:22px;border:1px solid #E5E7EB;background:#FFFFFF;display:flex;align-items:center;gap:8px;font-size:14px;font-weight:600;cursor:pointer">{ic("star",18)}Guardados</button>
</div>
</div>
<button type="button" style="position:absolute;left:12px;top:84px;min-height:44px;padding:0 14px 0 10px;border-radius:22px;border:none;background:#FFFFFF;box-shadow:0 4px 12px rgba(17,24,39,0.14);display:flex;align-items:center;gap:8px;font-size:13px;font-weight:700;color:#065F46;cursor:pointer">{ic("gift",18,"#047857")}Viaje gratis disponible</button>
''' + circbtn('loc','Mi ubicación','right:16px;top:400px') + bar('float')

# C: Lista (recientes y guardados en filas)
C = TOP + circbtn('loc','Mi ubicación','right:16px;top:250px') + f'''
<div style="{SHEET}top:316px;bottom:76px;padding:10px 18px 0;display:flex;flex-direction:column;gap:12px">
{HANDLE}
<p style="margin:0;font-size:24px;font-weight:800">¿A dónde vas?</p>
<button type="button" style="min-height:54px;border:1px solid #D1D5DB;border-radius:12px;background:#FFFFFF;display:flex;align-items:center;gap:12px;padding:0 14px;cursor:pointer;text-align:left;font-size:16px;color:#4B5563">{ic("search",20)}<span style="flex:1">Busca una dirección o lugar</span></button>
<div style="display:flex;flex-direction:column">
{row(*CASA)}{row(*TRAB)}{row('clock','Mall Zofri','Recinto Amurallado, Zona Franca')}
</div>
<div style="border-radius:14px;background:#F5F7FA;padding:12px 14px;display:flex;flex-direction:column;gap:8px">
<div style="display:flex;align-items:center;gap:10px">{ic("gift",20,"#047857")}<span style="flex:1;font-size:14px;font-weight:700">Tienes un viaje gratis</span><span style="font-size:12px;font-weight:700;color:#047857">Listo para usar</span></div>
<div style="height:6px;border-radius:3px;background:#D1FAE5"><div style="height:6px;width:100%;border-radius:3px;background:#10B981"></div></div>
</div>
</div>''' + bar()

# D: Mapa al máximo, buscador arriba
D = f'''
<div style="position:absolute;left:12px;right:12px;top:16px;display:flex;gap:10px;align-items:center">
<button type="button" aria-label="Menú" style="width:52px;height:52px;flex:none;border-radius:26px;border:none;background:#FFFFFF;box-shadow:0 4px 12px rgba(17,24,39,0.16);display:flex;align-items:center;justify-content:center;cursor:pointer">{ic("menu")}</button>
<button type="button" style="flex:1;min-width:0;min-height:52px;border:none;border-radius:26px;background:#FFFFFF;box-shadow:0 4px 12px rgba(17,24,39,0.16);display:flex;align-items:center;gap:10px;padding:0 16px;cursor:pointer;text-align:left">{ic("search",20)}<span style="font-size:17px;font-weight:700">¿A dónde vas?</span></button>
<button type="button" aria-label="Perfil" style="width:52px;height:52px;flex:none;border-radius:26px;border:none;background:#FFFFFF;box-shadow:0 4px 12px rgba(17,24,39,0.16);display:flex;align-items:center;justify-content:center;cursor:pointer">{ic("user")}</button>
</div>
''' + circbtn('loc','Mi ubicación','right:16px;top:560px') + f'''
<div style="{SHEET}bottom:76px;padding:10px 16px 14px;display:flex;flex-direction:column;gap:12px">
{HANDLE}
<div style="display:flex;gap:10px">{saved_card(*CASA)}{saved_card(*TRAB)}</div>
<button type="button" style="min-height:52px;border:none;border-radius:14px;background:{BLUE};display:flex;align-items:center;gap:10px;padding:0 16px;cursor:pointer;text-align:left">{ic("gift",20,"#FFFFFF")}<span style="flex:1;font-size:15px;font-weight:700;color:#FFFFFF">Tu próximo viaje es gratis</span>{ic("chev",18,"#FFFFFF")}</button>
</div>''' + bar()

files={'Inicio-A.dc.html':('Inicio A · Compacta',A),'Inicio-B.dc.html':('Inicio B · Tarjeta flotante',B),'Inicio-C.dc.html':('Inicio C · Lista',C),'Inicio-D.dc.html':('Inicio D · Mapa al máximo',D)}
for f,(t,b) in files.items():
    open(os.path.join(root,f),'w').write(page(t,b))
c=json.load(open(os.path.join(root,'canvas.json')))
x=0
for f,(t,b) in files.items():
    c['boards'][f]={'x':x,'y':1250,'w':390,'h':844,'title':t}
    if f not in c['order']: c['order'].append(f)
    x+=470
c['notes']['inicio']={'x':0,'y':1020,'text':'Modelos para la pantalla de inicio','kind':'title1','maxW':1800}
json.dump(c,open(os.path.join(root,'canvas.json'),'w'),ensure_ascii=False,indent=2,sort_keys=True)
print('ok')

# E: Estilo Uber (inicio blanco, sin mapa de fondo)
def tile(label, d, big=False):
    w = 'grid-column: span 2;' if big else ''
    return f'<button type="button" style="{w}min-height:84px;border:none;border-radius:16px;background:#F1F3F6;display:flex;flex-direction:column;align-items:flex-start;justify-content:space-between;padding:12px;cursor:pointer;text-align:left"><svg aria-hidden="true" width="30" height="30" viewBox="0 0 24 24" fill="none" stroke="{BLUE}" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="{d}"></path></svg><span style="font-size:13px;font-weight:700;color:#111827">{label}</span></button>'
E_BODY = f'''
<div style="position:absolute;inset:0;background:#FFFFFF;display:flex;flex-direction:column;overflow:hidden">
<div style="padding:22px 18px 0;display:flex;align-items:center;justify-content:space-between">
<p style="margin:0;font-size:26px;font-weight:800;letter-spacing:-0.02em">Express</p>
</div>
<div style="padding:16px 18px 0;display:flex;flex-direction:column;gap:6px">
<button type="button" style="min-height:58px;border:none;border-radius:29px;background:#F1F3F6;display:flex;align-items:center;gap:12px;padding:0 8px 0 18px;cursor:pointer;text-align:left">{ic("search",22)}<span style="flex:1;font-size:18px;font-weight:700">¿A dónde vas?</span><span style="min-height:42px;padding:0 14px;border-radius:21px;background:#FFFFFF;display:flex;align-items:center;gap:6px;font-size:13px;font-weight:700">{ic("clock",16)}Ahora</span></button>
<div style="display:flex;flex-direction:column">{row('home','Casa','Bolívar 471, Iquique')}{row('work','Trabajo','Av. Arturo Prat 1050, Iquique')}{row('clock','Mall Zofri','Recinto Amurallado, Zona Franca')}</div>
</div>
<div style="padding:14px 18px 0;display:flex;flex-direction:column;gap:10px">
<div style="display:flex;align-items:baseline;justify-content:space-between"><p style="margin:0;font-size:18px;font-weight:800">Servicios</p><span style="font-size:13px;font-weight:700;color:{BLUE}">Ver todos</span></div>
<div style="display:grid;grid-template-columns:repeat(4, minmax(0, 1fr));gap:8px">
{tile('Viajes', TABS[0][1])}{tile('Restaurante', TABS[1][1])}{tile('Envíos', TABS[2][1])}{tile('Súper', TABS[3][1])}
</div>
</div>
<div style="padding:14px 18px 0;display:flex;flex-direction:column;gap:10px">
<p style="margin:0;font-size:18px;font-weight:800">Cerca de ti</p>
<div style="position:relative;height:118px;border-radius:16px;overflow:hidden;background:#ECEEF1"><div aria-hidden="true" style="position:absolute;inset:0"><div style="position:absolute;left:-20px;top:40px;width:400px;height:10px;background:#FFFFFF;transform:rotate(-8deg)"></div><div style="position:absolute;left:-20px;top:86px;width:400px;height:8px;background:#FFFFFF;transform:rotate(4deg)"></div><div style="position:absolute;left:120px;top:-20px;width:9px;height:200px;background:#FFFFFF;transform:rotate(10deg)"></div><div style="position:absolute;left:250px;top:-20px;width:11px;height:200px;background:#F6D58E;transform:rotate(-14deg)"></div>{moto(40,14,20)}{moto(170,20,-30)}{moto(220,62,40)}{moto(290,18,10)}{moto(80,70,-60)}<div style="position:absolute;left:150px;top:50px;width:18px;height:18px;border-radius:50%;box-sizing:border-box;background:{BLUE};border:3px solid #FFFFFF;box-shadow:0 0 0 7px rgba(11,87,208,0.18)"></div></div><span style="position:absolute;left:10px;bottom:10px;min-height:32px;padding:0 12px;border-radius:16px;background:#FFFFFF;box-shadow:0 2px 8px rgba(17,24,39,0.16);display:flex;align-items:center;font-size:12px;font-weight:700">6 motos cerca · llegan en 3 min</span></div>
</div>
<div style="padding:14px 18px 0">
<button type="button" style="width:100%;min-height:104px;border:none;border-radius:18px;background:#0B3E91;display:flex;align-items:center;gap:14px;padding:16px;cursor:pointer;text-align:left">
<span style="flex:1;display:flex;flex-direction:column;gap:6px"><span style="font-size:18px;font-weight:800;color:#FFFFFF">Tu próximo viaje es gratis</span><span style="font-size:13px;color:#DCE6FA">Se aplica solo al pedir tu viaje</span><span style="align-self:flex-start;margin-top:4px;min-height:32px;padding:0 14px;border-radius:16px;background:#FFFFFF;color:#0B3E91;font-size:13px;font-weight:800;display:flex;align-items:center">Pedir viaje</span></span>
<span style="width:64px;height:64px;border-radius:32px;background:rgba(255,255,255,0.14);display:flex;align-items:center;justify-content:center">{ic("gift",32,"#FFFFFF",1.8)}</span>
</button>
</div>
</div>
'''
ACC=[('Inicio','M3 11l9-7 9 7v9a1 1 0 0 1-1 1h-5v-6h-6v6H4a1 1 0 0 1-1-1z'),('Billetera','M3 6h18v13H3zM3 10h18M16 15h2'),('Historial','M12 3a9 9 0 1 0 0 18 9 9 0 0 0 0-18zM12 7v5l3 2'),('Perfil','M12 4a4 4 0 1 0 0 8 4 4 0 0 0 0-8zM4 21c1.5-4 4.5-6 8-6s6.5 2 8 6')]
def accbar():
    items=''
    for i,(l,d) in enumerate(ACC):
        on=i==0; c=BLUE if on else '#4B5563'
        bg=('#E6EEFC' if on else 'transparent')
        items+=f'<button type="button" style="flex:1;min-width:0;min-height:56px;border:none;border-radius:28px;background:{bg};display:flex;flex-direction:column;align-items:center;justify-content:center;gap:2px;cursor:pointer"><svg aria-hidden="true" width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="{c}" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="{d}"></path></svg><span style="font-size:11px;font-weight:{800 if on else 600};color:{c}">{l}</span></button>'
    return f'<nav aria-label="Barra inferior" style="position:absolute;left:0;right:0;bottom:0;background:#FFFFFF;border-top:1px solid #E5E7EB;padding:6px 6px 14px;display:flex;gap:4px">{items}</nav>'
E_PAGE = page('Inicio E · Estilo Uber', E_BODY + accbar()).replace(MAP, '')
open(os.path.join(root,'Inicio-E.dc.html'),'w').write(E_PAGE)
c=json.load(open(os.path.join(root,'canvas.json')))
c['boards']['Inicio-E.dc.html']={'x':1880,'y':1250,'w':390,'h':844,'title':'Inicio E · Estilo Uber'}
if 'Inicio-E.dc.html' not in c['order']: c['order'].append('Inicio-E.dc.html')
c['notes']['inicio']['maxW']=2270
json.dump(c,open(os.path.join(root,'canvas.json'),'w'),ensure_ascii=False,indent=2,sort_keys=True)
print('E ok')
