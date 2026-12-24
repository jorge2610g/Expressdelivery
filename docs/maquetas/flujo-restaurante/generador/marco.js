// MARCO DE LA MAQUETA: índice, vistas y acciones. No es parte de la app.
let vista=innerWidth<821?'tel':'dos',ajuste=true,actual='B1';
const mpC=(id,r,x={})=>Object.assign(P(id),{pay:'mercado_pago',ps:r==='ok'?'refunded':'paid',st:'cancelled',mot:'Producto no disponible',reem:r,...x});
const adm=(id,v)=>()=>{S.ses='admin';if(id)S.dg=[['admP',id],...(v?[[v,id]]:[])]};
const P=id=>S.peds.find(p=>p.id===id);
const en=(sec,x={})=>()=>Object.assign(S,{ses:'dentro',sec,ped:null,edit:null,...x});
const pd=(id,dgs=[])=>()=>{const p=P(id);Object.assign(S,{ses:'dentro',sec:'pedidos',filtro:pasa(p,'active')?'active':'all',ped:id,edit:null,dg:dgs})};
const edG=(i)=>()=>{en('productos',{edit:7})();A.grupo(i)};
// [código, nombre, cómo llegar, reiniciar los casos]
const IDX=[
['A · Acceso',[['A1','Ingreso',()=>{S.ses='login'}],['A2','Olvidé mi contraseña',()=>{S.ses='login';S.v.mail='local@ejemplo.cl';A.olvide()}],['A3','Definir nueva contraseña',()=>{S.ses='clave';S.dg=[['recupera']]}],['A4','Cuenta sin acceso',()=>{S.ses='login';S.fb=SINACC}],['A5','No se pudo validar',()=>{S.ses='error'}],['A6','Cambiar contraseña',en('inicio',{dg:[['clave']]})]]],
['B · Inicio y menú',[['B1','Inicio con pedidos',en('inicio')],['B2','Inicio sin pedidos',en('inicio',{est:'vacio'})],['B3','Menú del teléfono',en('inicio',{caja:true})],['B4','Entró un pedido nuevo',()=>{en('inicio')();A.llega()}],['B5','Ajustes de impresión',en('inicio',{dg:[['impresion']]})],['B6','Acceso de administrador',en('inicio',{admin:true})],['B6b','Acceso de administrador terminado',()=>{S.ses='fin'}],['B7','Sonido de pedidos',en('inicio',{dg:[['sonidos']]})],['B8','Pedido nuevo en automático',()=>{en('inicio',{auto:true})();A.llegaP()}],['B9','Pedido visto, sin aceptar',()=>{en('inicio')();A.llega();A.verAl()}],['B10','Sonido bloqueado por el navegador',en('inicio',{bloq:true})],['B11','Asignación automática encendida',()=>{en('inicio')();A.auto();S.snk=null}]]],
['C · Pedidos',[['C1','Lista de pedidos',en('pedidos')],['C2','Lista vacía',en('pedidos',{est:'vacio'})],['C3','Efectivo · nuevo',pd('A1B2C3')],['C4','Transferencia · paso 1',pd('B7C1D2')],['C5','Transferencia · paso 2',pd('C4E8F0')],['C6','Transferencia · paso 3',pd('D2A9B1')],['C7','Transferencia · pagado',pd('E5F6A7')],['C8','Mercado Pago · sin pagar',pd('F8A0C5')],['C9','Mercado Pago · pagado',pd('C29B7D')],['C10','Listo para recoger',pd('F1A2B3')],['C11','Repartidor asignado',pd('A7D3E2')],['C12','En camino',pd('C9D0E1')],['C13','Entregado',pd('D4F5A6')],['C14','Cancelado',pd('B1B2B3')],['C15','Imprimir boleta',pd('C29B7D',[['boleta','C29B7D']])],['C16','El repartidor confirmó el pago',()=>{pd('A7D3E2')();Object.assign(P('A7D3E2'),{st:'delivering',pagoOk:true})}],['C17','Cambiar forma de pago',pd('F1A2B3',[['cambia','F1A2B3']])],['C18','Automática · en preparación',()=>{pd('C29B7D')();A.auto();S.snk=null}],['C19','Manual · en preparación',()=>{pd('C29B7D')();P('C29B7D').st='preparing'}],['C20','Cancelar con motivo',pd('C29B7D',[['cancelaP','C29B7D']])],['C21','Cancelado y reembolsado solo',()=>{pd('C29B7D')();mpC('C29B7D','ok');S.filtro='all'}],['C22','Chat con el cliente',()=>{pd('C29B7D',[['chatC','C29B7D']])();P('C29B7D').chat=[['cl','Hola, ¿puede ir sin ají?'],['yo','Claro, ya le aviso a cocina.']]}],['C23','Con repartidor · ¿reembolsar?',()=>{pd('A7D3E2',[['reemb','A7D3E2']])();S.mot='Producto no disponible'}],['C24','Cancelado sin reembolso',()=>{pd('A7D3E2')();mpC('A7D3E2','no');S.filtro='all'}],['C25','Reembolso con problema',()=>{pd('C29B7D')();mpC('C29B7D','falla');S.filtro='all'}],['C26','Transferencia por devolver',()=>{pd('E5F6A7')();Object.assign(P('E5F6A7'),{st:'cancelled',ps:'cancelled',mot:'Producto no disponible',dev:true});S.filtro='all'}]]],
['D · Repartidor propio',[['D1','Solicitar repartidor',en('solicitar')],['D2','Con dirección y monto',()=>{en('solicitar',{dest:true})();S.v.monto='9500';S.v.con='20000'}],['D3','Mapa grande',en('solicitar',{dest:true,dg:[['mapa']]})],['D4','Mis solicitudes',en('solicitudes')],['D5','Mapa en vivo y chat',en('solicitudes',{dg:[['vivo',2]]})],['D6','Detalles de una entrega',en('solicitudes',{rf:'all',dg:[['detSol',4]]})],['D7','Sin solicitudes',en('solicitudes',{est:'vacio'})],['D8','Compartir seguimiento',en('solicitudes',{dg:[['comparte',2]]})],['D9','Cliente · va al local',()=>{S.ses='cliente';S.cli=0}],['D10','Cliente · en camino',()=>{S.ses='cliente';S.cli=2}],['D11','Cliente · entregado',()=>{S.ses='cliente';S.cli=3}]]],
['E · Menú del local',[['E1','Productos',en('productos')],['E2','Sin productos',en('productos',{est:'vacio'})],['E3','Nuevo producto',en('productos',{dg:[['nuevoProd']]})],['E4','Editar producto',en('productos',{edit:7})],['E5','Con descuento',()=>{en('productos',{edit:7})();S.v.pd='7500'}],['E6','Grupo de opciones',edG(2)],['E7','Categorías',en('categorias')],['E8','Editar categoría',()=>{en('categorias')();A.cat(0)}],['E9','Horarios',en('horarios')],['E10','Editar un día',en('horarios',{hd:'vie'})]]],
['F · Negocio',[['F1','Balance con deuda',en('balance')],['F2','Balance al día',()=>{en('balance')();S.cortes=S.cortes.filter(c=>c.e==='paid')}],['F2b','Balance en Bolivia: subir QR',en('balance',{bo:true})],['F2c','Balance en Bolivia: con QR',en('balance',{bo:true,qrBo:true})],['F3','Pagar a Express',en('balance',{dg:[['informa','0']]})],['F4','Pagos',en('pagos')],['F5','Pagos sin Mercado Pago',en('pagos',{mp:false})],['F6','Cuenta bancaria',en('pagos',{dg:[['cuenta','0']]})],['F7','Mensaje rápido',en('pagos',{dg:[['msj','-1']]})],['F8','Reportes',en('reportes')],['F9','Reseñas',en('resenas')]]],
['G · Cuenta',[['G1','Perfil',en('perfil')],['G2','Perfil de supermercado',en('perfil',{cat:'markets'})],['G3','Perfil solo repartidor',en('perfil',{modo:'courier'})],['G4','Soporte',en('soporte')]]],
['H · Menú propio del local',[['H1','Comparte tu menú',en('perfil',{dg:[['enlace']]})],['H2','El cliente abre el enlace',()=>{S.ses='menu'}],['H3','Con productos elegidos',()=>{S.ses='menu';S.car={0:2,6:1}}],['H4','Ver el pedido',()=>{S.ses='menu';S.car={0:2,6:1};S.dg=[['carro']]}],['H5','Información del local',()=>{S.ses='menu';S.dg=[['infoL']]}],['H6','Confirmar pedido',()=>{ejem()}],['H7','Sigue su pedido · efectivo',()=>{ejem();A.envia('cash')}],['H8','Sigue su pedido · transferencia',()=>{ejem();A.envia('transfer');P(S.mio).st='awaiting_transfer'}],['H9','Falta pagar Mercado Pago',()=>{ejem();A.envia('mercado_pago')}],['H10','El pedido llega al panel',()=>{ejem();A.envia('cash');Object.assign(S,{ses:'dentro',sec:'pedidos',ped:null})}],['H11','Local cerrado',()=>{S.ses='menu';S.abierto=false}],['H12','Entrar para pedir',()=>{S.ses='entra';S.car={0:2,6:1}}],['H13','Cancelado y reembolsado',()=>{ejem();A.envia('mercado_pago');mpC(S.mio,'ok')}],['H14','Cancelado sin reembolso',()=>{ejem();A.envia('mercado_pago');mpC(S.mio,'no')}]]],
['I · Panel admin',[['I1','Aviso y lista de pedidos',()=>{adm()();mpC('A7D3E2','no');mpC('C29B7D','falla')}],['I2','Pedido abierto',adm('C29B7D')],['I3','Cancelar · ¿reembolsar?',adm('C29B7D','admC')],['I4','Cancelar uno ya retirado',()=>{Object.assign(P('C9D0E1'),{pay:'mercado_pago',ps:'paid'});adm('C9D0E1','admC')()}],['I5','Sin reembolso · reembolsar ahora',()=>{mpC('A7D3E2','no');adm('A7D3E2')()}]]],
['J · Empresa de envíos',[['J1','Inicio',je('inicio')],['J2','Inicio sin envíos',je('inicio',{est:'vacio'})],['J3','Nuevo envío',je('enviar')],['J4','Nuevo envío completo',()=>{je('enviar')();llenaE();S.baja='.tel [data-b=res]'}],['J5','Recoger en otra dirección',()=>{je('enviar',{ori:'otra'})();Object.assign(S.v,{eo_dir:'Calle Nicolás Suárez 118, Trinidad',eo_con:'Roberto Áñez Justiniano',eo_tel:'+591 763 20418'})}],['J6','Cobrar el valor del paquete',()=>{je('enviar')();llenaE();S.valor=true;S.paga='des';S.v.ev='180';S.baja='[data-b=p5]'}],['J7','Mis envíos',je('envios')],['J8','Mapa en vivo y chat',je('envios',{dg:[['vivo','EN-1040']]})],['J9','Detalle entregado con foto',je('envios',{rf:'all',dg:[['detE','EN-1038']]})],['J10','Direcciones de recogida',je('dirs')],['J11','Editar dirección',je('dirs',{dg:[['dirE','1']]})],['J12','Reportes',je('reportes')],['J13','Perfil',je('perfil')],['J14','Lo que ve el destinatario',()=>{modoEmp();S.ses='cliente';S.cli=2}],['J15','Menú del teléfono',je('inicio',{caja:true})]]]];
function je(sec,x){return()=>{modoEmp();en(sec,x)()}}
const ejem=()=>{S.ses='pide';S.cuentaC=true;S.car={0:2,6:1}};
const BASE=()=>{const n=nuevoEstado();S=n;S.ses='dentro'};
const salta=c=>{for(const[,l]of IDX)for(const x of l)if(x[0]===c){BASE();actual=c;x[2]();S.dg=structuredClone(S.dg);return}};
const sello=(t,a)=>{S.snk={t,a};clearTimeout(sello.t);sello.t=setTimeout(()=>{S.snk=null;pinta()},4200)};
const cierra=()=>{S.dg.pop();S.fbc='';S.adj=false;S.ca=undefined;S.hall=null};
const SINACC='Esta cuenta no tiene acceso de restaurante.';
const A={
 manda(...t){cierra();sello(t.join(':'))},verMenu(){S.dg=[];S.ses='menu'},mpg(k){S.mpg=k},carM(i,d){S.car[i]=Math.max(0,(S.car[i]||0)+ +d)},
 envia(k){if(!nC())return sello('Agrega productos del menú.');S.fb='';const id='9C'+(41+S.peds.length)+'F1';S.peds.unshift(ped(id,{cash:'pending',transfer:'awaiting_merchant',mercado_pago:'awaiting_payment'}[k],k,k==='transfer'?'awaiting_merchant':'pending','Camila Reyes',0,carro().map(([p,n])=>it(n,p.t,p.p*n)),{dir:'Barros Arana 123, Iquique'}));S.mio=S.ped=id;S.car={};S.ses='sigue'},
 entraC(){S.cuentaC=true;S.ses=nC()?'pide':'menu'},saleC(){S.dg=[];S.cuentaC=false;S.mio=null;S.ses='menu'},
 sube(){Object.assign(P(S.mio),{st:'payment_review',ps:'under_review',comp:true});sello('Comprobante enviado al local.')},pagaMP(){Object.assign(P(S.mio),{st:'confirmed',ps:'paid'});sello('Pago confirmado.')},
 google(){S.fb='';S.ses='dentro';S.sec=ini()},
 x:cierra,nada(){},ok:(...t)=>sello(t.join(':')),
 ir(s){Object.assign(S,{sec:s,ped:null,edit:null,caja:false,dg:[]})},ses(x){S.ses=x;S.dg=[]},
 entrar(){if(!val('mail').includes('@')||val('clave').length<8){S.fb='Ingresa un correo válido y una contraseña de al menos 8 caracteres.';return}S.fb='';S.ses='dentro';S.sec=ini()},
 olvide(){S.fb=val('mail').includes('@')?'Si el correo está registrado, te enviamos un enlace para cambiar la contraseña.':'Escribe tu correo para enviarte el enlace.'},
 ver(){S.ver=!S.ver},salir(){Object.assign(S,{ses:'login',dg:[],caja:false,admin:false,fb:''})},
 clave(){const a=val('n1'),b=val('n2');if(a.length<8)S.fbc='La contraseña debe tener al menos 8 caracteres.';else if(a!==b)S.fbc='Las contraseñas no coinciden.';else{cierra();S.ses='dentro';delete S.v.n1;delete S.v.n2;sello('Contraseña actualizada.')}},
 caja(){S.caja=!S.caja},abrir(){S.abierto=!S.abierto},sonido(){S.sonido=!S.sonido;if(!S.sonido)calla()},son(k){S.son=k;suena(k)},oir(k){suena(k)},desbloq(){S.bloq=false},
 aceptaAl(){const id=S.alr.shift(),p=P(id);calla();if(p.pay==='transfer'&&p.st==='awaiting_merchant'){Object.assign(S,{sec:'pedidos',filtro:'active',ped:id,edit:null});return}if(['pending','confirmed'].includes(p.st))p.st=S.auto?'preparing':'confirmed';if(S.imp==='ask')S.dg.push(['pregunta',id]);if(S.imp==='auto')S.dg.push(['boleta',id])},
 mot(...m){S.mot=m.join(':');S.fbc=''},noAl(){const id=S.alr[0];A.verAl();A.dg('cancelaP',id)},
 cancelaP(id){const m=S.mot==='Otro motivo'?val('mo').trim():S.mot;if(!m){S.fbc=S.mot?'Escribe el motivo.':'Elige un motivo.';return}const p=P(id);if(esMP(p)&&conRep(p)){S.fbc='';S.dg.push(['reemb',id]);return}A.fin(id,esMP(p)?'ok':'')},
 fin(id,r){const p=P(id),m=S.mot==='Otro motivo'?val('mo').trim():S.mot;S.dg=S.dg.filter(d=>!['reemb','cancelaP'].includes(d[0]));S.fbc='';Object.assign(p,r?{reem:r,ps:r==='ok'?'refunded':'paid'}:{dev:p.ps==='paid',ps:'cancelled'},{mot:m,st:'cancelled',por:'local'});S.alr=S.alr.filter(x=>x!==id);S.pausa=false;S.mot='';delete S.v.mo;S.filtro='all';sello(r==='ok'?`Pedido cancelado. Devolvimos ${$m(total(p))} a ${p.cli}.`:r==='no'?'Pedido cancelado sin reembolso. Avisamos al cliente y a Express.':'Pedido cancelado. Avisamos al cliente con el motivo.')},
 reembA(id){const p=P(id);S.dg=S.dg.filter(d=>d[0]!=='reembA');Object.assign(p,{reem:'ok',ps:'refunded'});sello(`Reembolso hecho: ${$m(total(p))} a ${p.cli}.`)},
 admFin(id,r){const m=val('am').trim(),p=P(id);if(!m){S.fbc='Escribe el motivo.';return}S.dg=[];S.fbc='';delete S.v.am;Object.assign(p,r?{reem:r,ps:r==='ok'?'refunded':'paid'}:{dev:p.ps==='paid',ps:'cancelled'},{mot:m,st:'cancelled',por:'admin'});sello(r==='ok'?`Pedido cancelado y ${$m(total(p))} reembolsados.`:r==='no'?'Pedido cancelado sin reembolso.':'Pedido cancelado.')},
 chatK(){const t=val('ck').trim();if(t){P(S.mio).chat.push(['cl',t]);S.v.ck=''}},
 chatC(id){const t=val('cc').trim();if(t){P(id).chat.push(['yo',t]);S.v.cc=''}},
 verAl(){calla();S.pausa=true;Object.assign(S,{sec:'pedidos',filtro:'active',ped:S.alr[0],edit:null})},sigueAl(){S.pausa=false},reintentar(){S.est='normal'},
 t(k){S[k]=S[k]===undefined?false:!S[k]},filtro(k){S.filtro=k;S.ped=null},ped(id){if(S.sec!=='pedidos'){S.sec='pedidos';S.filtro=pasa(P(id),'active')?'active':'all'}S.ped=id},cierraPed(){S.ped=null},
 dg(...a){S.dg.push(a)},
 llega(){const id=['3E7C91','8AD204','6F19BC'][S.lleg=((S.lleg??-1)+1)%3];if(!P(id))S.peds.unshift(ped(id,'pending','cash','pending','Camila Reyes',0,[it(1,'Pollo 1/2 a la leña',10900)]));S.pausa=false;if(!S.alr.includes(id))S.alr.push(id)},
 llegaP(){A.llega();Object.assign(P(S.alr[S.alr.length-1]),{pay:'mercado_pago',ps:'paid',st:S.auto?'preparing':'confirmed'})},
 estado(id,s){const p=P(id);p.st=s==='confirmed'&&S.auto?'preparing':s;S.alr=S.alr.filter(x=>x!==id);if(s==='cancelled')p.ps='cancelled'},
 enviaBanco(id){Object.assign(P(id),{st:'awaiting_transfer',ps:'awaiting_receipt',banco:true})},otraCta(){S.ci++},
 revisa(id,k){Object.assign(P(id),k==='1'?{st:'preparing',ps:'paid',comp:true}:{st:'awaiting_transfer',ps:'rejected',comp:false})},
 auto(){S.auto=!S.auto;if(S.auto)for(const p of S.peds)if(p.st==='confirmed')p.st='preparing';sello(S.auto?'Asignación automática encendida.':'Asignación manual: tú aceptas y tú buscas repartidor.')},
 cambia(id){const p=P(id);cierra();if(p.pay==='cash'){p.pay='transfer';p.ps='awaiting_receipt'}else{p.pay='cash';p.ps='pending'}},
 avanza(){if(emp())return avanzaE();const p=P(S.ped);if(!p)return sello('Abre un pedido primero.');const s={...(S.auto&&{preparing:'searching_driver'}),awaiting_payment:S.auto?'preparing':'confirmed',awaiting_transfer:'payment_review',ready:'searching_driver',searching_driver:'driver_assigned',driver_assigned:'delivering',delivering:'delivered'}[p.st];if(!s)return sello('Ahora le toca al local.');if(s==='delivering')p.pagoOk=true;if(p.st==='awaiting_payment')p.ps='paid';p.st=s;if(s==='payment_review'){p.ps='under_review';p.comp=true}if(s==='delivered')p.ps='paid'},
 imp(m){S.imp=m},papel(w){S.papel=+w},kind(k){S.kind=k;S.hall=null},busca(){S.hall=true},elige(n){S.impr=[n,KIN[S.kind][0]];sello('Impresora elegida: '+n)},impQ(){S.impr=null},
 ip(){const v=val('ip').trim();if(!/^\d+(\.\d+){3}$/.test(v))return sello('Escribe la dirección que imprime tu impresora, por ejemplo 192.168.1.50.');S.impr=['Impresora '+v,KIN.network[0]]},
 punto(){S.dest=true;if(!val('dest'))delete S.v.dest},cobra(k){S.cobra=k==='1'},cp(k){S.cp=k},prep(m){S.prep=+m},
 pide(){if(!S.dest)return sello('Elige la dirección de entrega en el mapa.');const m=+val('monto').replace(/\D/g,''),c=+val('con').replace(/\D/g,'');if(!val('cn').trim())return sello('Escribe el nombre del cliente.');if(S.cobra&&!m)return sello('Escribe el monto del pedido a cobrar.');if(S.cobra&&S.cp==='cash'&&c&&c<m+DE)return sello(`El cliente debe pagar con al menos ${$m(m+DE)} (pedido + delivery).`);S.sols.unshift({id:Date.now(),c:val('cn'),tel:val('ct'),st:'searching',cob:S.cobra?m:0,h:'2026-12-23 14:05:00',seg:600});for(const k of['dest','monto','con','cn','nr'])delete S.v[k];S.dest=false;S.sec='solicitudes';S.rf='active';sello('Solicitud enviada. Estamos buscando un repartidor.')},
 rf(k){S.rf=k},solX(id){sols().find(r=>r.id==id).st='cancelled';cierra()},chatR(...q){S.chat.push(q.join(':'))},chatE(){const t=val('vm').trim();if(t){S.chat.push(t);S.v.vm=''}},
 pf(k){S.pf=k},disp(i){const p=S.prods[S.prods.findIndex(x=>x.i==i)];p.a=!p.a},prod(i){S.edit=+i;for(const k of['pn','pp','pd','pc','pdes','pet','pf'])delete S.v[k]},cierraEd(){S.edit=null},
 nuevoProd(){for(const k of['np1','np2','np3','npf'])delete S.v[k];S.npa=true;S.dg.push(['nuevoProd'])},
 prodG(){const n=val('np1').trim(),p=+val('np3');if(n.length<2||!(p>=0)||!val('np3'))return sello('Completa el nombre y un precio válido.');S.prods.push({i:Date.now(),t:n,p,n:0,a:S.npa!==false});cierra()},
 guardaEd(){const p=S.prods.find(x=>x.i===S.edit),n=val('pn',p.t).trim(),v=+val('pp',p.p),d=val('pd');if(n.length<2||!(v>=0))return sello('Completa el nombre y un precio válido.');if(d&&!(+d<v))return sello('El precio con descuento debe ser menor al precio normal.');p.t=n;p.p=v;p.a=S.disp;S.edit=null},
 sinFechas(){S.fechas=false},conFechas(){S.fechas=true;cierra()},recQ(i){S.recs.splice(i,1)},recM(){S.dg.push(['recM'])},recA(i){S.recs.push(S.prods.find(p=>p.i==i).t);cierra()},
 img(id,k){if(k==='1')S.v[id]='1';else delete S.v[id]},
 limpiaG(){for(const k in S.v)if(/^g(n|mi|ma|o\d+|p\d+)$/.test(k))delete S.v[k]},
 grupo(i){A.limpiaG();S.gi=+i;S.g=S.gi<0?{t:'',req:false,min:0,max:1,op:[['',0,1]]}:structuredClone(S.grupos[S.gi]);S.dg.push(['grupo'])},
 lee(){S.g.op.forEach((o,i)=>{o[0]=val('go'+i,o[0]);o[1]=+val('gp'+i,o[1])||0});S.g.t=val('gn',S.g.t);S.g.min=+val('gmi',S.g.min)||0;S.g.max=+val('gma',S.g.max)||0;A.limpiaG()},
 greq(k){A.lee();S.g.req=k==='1';if(S.g.req&&S.g.min<1)S.g.min=1},gop(i){A.lee();S.g.op[i][2]=S.g.op[i][2]?0:1},gopQ(i){A.lee();S.g.op.splice(i,1)},gopM(){A.lee();S.g.op.push(['',0,1])},
 grupoG(){A.lee();const g=S.g;g.op=g.op.filter(o=>o[0]);S.fbc=!g.t.trim()?'Escribe el nombre del grupo.':g.max<1||g.min>g.max?'El máximo debe ser al menos 1 y no menor que el mínimo.':!g.op.length?'Agrega al menos una opción.':g.op.filter(o=>o[2]).length<g.min?'Hay menos opciones disponibles que el mínimo exigido.':'';if(S.fbc)return;S.gi<0?S.grupos.push(g):S.grupos[S.gi]=g;cierra()},
 grupoX(){S.grupos.splice(S.gi,1);cierra()},
 catA(i){S.cats[i].a=!S.cats[i].a},catM(i,d){i=+i;const j=i+ +d;if(j<0||j>=S.cats.length)return;[S.cats[i],S.cats[j]]=[S.cats[j],S.cats[i]]},
 cat(i){S.gi=+i;S.v.kn=i<0?'':S.cats[i].t;delete S.v.kf;S.dg.push(['cat'])},catG(){const n=val('kn').trim();if(!n)return;S.gi<0?S.cats.push({t:n,n:0,a:true}):S.cats[S.gi].t=n;cierra()},
 dia(k){S.hd=S.hd===k?null:k},diaA(k){S.hor[k]=S.hor[k].length?[]:[['09:00','22:00']]},trQ(k,i){S.hor[k].splice(i,1)},trM(k){S.hor[k].push(['18:00','22:00'])},trC(k){for(const d in S.hor)S.hor[d]=structuredClone(S.hor[k]);sello(`Horario de ${DIA.find(d=>d[0]===k)[1]} copiado a los demás días.`)},
 hmas(k,i,j,d){const[a,b]=S.hor[k][i][j].split(':'),m=Math.max(360,Math.min(1439,+a*60+ +b+ +d));S.hor[k][i][j]=`${String(Math.floor(m/60)).padStart(2,'0')}:${String(m%60).padStart(2,'0')}`},
 qrOk(){S.qrBo=true;cierra();pinta();sello('QR guardado. Express te pagará ahí.')},
 informa(i){if(!S.adj)return sello('Adjunta el comprobante.');if(val('ir').trim().length<4)return sello('Indica una referencia de al menos 4 caracteres.');S.cortes[i].e='under_review';delete S.v.ir;cierra();sello('Pago informado; esperando confirmación de Express.')},
 met(k){const n=!S[k];if(!n&&!S[k==='mTrans'?'mEfe':'mTrans'])return sello('Deja al menos un método de pago activo.');S[k]=n;sello('Métodos de pago guardados.')},
 mpOn(){if(!val('tok').trim())return sello('Pega el Access Token de tu cuenta de Mercado Pago.');delete S.v.tok;S.mp=true;S.mpCambia=false;sello('Mercado Pago conectado.')},mpOff(){S.mp=false;cierra();sello('Mercado Pago desconectado.')},
 ca(i){S.ca=!(S.ca??(S.ctas[i]?S.ctas[i].a:true))},
 cuentaG(i){const a=S.ctas[i]||{},n={t:val('c1',a.t),tipo:val('c2',a.tipo),num:val('c3',a.num),tit:val('c4',a.tit),rut:val('c5',a.rut),mail:val('c6',a.mail),a:S.ca??a.a??true};if(!n.t){S.fbc='Campo obligatorio';return}i<0?S.ctas.push(n):S.ctas[i]=n;cierra();sello('Cuenta guardada.')},
 msjG(i){const t=val('mj',S.msjs[i]||'').trim();if(!t)return sello('Escribe el mensaje.');i<0?S.msjs.push(t):S.msjs[i]=t;cierra();sello('Mensaje guardado.')},
 borra(k,i){(k==='cuenta'?S.ctas:S.msjs).splice(i,1);cierra();sello(k==='cuenta'?'Cuenta eliminada.':'Mensaje eliminado.')},
 dias(d){S.dias=+d},grp(k){S.grp=k},sopE(){const t=val('sm').trim();if(t){S.sop.push(['yo',t]);S.v.sm=''}},
 // marco
 vista(v){vista=v},ajuste(){ajuste=!ajuste},indice(){document.getElementById('marco').classList.toggle('idx')},salta(c){salta(c);document.getElementById('marco').classList.remove('idx')},
};
Object.assign(A,ACCE);
const abreV=A.dg;A.dg=(...a)=>{const K={dirE:['d1','d2','d3','d4'],cancelaP:['mo'],chatC:['cc'],cuenta:['c0','c1','c2','c3','c4','c5','c6'],msj:['mj'],clave:['n1','n2'],informa:['ir']}[a[0]]||[];for(const k of K)delete S.v[k];S.ca=undefined;S.fbc='';S.mot='';abreV(...a)};

