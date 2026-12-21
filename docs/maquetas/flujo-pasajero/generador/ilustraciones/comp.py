import sys,re
sys.dont_write_bytecode=True
sys.path.insert(0,'/home/user/expressdelivery/docs/maquetas/flujo-pasajero/generador')
import arranque as A
from PIL import Image
for k in('hat','balls'):
    m=Image.open(k+'_1.png').convert('RGBA');m.crop(m.split()[3].getbbox()).save(k+'_c.png')
D=A.D;B='#0B57D0'
fl=''.join(f'<circle cx="{x}" cy="{y}" r="{r}" fill="#FFFFFF" fill-opacity=".85"/>' for x,y,r in((110,150,6),(150,400,5),(420,250,6),(300,95,5),(95,330,7),(440,400,6),(210,440,5),(200,110,7),(430,120,5)))
def pg(bg,body): return f'<body style="margin:0"><svg width="1024" height="1024" viewBox="0 0 512 512" style="display:block;background:{bg}">{body}</svg>'
# el logo va al 84 % para dejar sitio al gorro dentro de la zona segura
L=lambda c,tx=62,ty=72,s=.78:f'<g transform="translate({tx} {ty}) scale({s})"><path d="{D}" fill="{c}" fill-rule="evenodd"/></g>'
hat=lambda x,y,w,rot=0:f'<image href="hat_c.png" x="{x}" y="{y}" width="{w}" transform="rotate({rot} {x+w/2} {y+w*.39})"/>'
def ball(x,y0,y,r,c,c2):
    return f'<line x1="{x}" y1="{y0}" x2="{x}" y2="{y-r-8}" stroke="#9AA3B0" stroke-width="2.5"/><rect x="{x-6}" y="{y-r-9}" width="12" height="11" rx="2" fill="#D9A93B"/><circle cx="{x}" cy="{y}" r="{r}" fill="url(#{c})"/><ellipse cx="{x-r*.35}" cy="{y-r*.42}" rx="{r*.26}" ry="{r*.17}" fill="#fff" fill-opacity=".85" transform="rotate(-35 {x-r*.35} {y-r*.42})"/>'
defs='<defs><radialGradient id="r" cx=".35" cy=".3" r=".85"><stop offset="0" stop-color="#FF6A5E"/><stop offset=".55" stop-color="#D92D20"/><stop offset="1" stop-color="#8E1810"/></radialGradient><radialGradient id="y" cx=".35" cy=".3" r=".85"><stop offset="0" stop-color="#FFE48F"/><stop offset=".55" stop-color="#F5B83D"/><stop offset="1" stop-color="#B97A12"/></radialGradient></defs>'
Z=lambda b,cx,cy,s,tx=256,ty=256:f'<g transform="translate({tx} {ty}) scale({s}) translate({-cx} {-cy})">{b}</g>'
P={'a':pg('#FFFFFF',defs+Z(L(B,66,78)+hat(262,92,172,12),292,238,1.32)),
 'b':pg('#FFFFFF',defs+Z(L(B,66,58)+ball(252,336,372,21,'r',0)+ball(300,336,392,25,'y',0)+ball(348,336,368,20,'r',0)+hat(262,72,172,12),292,252,1.18)),
 'c':pg(B,defs+fl+'<path d="M0 452C90 412 170 420 256 440S430 468 512 426V512H0Z" fill="#FFFFFF"/>'+Z(L('#FFFFFF',66,72)+hat(262,86,172,12),292,238,1.28,256,238))}
for k,h in P.items():open(f'icon_{k}.html','w').write(h)
css=A.CSS
for n,h in A.AN.items():
    open(f'an_{n}.html','w').write(f'<style>body{{margin:0}}{css}</style><div style="position:relative;width:370px;height:824px;overflow:hidden;background:#dfeee0"><b style="position:absolute;left:18px;top:26px;font:800 26px Roboto">Express</b><p style="position:absolute;top:300px;left:100px;font-size:30px">INICIO</p><div class="ln nav">{h}</div></div>')
