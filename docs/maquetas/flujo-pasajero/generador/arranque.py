"""Arranque de la app (6 animaciones para elegir, más la de hoy) y dibujos de las categorías del Inicio.

proto.py inserta CSS, HTML y JS en la maqueta. Aquí las llaves van normales, sin doblar.
Los dibujos salen de ilustraciones/ (modelos 3D propios) y quedan en img/cat_*.webp.
"""
from pedidos import B, I, IF, FOR, BT, SIM, PAGE, bar
from soporte import BODY, LIST, MUT
from cuenta import img

# ---- Categorías del Inicio ----
CATS = ('rperson', 'rmoto', 'rcar', 'delivery', 'restaurants', 'markets')
CSS_IMG = ''.join(f'.cat-{k}{{background-image:url({img("cat_" + k)})}}.nav .cat-{k}{{background-image:url({img("cat_" + k + "_navidad")})}}' for k in CATS)
# Viajes: la persona queda fija y el vehículo cambia según los tipos activos (vm solo moto, vb moto y auto, va solo auto)
CSS_IMG += '''.tri button>span:first-child{height:54px!important}.tri button>span:first-child>span:first-child{height:40px!important;border-radius:17px!important}
.cat-rmoto,.cat-rcar{opacity:0}.vm .cat-rmoto,.va .cat-rcar{opacity:1}.vb .cat-rmoto{opacity:1;animation:lnVeh 6s linear infinite}.vb .cat-rcar{animation:lnVeh 6s -3s linear infinite}
@keyframes lnVeh{0%{opacity:0;transform:translateX(-22px)}8%,42%{opacity:1;transform:none}50%{opacity:0;transform:translateX(18px)}50.1%,100%{opacity:0;transform:translateX(-22px)}}
@media (prefers-reduced-motion:reduce){.vb .cat-rmoto,.vb .cat-rcar{animation:none}}
'''
def pic(k):
    return f'<span class="cat-{k}" style="position:absolute;left:4px;right:4px;top:0;bottom:3px;background-size:contain;background-position:center bottom;background-repeat:no-repeat"></span>'
def tile(key, label):
    return BT('go_' + key, 'min-width:0;border:none;background:transparent;padding:0;display:flex;flex-direction:column;align-items:center;gap:5px;color:#111827',
      f'<span style="position:relative;width:100%;height:84px;display:block"><span style="position:absolute;left:0;right:0;bottom:0;height:62px;border-radius:26px;background:#F1F3F6"></span>{''.join(map(pic, ('rmoto', 'rcar', 'rperson') if key == 'ride' else (key,)))}</span><span style="font-size:15px;font-weight:700">{label}</span>')
def soon(key, label):
    """«Muy pronto» (lo pone el panel): se ve, no se abre."""
    return (f'<div role="img" aria-label="{label}, muy pronto" style="min-width:0;display:flex;flex-direction:column;align-items:center;gap:5px;color:#4B5563">'
      f'<span style="position:relative;width:100%;height:84px;display:block"><span style="position:absolute;inset:0;opacity:0.45"><span style="position:absolute;left:0;right:0;bottom:0;height:62px;border-radius:26px;background:#F1F3F6"></span>{pic(key)}</span>'
      f'<span style="position:absolute;right:4px;top:4px;padding:4px 9px;border-radius:12px;background:#0B57D0;color:#FFFFFF;font-size:11px;font-weight:800">Muy pronto</span></span><span style="font-size:15px;font-weight:700">{label}</span></div>')
XSIM = '<span style="display:flex;gap:6px">' + BT('lnXmas', SIM + 'min-height:30px;padding:0 9px;font-size:11px;', '{{lnXmasLabel}}') + BT('lnVeh', SIM + 'min-height:30px;padding:0 9px;font-size:11px;', '{{lnVehLabel}}') + '</span>'

