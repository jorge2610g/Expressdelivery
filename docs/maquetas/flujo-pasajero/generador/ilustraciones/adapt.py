# Capas adaptables del ícono C: lienzo de 108 dp; el celular muestra los 72 dp centrales
import re
h=open('icon_c.html').read(); body=re.search(r'<svg[^>]*>(.*)</svg>',h,re.S)[1]
i=body.index('<g transform="translate(256'); fondo,frente=body[:i],body[i:]
fondo=fondo.replace('M0 452C90','M-200 440L0 452C90').replace('512 426V512H0Z','512 426L712 430V712H-200Z')
extra=''.join(f'<circle cx="{x}" cy="{y}" r="5" fill="#FFFFFF" fill-opacity=".85"/>' for x,y in((-60,60),(-40,260),(560,80),(570,300),(120,-60),(380,-50)))
def pg(bg,b,vb='-128 -128 768 768'): return f'<body style="margin:0;background:transparent"><svg width="1024" height="1024" viewBox="{vb}" style="display:block;background:{bg}">{b}</svg>'
open('icon_fondo.html','w').write(pg('#0B57D0',fondo+extra)); open('icon_frente.html','w').write(pg('transparent',frente))