// Repite el sonido elegido mientras haya un pedido sin aceptar.
const AU={};let voz=null,bucle=false,turno=0;
const calla=()=>{turno++;bucle=false;if(voz){try{voz.stop()}catch{}voz=null}};
const suena=async(k,rep)=>{calla();const yo=turno;bucle=!!rep;try{const c=AU.c||(AU.c=new AudioContext());c.resume();AU[k]=AU[k]||await c.decodeAudioData(Uint8Array.from(atob(SON[k]),x=>x.charCodeAt(0)).buffer);if(yo!==turno)return;const s=c.createBufferSource();s.buffer=AU[k];s.loop=!!rep;s.connect(c.destination);s.start();voz=s}catch{}};
const vigila=()=>{const q=S.ses==='dentro'&&S.sonido&&S.alr.length&&!S.pausa;if(q&&!bucle)suena(S.son,true);if(!q&&bucle)calla()};
const pantalla=()=>{let x;LOCAL=emp()?'Envíos Rápidos Trinidad':'La Brasa Iquique';
 if(S.ses!=='dentro')x=S.est==='carga'?esq('detail'):ACC[S.ses]();
 else if(S.edit!==null&&S.sec==='productos')x=editor();
 else{if(!hay(S.sec))S.sec=ini();
  const cu=S.est==='carga'?esq({solicitar:'detail',solicitudes:'cards',pagos:'wallet',soporte:'chat',perfil:S.modo==='courier'?'form':'list',enviar:'detail',envios:'cards'}[S.sec]||'list'):S.est==='error'?falla(S.sec==='inicio'?`No se pudo cargar ${emp()?'la empresa':'el '+noun()}.`:'No se pudo completar la acción. Intenta de nuevo.'):PAN[S.sec]();
  const p=!W&&S.sec==='pedidos'&&S.ped&&S.est==='normal'&&P(S.ped);
  x=p?`<div class="col">${aviso()}<div class="col" style="height:auto;flex:1;min-height:0">${detalle(p)}</div></div>`:W?lado()+`<div class="col">${aviso()}${arriba()}${cu}</div>`:`<div class="col">${arriba()}${aviso()}${cu}</div>`+(S.caja?`<div class="capa izq" data-cierra="caja">${lado(1)}</div>`:'')}
 if(S.ses!=='dentro')x=`<div class="col">${x}</div>`;
 const d=S.alr.length&&!S.pausa&&S.ses==='dentro'?['alarma']:S.dg[S.dg.length-1];
 return x+(d?VEN[d[0]](...d.slice(1)):'')+(S.snk?`<div class="snk" role="status"><span>${h(S.snk.t)}</span></div>`:'')};