# ---- Fondo de «Tu próximo viaje es gratis» (lo elige el panel) ----
import math
_LUZ = ('#FBBF24', '#EF4444', '#34D399', '#FFFFFF')
_luces = ''.join(f'<path d="M{x} {y:.1f}v4" stroke="#1E3A6E" stroke-width="2"/><circle class="bnL{n % 2}" cx="{x}" cy="{y + 6.5:.1f}" r="3.4" fill="{_LUZ[n % 4]}"/>' for n, x in enumerate(range(12, 354, 22)) for y in [4 + 7 * abs(math.sin(math.pi * x / 88))])
_nieve = ''.join(f'<circle cx="{226 + (n * 47) % 126}" cy="{24 + (n * 37) % 74}" r="{1 + n % 3 * .7:.1f}" fill="#FFFFFF" opacity="{.35 + n % 3 * .2:.2f}"/>' for n in range(18))
_pino = lambda x, y, k: f'<g transform="translate({x} {y}) scale({k})"><path d="M0 -34L11 -16H5L15 0H-15L-5 -16H-11Z" fill="#14532D"/><path d="M0 -34L5 -26Q0 -22 -5 -26Z" fill="#FFFFFF"/><rect x="-2.5" y="0" width="5" height="6" fill="#5B3A1E"/></g>'
FONDO_NAV = ('<svg aria-hidden="true" viewBox="0 0 354 112" preserveAspectRatio="xMidYMid slice" style="position:absolute;inset:0;width:100%;height:100%;display:block">'
  '<defs><linearGradient id="bnG" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#0A2F73"/><stop offset="1" stop-color="#0B57D0"/></linearGradient></defs>'
  '<rect width="354" height="112" fill="url(#bnG)"/>' + _nieve + _pino(236, 98, .8) + _pino(338, 96, 1.1)
  + '<path d="M150 112Q190 90 250 96T354 92V112Z" fill="#E6EEFC"/><path d="M0 112Q60 102 150 107T354 101V112Z" fill="#FFFFFF"/>'
  '<path d="M0 4' + ''.join(f'Q{44 + 88 * n} 18 {88 + 88 * n} 4' for n in range(5)) + '" fill="none" stroke="#1E3A6E" stroke-width="1.6"/>' + _luces + '</svg>')
CSS_IMG += '@keyframes bnL{0%,45%{opacity:1}55%,100%{opacity:.35}}.bnL0{animation:bnL 1.8s linear infinite}.bnL1{animation:bnL 1.8s -.9s linear infinite}@media (prefers-reduced-motion:reduce){.bnL0,.bnL1{animation:none}}\n'
def banner(gift):
    return ('<div style="display:flex;justify-content:flex-end;margin-bottom:6px">' + BT('bnTap', SIM + 'min-height:30px;padding:0 9px;font-size:11px;', '{{bnLabel}}') + '</div>'
      '<button type="button" onClick="{{openPlan}}" style="position:relative;overflow:hidden;width:100%;min-height:112px;border:none;border-radius:18px;background:#0B3E91;display:flex;align-items:center;gap:14px;padding:22px 16px 14px;cursor:pointer;text-align:left;font-family:inherit">'
      '<sc-if value="{{bnNav}}" hint-placeholder-val="{{true}}">' + FONDO_NAV + '</sc-if>'
      '<span style="position:relative;flex:1;display:flex;flex-direction:column;gap:6px"><span style="font-size:16px;font-weight:800;color:#FFFFFF;white-space:nowrap">Tu próximo viaje es gratis</span><span style="font-size:13px;color:#DCE6FA">Se aplica solo al pedir tu viaje</span><span style="align-self:flex-start;min-height:30px;padding:0 14px;border-radius:15px;background:#FFFFFF;color:#0B3E91;font-size:13px;font-weight:800;display:flex;align-items:center">Pedir viaje</span></span>'
      '<sc-if value="{{bnNav}}" hint-placeholder-val="{{true}}"><span class="nav" style="position:absolute;right:2px;bottom:5px;width:84px;height:84px"><span class="cat-rperson" style="position:absolute;inset:0;background-size:auto 100%;background-position:0 bottom;background-repeat:no-repeat"></span></span></sc-if>'
      '<sc-if value="{{bnPlain}}" hint-placeholder-val="{{false}}"><span style="width:60px;height:60px;border-radius:30px;background:rgba(255,255,255,0.14);display:flex;align-items:center;justify-content:center">' + gift + '</span></sc-if></button>')

