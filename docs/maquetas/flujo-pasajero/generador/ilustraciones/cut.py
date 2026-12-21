from PIL import Image
import os
G='/home/user/expressdelivery/docs/maquetas/flujo-pasajero/generador/img/'
ims={}
for k in ('delivery','restaurants','markets'):
    for x in (1,0):
        m=Image.open(f'{k}_{x}.png').convert('RGBA'); a=m.split()[3].point(lambda v:255 if v>60 else 0); b=a.getbbox(); p=6
        m=m.crop((max(0,b[0]-p),max(0,b[1]-p),min(m.width,b[2]+p),min(m.height,b[3]+p))); ims[k,x]=m
        h=300; w=round(m.width*h/m.height)
        if w>500: w,h=500,round(m.height*500/m.width)
        q=m.resize((w,h),Image.LANCZOS); f=G+f'cat_{k}{"_navidad" if x else ""}.webp'; q.save(f,quality=80,method=6); print(f[-28:],(w,h),os.path.getsize(f))
# Viajes: persona, moto y auto son capas del mismo encuadre, para que solo cambie el vehículo
for x in (1,0):
    L={k:Image.open(f'{k}_{x}.png').convert('RGBA') for k in('rperson','rmoto','rcar')}
    B=[m.split()[3].point(lambda v:255 if v>60 else 0).getbbox() for m in L.values()]
    b=(min(q[0] for q in B)-6,min(q[1] for q in B)-6,max(q[2] for q in B)+6,max(q[3] for q in B)+6)
    for k,m in L.items():
        m=m.crop(b); q=m.resize((500,round(m.height*500/m.width)),Image.LANCZOS); f=G+f'cat_{k}{"_navidad" if x else ""}.webp'; q.save(f,quality=80,method=6); print(f[-28:],q.size,os.path.getsize(f))
