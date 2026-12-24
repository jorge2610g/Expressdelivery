import sys
from PIL import Image
# pares.py <salida> <carpeta goldens> : maqueta a la izquierda, código a la derecha. Lo rojo es relleno.
S=sys.argv[1]+'/'; G=sys.argv[2]+'/restaurante_'
web=[('A1','acceso_escritorio'),('B1','inicio_escritorio'),('B8','alarma_web'),('B11','asignacion_web'),('C1','pedidos_escritorio'),('D1','solicitar_repartidor'),('D4','mis_solicitudes'),('E1','productos_escritorio'),('E4','editor_producto_escritorio'),('E7','pagina_categorias_escritorio'),('E9','pagina_horarios_escritorio'),('F1','balance_escritorio'),('F4','pagos_escritorio'),('F8','pagina_reportes_escritorio'),('F9','pagina_resenas_escritorio'),('G1','pagina_perfil_escritorio'),('G3','solo_repartidor_perfil'),('G4','pagina_soporte_escritorio')]
tel=[('A1','acceso_movil'),('B1','inicio_movil'),('B4','alarma_movil'),('B7','sonidos'),('C1','pedidos_movil'),('C3','pedido_cliente'),('C14','pedido_cancelado'),('C20','cancelar'),('C22','chat'),('D1','solicitar_repartidor_movil'),('D4','mis_solicitudes_movil'),('E1','productos_movil'),('E4','editor_producto_movil'),('E9','pagina_horarios_movil'),('F1','balance_movil'),('F4','pagos_movil_solo_lectura'),('F8','pagina_reportes_movil'),('G3','solo_repartidor_perfil_movil')]
def ld(p,w):
    a=Image.open(p).convert('RGB'); return a.resize((w,round(a.height*w/a.width)),Image.LANCZOS)
for c,n in web:
    a=ld(S+f'maqueta/{c}_W.png',1280);b=ld(G+n+'.png',Image.open(G+n+'.png').width//2)
    h=min(1700,max(b.height,900)); o=Image.new('RGB',(2580,h),'red');o.paste(a,(0,0));o.paste(b,(1300,0));o.resize((1935,h*3//4)).save(S+f'pares/w_{c}.png')
for k in range(0,18,3):
    o=Image.new('RGB',(3*820,1700),'red')
    for i,(c,n) in enumerate(tel[k:k+3]):
        o.paste(ld(S+f'maqueta/{c}_T.png',390),(i*820,0));o.paste(ld(G+n+'.png',390),(i*820+400,0))
    o.resize((1845,1275),Image.LANCZOS).save(S+f'pares/t_{k//3}.png')