# ---- Logo de Express en vector (trazado de assets/branding/express_app_icon.png) ----
D = 'M 196 168 L 196 183 214 183 C 259 183, 273 192, 301 239 C 324 278, 335 288, 354 290 C 363 291, 365 292, 368 297 C 370 302, 368 307, 363 310 C 361 312, 357 312, 321 312 L 282 312 278 309 C 274 304, 274 298, 278 294 L 281 291 261 291 L 242 291 238 288 C 234 283, 234 278, 238 273 L 240 270 218 270 L 196 270 196 314 L 196 358 298 358 L 401 358 401 256 L 401 154 298 154 L 196 154 196 168 M 95 207 C 92 210, 93 212, 96 214 C 98 216, 99 216, 160 216 C 229 216, 227 216, 227 210 C 227 205, 229 205, 160 205 L 96 205 95 207 M 134 239 C 132 241, 131 244, 134 246 C 135 248, 141 248, 196 248 C 236 248, 257 248, 258 247 C 261 246, 261 241, 258 239 C 256 237, 248 237, 196 237 C 137 237, 136 237, 134 239'
def logo(w, color, cls='', st='', extra=''):
    return f'<svg class="{cls}" aria-hidden="true" viewBox="84 146 326 220" width="{w}" height="{w * 220 / 326:.0f}" style="display:block;overflow:visible;{st}"><path d="{D}" fill="{color}" fill-rule="evenodd" {extra}></path></svg>'

CSS = CSS_IMG + """
.ln{position:absolute;inset:0;z-index:20;overflow:hidden;font-family:Roboto,sans-serif;pointer-events:none}
.ln *{box-sizing:border-box}
.lnw{position:absolute;inset:0;background:#FFFFFF}
.lnc{position:absolute;inset:0;display:flex;flex-direction:column;align-items:center;justify-content:center;gap:18px}
.lnn{font-size:34px;line-height:1;font-weight:900;letter-spacing:-1px;color:#111827}
@keyframes lnOut{to{opacity:0;visibility:hidden}}
@keyframes lnPop{0%{opacity:0;transform:scale(.4)}60%{opacity:1;transform:scale(1.08)}100%{opacity:1;transform:none}}
@keyframes lnUp{from{opacity:0;transform:translateY(12px)}to{opacity:1;transform:none}}
@keyframes lnZoom{to{opacity:0;transform:scale(7)}}
@keyframes lnDraw{from{stroke-dashoffset:1}to{stroke-dashoffset:0}}
@keyframes lnFill{from{fill-opacity:0}to{fill-opacity:1}}
@keyframes lnGrow{from{transform:translate(-50%,-50%) scale(0)}to{transform:translate(-50%,-50%) scale(1)}}
@keyframes lnHole{from{width:0;height:0}to{width:1000px;height:1000px}}
@keyframes lnShow{from,to{visibility:visible}}
@keyframes lnTank{from{clip-path:inset(100% 0 0 0)}to{clip-path:inset(0 0 0 0)}}
@keyframes lnWave{0%{transform:translateY(105%)}45%,55%{transform:translateY(0)}100%{transform:translateY(-108%)}}
@keyframes lnBar{from{transform:scaleX(0)}to{transform:scaleX(1)}}
@keyframes lnFly{from{left:185px;top:466px;transform:translate(-50%,0) scale(1)}to{left:18px;top:26px;transform:translate(0,0) scale(.765)}}
@keyframes lnFlyL{from{top:352px;opacity:1;transform:translate(-50%,0) scale(1)}to{top:-20px;left:60px;opacity:0;transform:translate(-50%,0) scale(.2)}}
@keyframes lnType{from{width:0}to{width:128px}}
@keyframes lnRise{from{top:100%}to{top:-34px}}
@keyframes lnToday{from{opacity:0;transform:scale(.88)}to{opacity:1;transform:none}}
@media (prefers-reduced-motion:reduce){.ln *{animation-duration:.01s!important}}
"""
# Navidad (clase nav): gorro que cae sobre la esquina del logo y nieve. Fuera de Navidad no se ven.
CSS += '.lnhat,.lnsnow{display:none}.nav .lnhat{display:block;position:absolute;z-index:2;background:url(' + img('gorro') + ') center/contain no-repeat;transform:rotate(12deg);animation:lnHat .55s both}.nav .lnsnow{display:block;position:absolute;inset:0}.lnsnow i{position:absolute;border-radius:50%;animation:lnSnow 2.6s linear infinite}@keyframes lnHat{0%{opacity:0;transform:translateY(-120px) rotate(-14deg)}65%{opacity:1;transform:translateY(5px) rotate(16deg)}100%{opacity:1;transform:rotate(12deg)}}@keyframes lnSnow{from{transform:translateY(-40px)}to{transform:translateY(860px)}}'
def hat(w, delay):
    return f'<span class="lnhat" style="left:{w*.51:.0f}px;top:{-w*.39:.0f}px;width:{w*.67:.0f}px;height:{w*.52:.0f}px;animation-delay:{delay}s"></span>'
