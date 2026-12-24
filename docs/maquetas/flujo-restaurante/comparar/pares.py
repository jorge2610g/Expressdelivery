import sys
from PIL import Image
# pares.py <salida> <carpeta goldens> : maqueta a la izquierda, código a la derecha. Lo rojo es relleno.
# pares.py --codigos : lo que hay que capturar de la maqueta para las ventanas.
ven=[('A6','clave'),('A3','recupera'),('B5','impresion'),('B1~pregunta:A1B2C3','pregunta'),('E3','nuevo_producto'),('E6','grupo'),
 ('E7~cat:-1','categoria_nueva'),('E8','categoria_editar'),('E10','tramo'),('F6','cuenta'),('F7','mensaje'),('F4~borra:cuenta:0','borrar'),('F4~mpoff','mp_quitar'),
 ('F3','comprobante'),('H1','enlace'),('D8','comparte'),('D6','detalle'),('D4~cancelaSol:1','cancela_solicitud'),
 ('B2','vacio_inicio'),('C2','vacio_pedidos'),('D7','vacio_solicitudes'),('E2','vacio_productos'),('E7@vacio','vacio_categorias'),
 ('F1@vacio','vacio_balance'),('F9@vacio','vacio_resenas'),('F4@vacio','vacio_pagos')]
if sys.argv[1]=='--codigos':
    print(' '.join(c for c,_ in ven)); sys.exit()
S=sys.argv[1]+'/'; G=sys.argv[2]+'/restaurante_'
web=[('A1','acceso_escritorio'),('B1','inicio_escritorio'),('B8','alarma_web'),('B11','asignacion_web'),('C1','pedidos_escritorio'),('D1','solicitar_repartidor'),('D4','mis_solicitudes'),('E1','productos_escritorio'),('E4','editor_producto_escritorio'),('E7','pagina_categorias_escritorio'),('E9','pagina_horarios_escritorio'),('F1','balance_escritorio'),('F4','pagos_mp_conectado'),('F5','pagos_mp_desconectado'),('F8','pagina_reportes_escritorio'),('F9','pagina_resenas_escritorio'),('G1','pagina_perfil_escritorio'),('G3','solo_repartidor_perfil'),('G4','pagina_soporte_escritorio')]
tel=[('A1','acceso_movil'),('B1','inicio_movil'),('B4','alarma_movil'),('B7','sonidos'),('C1','pedidos_movil'),('C3','pedido_cliente'),('C14','pedido_cancelado'),('C20','cancelar'),('C22','chat'),('D1','solicitar_repartidor_movil'),('D4','mis_solicitudes_movil'),('E1','productos_movil'),('E4','editor_producto_movil'),('E9','pagina_horarios_movil'),('F1','balance_movil'),('F4','pagos_movil_mp_conectado'),('F8','pagina_reportes_movil'),('G3','solo_repartidor_perfil_movil')]
def ld(p,w):
    a=Image.open(p).convert('RGB'); return a.resize((w,round(a.height*w/a.width)),Image.LANCZOS)
for c,n in web:
    a=ld(S+f'maqueta/{c}_W.png',1280);b=ld(G+n+'.png',Image.open(G+n+'.png').width//2)
    h=min(1700,max(b.height,900)); o=Image.new('RGB',(2580,h),'red');o.paste(a,(0,0));o.paste(b,(1300,0));o.resize((1935,h*3//4)).save(S+f'pares/w_{c}.png')
for k in range(0,len(tel),3):
    o=Image.new('RGB',(3*820,1700),'red')
    for i,(c,n) in enumerate(tel[k:k+3]):
        o.paste(ld(S+f'maqueta/{c}_T.png',390),(i*820,0));o.paste(ld(G+n+'.png',390),(i*820+400,0))
    o.resize((1845,1275),Image.LANCZOS).save(S+f'pares/t_{k//3}.png')
# Ventanas: teléfono de a tres y computadora de a dos.
for k in range(0,len(ven),3):
    o=Image.new('RGB',(3*820,844),'red')
    for i,(c,n) in enumerate(ven[k:k+3]):
        o.paste(ld(S+f'ventanas/{c}_T.png',390),(i*820,0));o.paste(ld(G+f'v_{n}_movil.png',390),(i*820+400,0))
    o.resize((1845,633),Image.LANCZOS).save(S+f'pares/vt_{k//3}.png')
for k in range(0,len(ven),2):
    o=Image.new('RGB',(2580,2*860+20),'red')
    for i,(c,n) in enumerate(ven[k:k+2]):
        o.paste(ld(S+f'ventanas/{c}_W.png',1280),(0,i*880));o.paste(ld(G+f'v_{n}_web.png',1280),(1300,i*880))
    o.resize((1600,1079),Image.LANCZOS).save(S+f'pares/vw_{k//2:02d}.png')
