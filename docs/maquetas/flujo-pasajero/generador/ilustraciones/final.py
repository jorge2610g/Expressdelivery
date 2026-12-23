# Archivos finales del ícono C y vista previa con los recortes de Android
from PIL import Image,ImageDraw
import math,os
P=os.path.join(os.path.dirname(os.path.abspath(__file__)),'..','..','..','icono-navidad',''); I=P+'final/'; os.makedirs(I,exist_ok=True)
c=Image.open('icon_c.png').convert('RGB'); c.resize((512,512),Image.LANCZOS).save(I+'play-store-512.png'); c.resize((512,512),Image.LANCZOS).save(P+'opcion-c-512.png'); c.save(I+'icono-1024.png')
b=Image.open('icon_fondo.png').convert('RGB'); f=Image.open('icon_frente.png').convert('RGBA'); b.save(I+'android-fondo.png'); f.save(I+'android-frente.png')
px=f.split()[3].load(); print('radio en dp',round(max(math.hypot(x-512,y-512) for x in range(0,1024,2) for y in range(0,1024,2) if px[x,y]>40)/1024*108,1),'(seguro 33)')
m=b.copy(); m.paste(f,(0,0),f); m=m.crop((171,171,853,853)).resize((500,500),Image.LANCZOS)
s=Image.new('RGB',(1100,560),'#8a94a6')
for x,rad in((30,250),(570,140)):
    k=Image.new('L',(1000,1000),0); ImageDraw.Draw(k).rounded_rectangle((0,0,999,999),rad*2,fill=255); s.paste(m,(x,30),k.resize((500,500)))
s.save(I+'vista-android.png')
