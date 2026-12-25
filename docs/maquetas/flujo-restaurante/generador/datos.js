// Estado y datos de ejemplo. Una sola copia: la usan la vista web y la del teléfono.
let W=true; // true mientras se dibuja la vista web
let LOCAL='La Brasa Iquique'; // cambia a la empresa de envíos al dibujar
const ped=(id,st,pay,ps,cli,min,items,o={})=>({id,st,pay,ps,cli,min,items,tel:'+56 9 '+(4000+min*37)+' '+(1200+min*53),mail:cli.toLowerCase().normalize('NFD').replace(/[^a-z ]/g,'').replace(' ','.')+'@ejemplo.cl',chat:[],envio:2000,prio:0,serv:300,prop:0,dir:'Barros Arana 123, Iquique',km:2.1,...o});
const it=(n,t,p,o={})=>({n,t,p,...o});
// Repartidor de ejemplo de los pedidos: nombre, teléfono, estrellas, vehículo, placa.
const REPP=['Carlos Pinto','+56 9 7001 4012','4.9','Roja Honda CB125','KTRP42'];
const nuevoEstado=()=>({
 v:{},car:{},cuentaC:false,mio:null,mpg:'cash',cli:2,ses:'login',sec:'inicio',ped:null,filtro:'active',edit:null,dg:[],snk:null,caja:false,
 modo:'both',rol:'owner',cat:'restaurants',pagos:true,admin:false,varios:false,est:'normal',mpdisp:true,zefe:true,vivo:true,dir:false,
 abierto:true,sonido:true,son:'campanas',alr:[],pausa:false,bloq:false,auto:false,imp:'ask',papel:80,tildes:true,impr:null,kind:'bluetooth',hall:null,
 peds:[
  ped('A1B2C3','pending','cash','pending','María Suárez',2,[it(2,'Pollo 1/4 a la leña',11800),it(1,'Coca-Cola 1 L',2500)],{prio:800,nota:'Sin cebolla por favor, tocar timbre'}),
  ped('B7C1D2','awaiting_merchant','transfer','awaiting_merchant','Luis Vaca',4,[it(1,'Pizza familiar',14900,{mod:[['Tamaño',['Familiar']],['Agrega toppings',['Champiñón','Aceituna']]],nota:'Bien cocida'})]),
  ped('C4E8F0','awaiting_transfer','transfer','awaiting_receipt','Pedro Rojas',9,[it(1,'Combo familiar',19900)],{banco:true}),
  ped('D2A9B1','payment_review','transfer','under_review','Elena Pizarro',11,[it(2,'Hamburguesa doble',13800)],{banco:true,comp:true}),
  ped('F8A0C5','awaiting_payment','mercado_pago','pending','Tomás Vera',6,[it(1,'Alitas x6',6900)]),
  ped('C29B7D','confirmed','mercado_pago','paid','Diego Soto',8,[it(2,'Hamburguesa royal',13800,{mod:[['Salsas',['Mayonesa','Ají']]],nota:'Cremas aparte'}),it(1,'Crujiente familiar',9500)]),
  ped('E5F6A7','preparing','transfer','paid','Carla Roca',12,[it(1,'Pollo 1/2 a la leña',10900)],{banco:true,comp:true}),
  ped('F1A2B3','ready','cash','pending','Jorge Méndez',21,[it(3,'Papas grandes',8700)]),
  ped('A7D3E2','driver_assigned','mercado_pago','paid','Paula Núñez',24,[it(1,'Pizza familiar',14900)],{prop:500}),
  ped('C9D0E1','delivering','cash','pending','Ana Justiniano',30,[it(1,'Combo familiar',19900)],{pagoOk:true}),
  ped('D4F5A6','delivered','cash','paid','Rosa Díaz',95,[it(1,'Pollo 1/4 a la leña',5900)],{pagoOk:true}),
  ped('B1B2B3','cancelled','cash','cancelled','Iván Lazo',130,[it(1,'Alitas x6',6900)],{mot:'Producto no disponible'})],
 prods:[['Pollo 1/4 a la leña',5900,120,1],['Pollo 1/2 a la leña',10900,64,1],['Combo familiar con papas y bebida grande',19900,12,1],['Hamburguesa doble',6900,0,1],['Alitas x6',6900,9,0],['Papas grandes',2900,0,1],['Coca-Cola 1 L',2500,0,1],['Pizza familiar',9900,38,1]].map(([t,p,n,a],i)=>({i,t,p,n,a:!!a})),
 pf:'all',
 grupos:[{t:'Tamaño',req:true,min:1,max:1,op:[['Personal',0,1],['Mediana',3000,1],['Familiar',6000,1]]},{t:'Tipo de masa',req:true,min:1,max:1,op:[['Tradicional',0,1],['Delgada',0,1],['Borde de queso',2000,1]]},{t:'Agrega toppings',req:false,min:0,max:3,op:[['Champiñón',1000,1],['Aceituna',1000,1],['Pepperoni',1500,1],['Tocino',1500,0],['Jalapeño',800,1]]},{t:'Quitar ingredientes',req:false,min:0,max:3,op:[['Sin cebolla',0,1],['Sin cilantro',0,1],['Sin piña',0,1]]}],
 fechas:true,disp:true,recom:true,recs:['Coca-Cola 1 L','Papas grandes'],
 cats:[['Pollos',6,1],['Combos',4,1],['Hamburguesas',5,1],['Pizzas',3,1],['Acompañantes',4,1],['Postres',0,0]].map(([t,n,a])=>({t,n,a:!!a})),
 hor:{lun:[['11:00','15:00'],['18:00','23:00']],mar:[['11:00','15:00'],['18:00','23:00']],mie:[['11:00','15:00'],['18:00','23:00']],jue:[['11:00','15:00'],['18:00','23:00']],vie:[['11:00','15:00'],['18:00','23:59']],sab:[['11:00','23:59']],dom:[]},hd:null,
 cortes:[['2026-12-14 – 2026-12-20',23,14800,'pending'],['2026-12-07 – 2026-12-13',31,21000,'rejected'],['2026-11-30 – 2026-12-06',27,18000,'under_review'],['2026-11-23 – 2026-11-29',25,16500,'paid'],['2026-11-16 – 2026-11-22',19,12000,'paid']].map(([s,n,m,e])=>({s,n,m,e})),adj:false,
 mTrans:true,mEfe:true,mp:true,mpCambia:false,
 ctas:[{t:'BancoEstado',tipo:'Cuenta vista',num:'12345678',tit:'La Brasa SpA',rut:'76.543.210-1',mail:'pagos@ejemplo.cl',a:true},{t:'Banco de Chile',tipo:'Corriente',num:'1000123456',tit:'La Brasa SpA',a:false}],ci:0,
 msjs:['Recibimos tu comprobante, lo revisamos en un momento.','Tu pedido ya está en preparación.'],
 dias:30,grp:'day',
 sop:[['yo','Hola, ¿cómo cambio mi cuenta de pagos?'],['ex','Hola. Escríbenos el banco y el número de cuenta y lo actualizamos hoy mismo.'],['yo','BancoEstado, cuenta 12345678.']],
 dest:false,cobra:true,cp:'cash',prep:15,rf:'active',chat:[],
 sols:[{id:1,c:'JOSÉ',tel:'+56 9 1111 1111',st:'searching',cob:9500,h:'2026-12-23 12:22:32',seg:412},{id:2,c:'MARÍA',tel:'+56 9 2222 2222',st:'in_progress',rep:'Carlos P.',cob:0,h:'2026-12-23 12:02:10'},{id:3,c:'ANDREA',st:'driver_waiting',rep:'Luis M.',cob:12000,h:'2026-12-23 11:58:41'},{id:4,c:'ROBERTO',tel:'+56 9 3333 3333',st:'completed',rep:'Carlos P.',cob:8000,h:'2026-12-23 10:15:09'},{id:5,c:'FELIPE',st:'cancelled',cob:0,h:'2026-12-22 21:40:55'},{id:6,c:'SOFÍA',st:'expired',cob:6500,h:'2026-12-22 20:11:03'}],
});
let S=nuevoEstado();
const DE=2500; // tarifa fija de ejemplo del repartidor
const edita=()=>S.rol==='owner';
const emp=()=>S.cat==='companies'; // empresa de envíos (envios.js)
const noun=()=>emp()?'empresa':S.cat==='markets'?'supermercado':'restaurante';
const nounDe=()=>emp()?'de la empresa':'del '+noun();
// Una empresa manda un paquete a un destinatario (courierWording en lib/merchant_noun.dart). Solo toca el texto, no los atributos.
const PAL={pedido:'paquete',pedidos:'paquetes',cliente:'destinatario',clientes:'destinatarios'};
const habla=x=>!emp()?x:x.replace(/>[^<]+/g,t=>t.replace(/\b(pedidos?|clientes?)\b/gi,w=>{const p=PAL[w.toLowerCase()];return w[0]===w[0].toUpperCase()?p[0].toUpperCase()+p.slice(1):p}));
const ini=()=>S.modo==='courier'&&!emp()?'solicitar':'inicio';
const sols=()=>emp()?S.env:S.sols;
const sub=p=>p.items.reduce((a,i)=>a+i.p,0);
const total=p=>sub(p)+p.envio+p.prio+p.serv+p.prop;
const SEC={inicio:['Inicio','dashboard_outlined'],pedidos:['Pedidos','receipt_long_outlined'],solicitar:['Solicitar repartidor','delivery_dining_outlined'],solicitudes:['Mis solicitudes','history_rounded'],productos:['Productos','restaurant_menu_outlined'],categorias:['Categorías','category_outlined'],horarios:['Horarios','schedule_outlined'],balance:['Balance','account_balance_wallet_outlined'],pagos:['Pagos','account_balance_outlined'],reportes:['Reportes','bar_chart_rounded'],resenas:['Reseñas','star_outline_rounded'],perfil:['Perfil','storefront_outlined'],soporte:['Soporte','support_agent_outlined']};
const GRU=[['OPERACIÓN',['inicio','pedidos','solicitar','solicitudes']],['MENÚ',['productos','categorias','horarios']],['NEGOCIO',['balance','pagos','reportes','resenas']],['CUENTA',['perfil','soporte']]];
const hay=s=>emp()?['inicio','enviar','envios','dirs','reportes','perfil','soporte'].includes(s):['enviar','envios','dirs'].includes(s)?false:S.modo==='courier'?['solicitar','solicitudes','perfil','soporte'].includes(s):s==='pagos'?S.pagos:(S.modo==='both'||!['solicitar','solicitudes'].includes(s));
const NUE=['pending','awaiting_payment','awaiting_merchant','awaiting_transfer','payment_review'],PRE=['confirmed','preparing'],LIS=['ready','searching_driver','driver_assigned'],CAM=['picked_up','delivering'];
const grupo=s=>NUE.includes(s)?'new':PRE.includes(s)?'preparing':s==='ready'?'ready':['searching_driver','driver_assigned',...CAM].includes(s)?'delivery':s==='delivered'?'done':'cancelled';
const COL={new:AM,preparing:AZ,ready:VE,delivery:MO,done:GR,cancelled:RO};
const LST={awaiting_payment:'Esperando pago QR',pending:'Nuevo',awaiting_merchant:'Nuevo',awaiting_transfer:'Pago por revisar',payment_review:'Pago por revisar',confirmed:'Confirmado',preparing:'En preparación',ready:'Listo para recoger',searching_driver:'Buscando repartidor',driver_assigned:'Repartidor asignado',picked_up:'Pedido recogido',delivering:'En camino',delivered:'Entregado',cancelled:'Cancelado'};
const LPS={pending:'Pendiente',paid:'Pagado',cancelled:'Cancelado',refunded:'Reembolsado',awaiting_receipt:'Esperando comprobante',under_review:'En revisión',rejected:'Rechazado',awaiting_merchant:'awaiting merchant'};
// Sin cuenta activa el cliente no ve Transferencia (solo Producción y fuera de Bolivia).
const sinCuenta=()=>!S.bo&&!S.ctas.some(a=>a.a);
const LPA={cash:'Efectivo',transfer:'Transferencia',mercado_pago:'Mercado Pago'};
// Reembolso: ok (hecho), pend (en proceso), falla (Mercado Pago no pudo) o no (se canceló sin reembolsar).
const esMP=p=>p.pay==='mercado_pago'&&p.ps==='paid',conRep=p=>p.st==='driver_assigned';
const REE={ok:['Reembolsado',VE],pend:['Reembolso en proceso',AZ],falla:['Reembolso con problema',RO],no:['Sin reembolso',AM]};
const hace=m=>m<1?'recién':m<60?`hace ${m} min`:`hace ${Math.floor(m/60)} h`;
const lista=()=>S.est==='vacio'?[]:S.peds;
const nuevos=()=>lista().filter(p=>NUE.includes(p.st)).length;