def lh(w, color, delay, st='', extra=''):
    return f'<div style="position:relative;{st}">{logo(w, color, extra=extra)}{hat(w, delay)}</div>'
def snow(color, end):
    return f'<div class="lnsnow" style="animation:lnOut .3s {end}s forwards">' + ''.join(f'<i style="left:{(i*61+17)%360}px;top:0;width:{5+i%4*2}px;height:{5+i%4*2}px;background:{color};animation-delay:-{(i*.37)%2.6:.2f}s"></i>' for i in range(16)) + '</div>'
NAME = '<span class="lnn" style="{0}">Express</span>'
ab = 'position:absolute;'
AN = {
 1: f'<div class="lnw" style="animation:lnOut .3s 1.35s both"></div><div class="lnc"><div style="animation:lnZoom .45s 1.25s cubic-bezier(.5,0,.8,.4) forwards">{lh(150,B,.3,"animation:lnPop .55s both")}</div>' + NAME.format('animation:lnUp .35s .45s both,lnOut .2s 1.2s forwards') + '</div>',
 2: f'<div style="{ab}inset:0;animation:lnOut .35s 1.75s both"><div class="lnw"></div><div class="lnc">' + lh(170, B, 1.05, extra=f'pathLength="1" stroke="{B}" stroke-width="4" stroke-dasharray="1" style="animation:lnDraw 1s both,lnFill .35s .9s both"') + NAME.format('animation:lnUp .35s 1.1s both') + '</div></div>',
 3: f'<div style="{ab}inset:0;animation:lnOut .01s 1.2s both"><div class="lnw"></div><div class="lnc">{logo(150,B,st="animation:lnPop .5s both")}</div><div style="{ab}left:50%;top:50%;width:960px;height:960px;border-radius:50%;background:{B};animation:lnGrow .5s .62s cubic-bezier(.5,0,.3,1) both"></div></div><div style="{ab}inset:0;visibility:hidden;animation:lnShow .01s 1.15s forwards"><div style="{ab}left:50%;top:50%;transform:translate(-50%,-50%);border-radius:50%;box-shadow:0 0 0 1000px {B};animation:lnHole .6s 1.42s cubic-bezier(.6,0,.3,1) both"></div></div><div class="lnc" style="animation:lnOut .2s 1.36s both"><div style="position:relative"><div style="animation:lnUp .2s .8s both">{logo(150,"#FFFFFF")}</div>{hat(150,.3)}</div></div>',
 4: f'<div style="{ab}inset:0;animation:lnOut .01s 1.75s both"><div class="lnw"></div><div class="lnc"><div style="position:relative">{logo(160,"#DCE6FA")}<div style="{ab}inset:0;animation:lnTank .9s .15s ease-in-out both">{logo(160,B)}</div>{hat(160,.6)}</div></div></div><div style="{ab}left:0;right:0;top:-40px;height:904px;animation:lnWave 1.2s 1.15s cubic-bezier(.5,0,.5,1) both"><svg aria-hidden="true" viewBox="0 0 370 904" width="370" height="904" preserveAspectRatio="none"><path d="M0 30C70 0 120 0 185 20S310 45 370 14V874C300 904 250 904 185 884S70 858 0 890Z" fill="{B}"></path></svg></div>',
 5: f'<div class="lnw" style="animation:lnOut .45s 1.45s both"></div><div style="{ab}left:185px;animation:lnFlyL .55s 1.2s cubic-bezier(.5,0,.2,1) both">{lh(150,B,.3,"animation:lnPop .5s both")}</div><span class="lnn" style="{ab}transform-origin:0 0;animation:lnFly .6s 1.2s cubic-bezier(.5,0,.2,1) both,lnOut .01s 2.05s forwards">Express</span><div style="{ab}left:50%;top:524px;margin-left:-50px;width:100px;height:4px;border-radius:2px;background:#DCE6FA;animation:lnOut .15s 1.15s forwards"><div style="height:4px;border-radius:2px;background:{B};transform-origin:left;animation:lnBar .8s .3s both"></div></div>',
 6: f'<div style="{ab}left:0;right:0;height:940px;border-radius:32px 32px 0 0;box-shadow:0 0 0 1000px #0B3E91;animation:lnRise .65s 1.45s cubic-bezier(.5,0,.2,1) both"></div><div class="lnc" style="animation:lnOut .3s 1.6s both">{lh(140,"#FFFFFF",.35,"animation:lnPop .5s both")}<span class="lnn" style="color:#FFFFFF;overflow:hidden;white-space:nowrap;padding-bottom:8px;animation:lnType .6s .55s steps(7) both">Express</span></div>',
 7: f'<div style="{ab}inset:0;animation:lnOut .32s 1.1s both"><div class="lnw" style="background:linear-gradient(#FFFFFF,#F1F3F6)"></div><div class="lnc" style="gap:0"><img src="{img("logo")}" alt="" width="184" height="184" style="border-radius:34px;box-shadow:0 14px 34px rgba(11,87,208,.09);animation:lnToday .67s both"><span class="lnn" style="margin-top:28px;animation:lnUp .6s .28s both">Express</span><span style="margin-top:11px;font-size:14px;font-weight:600;color:#4B5563;animation:lnUp .6s .28s both">Rápido. Seguro. Para todos.</span></div><div style="{ab}left:127px;bottom:42px;width:116px;height:4px;border-radius:2px;background:#DCE6FA"><div style="width:56%;height:4px;border-radius:2px;background:{B}"></div></div></div>',
}
for _n, _c, _e in ((1,'#A9C2F0',1.25),(2,'#A9C2F0',1.7),(3,'#A9C2F0',1.36),(4,'#A9C2F0',1.3),(5,'#A9C2F0',1.2),(6,'#FFFFFF',1.45)):
    AN[_n] += snow(_c, _e)