const TAM={web:[1280,800],tel:[360,740]};
const sgm=(a,ops,v)=>`<span class="sg">${ops.map(([k,t])=>`<button aria-pressed="${k===v}"${act(a+':'+k)}>${t}</button>`).join('')}</span>`;
const caso=(k,t,ops)=>`<label class="op">${t}<select data-caso="${k}">${ops.map(([v,n])=>`<option value="${v}"${String(S[k])===String(v)?' selected':''}>${n}</option>`).join('')}</select></label>`;
const cabecera=()=>`<button class="men"${act('indice')}>Pantallas</button><h1>Maqueta de restaurante</h1>${sgm('vista',[['web','Web'],['tel','Teléfono'],['dos','Las dos']],vista)}${vista!=='tel'?`<span class="sg"><button aria-pressed="${!ajuste}"${act('ajuste')}>Tamaño real</button></span>`:''}<span class="sg">${emp()?'':`<button${act('llega')}>Simular pedido nuevo</button><button${act('llegaP')}>Simular pedido pagado</button>`}<button${act('avanza')}>Simular el otro lado</button></span>`;
const indice=()=>`<p class="nota">Lo que tocas en una vista cambia en la otra: es el mismo portal.</p>${IDX.map(([t,l])=>`<h2>${t}</h2>${l.map(([c,n])=>`<button class="p" aria-current="${c===actual}"${act('salta:'+c)}><b>${c}</b>${n}</button>`).join('')}`).join('')}<h2>Casos</h2>${caso('est','Estado de la pantalla',[['normal','Con datos'],['vacio','Vacía'],['carga','Cargando'],['error','Con error']])}${caso('modo','Qué tiene el local',[['both','Menú y repartidor propio'],['menu','Solo menú'],['courier','Solo repartidor']])}${caso('rol','Quién entra',[['owner','Dueño o encargado'],['staff','Personal (solo mira)']])}${caso('cat','Tipo de comercio',[['restaurants','Restaurante'],['markets','Supermercado'],['companies','Empresa de envíos']])}${caso('pagos','Sección Pagos',[['true','Encendida'],['false','Apagada']])}${caso('mpdisp','Mercado Pago en la zona',[['true','Disponible'],['false','No disponible']])}${caso('zefe','Efectivo en la zona',[['true','Disponible'],['false','No disponible']])}${caso('varios','Locales de la cuenta',[['false','Uno'],['true','Varios']])}<p class="nota">Datos de ejemplo. El mapa está dibujado; en la app es Mapbox.</p>`;
const M=document.getElementById('marco');
M.innerHTML='<header id="cab"></header><nav id="ind" aria-label="Pantallas"></nav><main id="esc"></main>';
const [cab,ind,esc]=['cab','ind','esc'].map(i=>document.getElementById(i));
const escala=v=>{const an=esc.clientWidth-(innerWidth<821?20:32),al=esc.clientHeight-62,[w,hh]=TAM[v];if(v==='tel')return Math.min(1.1,(an-14)/w,Math.max(vista==='dos'?.7:.8,(al-14)/hh));if(!ajuste)return 1;return Math.min(1,((vista==='dos'&&an>900?an-18-(TAM.tel[0]*escala('tel')+14):an)-14)/w)};
let ult='';
const pinta=()=>{
 const pos={};for(const e of esc.querySelectorAll('[data-k]'))pos[e.closest('.m').dataset.v+e.dataset.k]=[e.scrollTop,e.scrollLeft];
 const f=document.activeElement,fi=f&&f.closest('.m')&&f.id?[f.id,f.selectionStart,f.selectionEnd]:null;
 const vs=vista==='dos'?['web','tel']:[vista],it=ind.scrollTop,ex=esc.scrollTop,ey=esc.scrollLeft;
 cab.innerHTML=cabecera();ind.innerHTML=indice();ind.scrollTop=it;
 esc.style.flexWrap=vista==='dos'&&esc.clientWidth<=930?'wrap':'nowrap';
 esc.innerHTML=vs.map(v=>{W=v==='web';const z=escala(v),w=TAM[v][0],hh=v==='web'?Math.min(1150,Math.max(800,Math.floor((esc.clientHeight-62)/z))):TAM.tel[1];return `<section class="vista"><p>${W?'Web · 1280 px':'Teléfono · 360 px'}</p><div class="caja" style="width:${w*z+14}px;height:${hh*z+14}px"><div class="m ${v}" data-v="${v}" style="width:${w}px;height:${hh}px;transform:translate(7px,7px) scale(${z})">${pantalla().replaceAll('id="@',`id="${v}-`)}</div></div></section>`}).join('');
 const cl=[S.ses,S.sec,S.edit,S.ped].join();for(const e of esc.querySelectorAll('[data-k]')){const p=pos[e.closest('.m').dataset.v+e.dataset.k];if(p&&(cl===ult||e.dataset.k!=='pag')){e.scrollTop=p[0];e.scrollLeft=p[1]}if(['sop','viv'].includes(e.dataset.k))e.scrollTop=1e6}
 if(S.baja){for(const e of esc.querySelectorAll(S.baja)){const p=e.closest('[data-k=pag]'),a=p.getBoundingClientRect();p.scrollTop+=(e.getBoundingClientRect().top-a.top)*p.clientHeight/a.height-12}S.baja=''}
 ult=cl;esc.scrollTop=ex;esc.scrollLeft=ey;
 if(fi){const e=document.getElementById(fi[0]);if(e){e.focus({preventScroll:true});try{e.setSelectionRange(fi[1],fi[2])}catch{}}}};
document.addEventListener('click',e=>{const b=e.target.closest('[data-a]'),c=e.target.closest('.capa');
 if(b){if(b.disabled)return;const[a,...r]=b.dataset.a.split(':');A[a](...r);pinta();vigila();return}
 if(c&&e.target===c&&S.dg[S.dg.length-1]?.[0]!=='recupera'){if(c.dataset.cierra==='caja')S.caja=false;else cierra();pinta()}});
document.addEventListener('input',e=>{const t=e.target;
 if(t.dataset.caso){const v=t.value;const era=emp();S[t.dataset.caso]=v==='true'?true:v==='false'?false:v;if(emp())modoEmp();else if(era){S.modo='both';S.sop=nuevoEstado().sop}pinta();return}
 const k=t.dataset.f;if(!k)return;S.v[k]=t.value;if(k==='dest')S.dest=t.value.trim().length>=3;
 if(t.dataset.live)pinta();else for(const o of document.querySelectorAll(`[data-f="${k}"]`))if(o!==t)o.value=t.value});
document.addEventListener('keydown',e=>{if(e.key==='Enter'){const k=e.target.dataset?.f,a={sm:'sopE',vm:'chatE',clave:'entrar'}[k];if(a){A[a]();pinta()}}if(e.key==='Escape'&&(S.dg.length||S.caja)){S.dg.length?cierra():S.caja=false;pinta()}});
let arr=null;document.addEventListener('dragstart',e=>{const c=e.target.closest?.('[data-cat]');if(c)arr=+c.dataset.cat});
document.addEventListener('dragover',e=>{if(arr!==null&&e.target.closest('[data-cat]'))e.preventDefault()});
document.addEventListener('drop',e=>{const c=e.target.closest('[data-cat]');if(c&&arr!==null){e.preventDefault();const[x]=S.cats.splice(arr,1);S.cats.splice(+c.dataset.cat,0,x);pinta()}arr=null});
new ResizeObserver(()=>pinta()).observe(M);
const deHash=()=>{const c=location.hash.slice(1).toUpperCase();salta(IDX.some(g=>g[1].some(x=>x[0]===c))?c:'B1')};
addEventListener('hashchange',()=>{deHash();pinta()});
deHash();pinta();
