from PIL import Image
import os
G='/home/user/expressdelivery/docs/maquetas/flujo-pasajero/generador/img/'
ims={}
for k in ('ride','delivery','restaurants','markets'):
    for x in (1,0):
        m=Image.open(f'{k}_{x}.png').convert('RGBA'); a=m.split()[3].point(lambda v:255 if v>60 else 0); b=a.getbbox(); p=6
        m=m.crop((max(0,b[0]-p),max(0,b[1]-p),min(m.width,b[2]+p),min(m.height,b[3]+p))); ims[k,x]=m
        h=300; w=round(m.width*h/m.height)
        if w>500: w,h=500,round(m.height*500/m.width)
        q=m.resize((w,h),Image.LANCZOS); f=G+f'cat_{k}{"_navidad" if x else ""}.webp'; q.save(f,quality=80,method=6); print(f[-28:],(w,h),os.path.getsize(f))
W=Image.new('RGB',(1600,1200),'#F1F3F6')
for i,((k,x),m) in enumerate(ims.items()):
    m=m.copy(); m.thumbnail((390,560)); W.paste(m,(400*(i//2)+5,600*(i%2)+20),m)
W.save('sheet.png')