LISTA = [(2, 'Logo que se dibuja', 'Se traza la línea y luego se rellena.', True), (3, 'Círculo que se abre', 'El azul de Express llena la pantalla y se abre.', False), (1, 'Logo que crece', 'Aparece, crece y deja ver el Inicio.', False), (4, 'Logo que se llena', 'Sube como agua y una ola limpia la pantalla.', False), (5, 'Nombre que vuela arriba', '«Express» viaja hasta su lugar en el Inicio.', False), (6, 'Telón', 'El nombre se escribe y el Inicio sube.', False), (7, 'La de hoy', 'Como está ahora en la app.', False)]
def lrow(n, t, s, rec):
    chip = f'<span style="padding:3px 9px;border-radius:99px;background:#E6EEFC;color:{B};font-size:11.5px;font-weight:700;white-space:nowrap">Elegida</span>' if rec else ''
    return BT(f'lnGo{n}', 'width:100%;min-height:70px;border:none;background:transparent;padding:10px 14px;display:flex;align-items:center;gap:12px;text-align:left;color:#111827', f'<span style="width:42px;height:42px;flex:none;border-radius:21px;background:#E6EEFC;display:flex;align-items:center;justify-content:center">{I("play_arrow",26,B)}</span><span style="flex:1;min-width:0;display:flex;flex-direction:column;gap:3px"><span style="display:flex;align-items:center;gap:8px;font-size:15px;font-weight:800">{t}{chip}</span><span style="font-size:13px;line-height:1.35;color:#4B5563">{s}</span></span>')
