import os
from PIL import Image,ImageDraw,ImageFont
f=lambda s:ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf',s)
I=os.path.join(os.path.dirname(os.path.abspath(__file__)),'..','..','..','icono-navidad','')
s=Image.new('RGB',(1500,820),'#E5E7EB'); d=ImageDraw.Draw(s)
def ma(n,r):
    k=Image.new('L',(n*4,n*4),0); ImageDraw.Draw(k).rounded_rectangle((0,0,n*4-1,n*4-1),r*4,fill=255); return k.resize((n,n),Image.LANCZOS)
for i,(k,t) in enumerate((('a','A · Gorrito'),('b','B · Gorrito y bolitas'),('c','C · Nieve'))):
    m=Image.open(f'icon_{k}.png').convert('RGB'); m.resize((512,512),Image.LANCZOS).save(I+f'opcion-{k}-512.png'); x=40+490*i
    d.text((x+220,40),t,fill='#111827',font=f(28),anchor='mm'); s.paste(m.resize((440,440),Image.LANCZOS),(x,75),ma(440,96))
    s.paste(m.resize((180,180),Image.LANCZOS),(x+20,550),ma(180,90)); s.paste(m.resize((96,96),Image.LANCZOS),(x+260,592),ma(96,22))
    d.text((x+110,755),'Celular redondo',fill='#4B5563',font=f(17),anchor='mm'); d.text((x+308,755),'Tamaño chico',fill='#4B5563',font=f(17),anchor='mm')
s.save(I+'comparacion.png')