HTML = IF('lnMenu', f'<div style="{PAGE}">{bar("lnBack","Arranque de la app")}{BODY}<span style="{MUT}">Toca una para verla. Al terminar queda el Inicio, como al abrir la app. Esta lista es solo de la maqueta.</span><div style="{LIST}">' + '<div style="height:1px;background:#E5E7EB;margin-left:68px"></div>'.join(lrow(*x) for x in LISTA) + '</div></div></div>')
HTML += IF('lnChip', f'<div style="position:absolute;left:0;right:0;bottom:100px;display:flex;justify-content:center;gap:8px;z-index:6;font-family:Roboto,sans-serif">{BT("lnBackTo", SIM, "‹ Ver otra animación")}{BT("lnAgain", SIM, "Repetir")}</div>')
HTML += ''.join(IF(f'ln{n}', '<div class="ln {{lnCls}}">' + h + '</div>') for n, h in AN.items())
STEPS = [('open', '0. Abrir la app (animación de inicio)'), ('launch', '0b. Elegir otra animación de inicio')]

JS = r"""
    // ---- Arranque y dibujos de las categorías ----
    const lnPlay = (n) => { clearTimeout(this.lnT); set({ screen: 'home', ln: 0, lnN: n, lnPick: n }); this.lnT = setTimeout(() => { this.setState({ ln: n }); this.lnT = setTimeout(() => this.setState({ ln: 0 }), 2500); }, 60); };
    const lnStop = { ln: 0, lnN: 0 };
    Object.assign(v, { lnMenu: st.screen === 'launch', lnChip: st.screen === 'home' && !!st.lnN && !st.ln && !st.plan && !st.sched, lnBack: () => set({ ...lnStop, screen: 'home' }), lnBackTo: () => set({ ...lnStop, screen: 'launch' }), lnAgain: () => lnPlay(st.lnN),
      lnCls: ['vm', 'vb', 'va'][st.lnV || 0] + (st.lnPlain ? '' : ' nav'), lnVeh: () => set({ lnV: ((st.lnV || 0) + 1) % 3 }), lnVehLabel: ['Solo moto ›', 'Moto y auto ›', 'Solo auto ›'][st.lnV || 0], lnXmas: () => set({ lnPlain: !st.lnPlain }), lnXmasLabel: st.lnPlain ? 'Simular: normal ›' : 'Simular: Navidad ›' , bnNav: !st.bnPlain, bnPlain: !!st.bnPlain, bnTap: () => set({ bnPlain: !st.bnPlain }), bnLabel: st.bnPlain ? 'Fondo del panel: azul ›' : 'Fondo del panel: Navidad ›' });
    for (let n = 1; n <= 7; n++) { v['ln' + n] = st.screen === 'home' && st.ln === n; v['lnGo' + n] = () => lnPlay(n); }
    Object.values(jumps).forEach((j) => Object.assign(j, lnStop));
    jumps.launch = { ...spZ, ...peShut, ...lnStop, wlMet: false, screen: 'launch' };
    jumps.open = jumps.home;
    if (st.screen === 'launch') current = 'launch'; else if (st.screen === 'home' && st.ln) current = 'open';
"""
