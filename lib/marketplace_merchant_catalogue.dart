import 'package:flutter/material.dart';
import 'design/express_skeleton.dart';
import 'friendly_app_error.dart';
import 'core/runtime_channel.dart';
import 'core/supabase_client.dart';
import 'money_format.dart';
import 'design/express_tokens.dart';
import 'restaurant_image_upload_field.dart';
import 'restaurant_product_editor.dart';
import 'services/express_service.dart';
import 'restaurant_ui.dart';

class MarketplaceMerchantCataloguePage extends StatefulWidget {
 const MarketplaceMerchantCataloguePage({super.key,required this.merchantId,
 required this.merchantName,this.debugState,this.embedded=false,this.service});
 final String merchantId,merchantName;
 /// true dentro del portal: el interruptor Abierto/Cerrado vive en la barra superior.
 final bool embedded;
 /// Solo para capturas sin red.
 final Map<String,dynamic>? debugState;
 final ExpressService? service;
 @override State<MarketplaceMerchantCataloguePage> createState()=>
 _MarketplaceMerchantCataloguePageState();
}
class _MarketplaceMerchantCataloguePageState
 extends State<MarketplaceMerchantCataloguePage> {
 late Future<Map<String,dynamic>> future;
 bool saving=false;
 bool _opening=false;
 String _query='';
 String _filter='all';
 @override void initState(){super.initState();_refresh();}
 void _refresh(){
   if(widget.debugState!=null){future=Future.value(widget.debugState!);return;}
   future=()async{
     final raw=await supabase.rpc('marketplace_merchant_manage_state',params:{
       'p_merchant_id':widget.merchantId,
       'p_channel':ExpressRuntimeChannel.name,
     });
     return raw is Map?Map<String,dynamic>.from(raw):<String,dynamic>{};
   }();
 }
 Future<void> _setOpen(bool open)async{
   if(saving)return;setState(()=>saving=true);
   try{
     await supabase.rpc('marketplace_merchant_set_open',params:{
       'p_merchant_id':widget.merchantId,'p_open':open,
       'p_channel':ExpressRuntimeChannel.name,
     });
     if(mounted)setState(_refresh);
   }catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(
     SnackBar(content:Text(friendlyActionError('No se pudo cambiar el estado', e))));}
   finally{if(mounted)setState(()=>saving=false);}
 }
 /// Con el interruptor encendido «Nuevo producto» y el lápiz abren el editor
 /// completo; si está apagado (o falla la consulta) sigue el diálogo de siempre.
 Future<bool> _openFullEditor(Map<String,dynamic>? item)async{
   if(widget.debugState!=null)return false;
   final data=await (widget.service??ExpressService())
     .marketplaceProductEditorGet(widget.merchantId,item?['id']?.toString());
   if(data['feature_enabled']!=true||!mounted)return false;
   if(item==null&&((data['categories'] as List?)??const []).isEmpty){
     ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
       content:Text('Crea una categoría antes de subir el primer producto.')));
     return true;
   }
   final saved=await Navigator.push<bool>(context,MaterialPageRoute(
     builder:(_)=>RUi.themed(RestaurantProductEditorPage(
       merchantId:widget.merchantId,data:data,service:widget.service))));
   if(saved==true&&mounted)setState(_refresh);
   return true;
 }
 Future<void> _edit(Map<String,dynamic>? item,String currency)async{
   // Un segundo toque mientras se consulta no abre otra pantalla.
   if(_opening)return;
   _opening=true;
   final full=await _openFullEditor(item).whenComplete(()=>_opening=false);
   if(full||!mounted)return;
   final name=TextEditingController(text:item?['name']?.toString()??'');
   final description=TextEditingController(text:item?['description']?.toString()??'');
   final price=TextEditingController(text:item?['price']?.toString()??'');
   final image=TextEditingController(text:item?['image_url']?.toString()??'');
   var active=item?['active']!=false;
   final ok=await showDialog<bool>(context:context,builder:(context)=>
     StatefulBuilder(builder:(context,setLocal)=>AlertDialog(
       constraints:const BoxConstraints(minWidth:550,maxWidth:550),
       title:Text(item==null?'Nuevo producto':'Editar producto'),
       content:ConstrainedBox(constraints:const BoxConstraints(maxWidth:550),
         child:SingleChildScrollView(child:Column(
           mainAxisSize:MainAxisSize.min,children:[
             TextField(controller:name,
               decoration:const InputDecoration(labelText:'Nombre del producto')),
             const SizedBox(height:10),
             TextField(controller:description,minLines:1,maxLines:2,
               decoration:const InputDecoration(labelText:'Descripción')),
             const SizedBox(height:10),
             TextField(controller:price,keyboardType:TextInputType.number,
               decoration:InputDecoration(labelText:'Precio $currency')),
             const SizedBox(height:10),
             RestaurantImageUploadField(
               controller:image,label:'Foto del producto (opcional)',enabled:true),
             const SizedBox(height:10),
             Row(children:[
               const Expanded(child:Text('Producto disponible')),
               RSwitch(value:active,onChanged:(v)=>setLocal(()=>active=v)),
             ]),
           ]))),
       actions:[
         TextButton(onPressed:()=>Navigator.pop(context,false),
           child:const Text('Cancelar')),
         FilledButton(onPressed:()=>Navigator.pop(context,true),
           child:const Text('Guardar')),
       ],
     )));
   if(ok==true&&mounted){
     final amount=num.tryParse(price.text.trim());
     if(amount==null||amount<0||name.text.trim().length<2){
       ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
         content:Text('Completa el nombre y un precio válido.')));
     }else{
       setState(()=>saving=true);
       try{
         await supabase.rpc('marketplace_merchant_upsert_product',params:{
           'p_merchant_id':widget.merchantId,
           'p_product_id':item?['id'],
           'p_name':name.text.trim(),
           'p_description':description.text.trim(),
           'p_price':amount,
           'p_active':active,
           'p_image_url':image.text.trim(),
           'p_channel':ExpressRuntimeChannel.name,
         });
         if(mounted)setState(_refresh);
       }catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(
         SnackBar(content:Text(friendlyActionError('No se pudo guardar el producto', e))));}
       finally{if(mounted)setState(()=>saving=false);}
     }
   }
   name.dispose();description.dispose();price.dispose();image.dispose();
 }

 Future<void> _toggleActive(Map<String,dynamic> item,bool active)async{
   if(saving)return;
   setState(()=>saving=true);
   try{
     await supabase.rpc('marketplace_merchant_upsert_product',params:{
       'p_merchant_id':widget.merchantId,
       'p_product_id':item['id'],
       'p_name':item['name']?.toString()??'',
       'p_description':item['description']?.toString()??'',
       'p_price':item['price']??0,
       'p_active':active,
       'p_image_url':item['image_url']?.toString()??'',
       'p_channel':ExpressRuntimeChannel.name,
     });
     if(mounted)setState(_refresh);
   }catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(
     SnackBar(content:Text(friendlyActionError('No se pudo guardar el producto', e))));}
   finally{if(mounted)setState(()=>saving=false);}
 }

 @override Widget build(BuildContext context){
   final standalone=Navigator.of(context).canPop();
   return Scaffold(
     backgroundColor:ExpressColors.ground,
     appBar:standalone?AppBar(title:const Text('Productos'),
       actions:[IconButton(onPressed:()=>setState(_refresh),
         icon:const Icon(Icons.refresh))]):null,
     body:FutureBuilder<Map<String,dynamic>>(future:future,
       builder:(context,snapshot){
         if(snapshot.connectionState!=ConnectionState.done)
           return const ExpressSkeleton(ExpressSkeletonKind.list);
         if(snapshot.hasError)return Center(child:Text(
           friendlyActionError('No se pudo cargar el restaurante', snapshot.error)));
         final data=snapshot.data??<String,dynamic>{};
         final merchant=data['merchant'] is Map?Map<String,dynamic>.from(data['merchant']):<String,dynamic>{};
         final stats=data['stats'] is Map?Map<String,dynamic>.from(data['stats']):<String,dynamic>{};
         final role=data['role']?.toString()??'staff';
         final canEdit=role=='owner'||role=='manager';
         final products=(data['products'] is List ? data['products'] as List:[])
           .whereType<Map>().map((e)=>Map<String,dynamic>.from(e)).toList();
         final currency=data['currency']?.toString()??'CLP';
         final open=merchant['open_override']!=false;
         final soldOut=products.where((p)=>p['active']==false).length;
         final q=_query.trim().toLowerCase();
         final shown=products.where((p){
           if(_filter=='available'&&p['active']==false)return false;
           if(_filter=='soldout'&&p['active']!=false)return false;
           if(q.isNotEmpty&&!(p['name']?.toString().toLowerCase().contains(q)??false))return false;
           return true;
         }).toList();
         return RPage(maxWidth:1100,onRefresh:()async{setState(_refresh);},children:[
           _header(canEdit,currency),
           if(!widget.embedded)...[
             _statusCard(open,canEdit),
             const SizedBox(height:12),
           ],
           _statsGrid(stats,currency),
           const SizedBox(height:14),
           _toolbar(products.length,products.length-soldOut,soldOut),
           const SizedBox(height:14),
           if(products.isEmpty)REmpty(
             icon:Icons.restaurant_menu,title:'Aún no hay productos',
             sub:canEdit?'Crea tu primer producto para empezar a vender.':null,
             action:canEdit?FilledButton.icon(
               onPressed:saving?null:()=>_edit(null,currency),
               icon:const Icon(Icons.add),label:const Text('Nuevo producto')):null)
           else if(shown.isEmpty)const REmpty(
             icon:Icons.search_off,title:'Sin resultados',
             sub:'Prueba con otro nombre o cambia el filtro.')
           else LayoutBuilder(builder:(context,c){
             // Mismas columnas con 1 o con 20 productos, a todo el ancho.
             final narrow=c.maxWidth<600;
             final cols=narrow?2:c.maxWidth<900?3:4;
             final w=(c.maxWidth-12*(cols-1))/cols;
             return Wrap(spacing:12,runSpacing:12,
               alignment:WrapAlignment.start,children:[
                 for(final item in shown)SizedBox(width:w,
                   child:_card(item,currency,canEdit,narrow)),
               ]);
           }),
           const SizedBox(height:14),
           const Text('Desactivar un producto lo retira del catálogo sin '
             'borrar sus ventas ni el historial de pedidos.',
             style:TextStyle(fontSize:12,color:ExpressColors.textMuted)),
         ]);
       }),
   );
 }
 Widget _header(bool canEdit,String currency)=>RSectionTitle(
   widget.merchantName,sub:'Productos de tu menú',
   trailing:canEdit?FilledButton.icon(
     onPressed:saving?null:()=>_edit(null,currency),
     icon:const Icon(Icons.add),label:const Text('Nuevo producto')):null);
 Widget _statsGrid(Map<String,dynamic> stats,String currency)=>
   RGrid(minWidth:150,children:[
       RStat(label:'Pedidos',hint:'Últimos 30 días',value:'${stats['orders']??0}',
         icon:Icons.receipt_long_outlined,color:RUi.blue),
       RStat(label:'Entregados',value:'${stats['delivered']??0}',
         icon:Icons.check_circle_outline,color:RUi.green),
       RStat(label:'Pendientes',value:'${stats['pending']??0}',
         icon:Icons.hourglass_bottom,color:RUi.amber),
       RStat(label:'Ventas',hint:'De productos',
         value:expressMoney(stats['sales_products']??0,currency),
         icon:Icons.payments_outlined,color:RUi.purple),
     ]);
 Widget _statusCard(bool open,bool canEdit){
   final color=open?RUi.green:RUi.red;
   return RCard(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
     Row(children:[
       Container(width:40,height:40,
         decoration:BoxDecoration(color:color.withValues(alpha:.12),
           borderRadius:BorderRadius.circular(12)),
         child:Icon(open?Icons.storefront:Icons.store_mall_directory_outlined,color:color)),
       const SizedBox(width:12),
       Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
         const Text('Estado del restaurante',style:TextStyle(
           fontSize:15,fontWeight:FontWeight.w900,color:ExpressColors.text)),
         const SizedBox(height:2),
         RChip(open?'Abierto':'Cerrado',color:color),
       ])),
       if(canEdit)RSwitch(value:open,onChanged:saving?null:_setOpen),
     ]),
     if(canEdit)const Padding(padding:EdgeInsets.only(top:8),
       child:Text('Recibir nuevos pedidos. Los recibirás cuando el servicio esté disponible.',
         style:TextStyle(fontSize:12.5,color:ExpressColors.textMuted))),
   ]));
 }
 Widget _toolbar(int all,int available,int soldOut){
   final search=TextField(
     onChanged:(v)=>setState(()=>_query=v),
     decoration:const InputDecoration(
       hintText:'Buscar producto…',
       prefixIcon:Icon(Icons.search,size:20),
     ));
   final pills=[
     RFilterPill('Todos · $all',selected:_filter=='all',
       onTap:()=>setState(()=>_filter='all')),
     RFilterPill('Disponibles · $available',selected:_filter=='available',
       onTap:()=>setState(()=>_filter='available')),
     RFilterPill('Agotados · $soldOut',selected:_filter=='soldout',
       onTap:()=>setState(()=>_filter='soldout')),
   ];
   return LayoutBuilder(builder:(context,c){
     if(c.maxWidth<700)return Column(crossAxisAlignment:CrossAxisAlignment.start,
       children:[search,const SizedBox(height:10),RPills(children:pills)]);
     return Row(children:[Expanded(child:search),const SizedBox(width:14),
       Wrap(spacing:8,runSpacing:8,children:pills)]);
   });
 }
 Widget _card(Map<String,dynamic> item,String currency,bool canEdit,bool narrow){
   final active=item['active']!=false;
   final img=item['image_url']?.toString().trim()??'';
   final sold=(item['sold_count'] is num)?(item['sold_count'] as num).toInt():0;
   final placeholder=Container(
     decoration:const BoxDecoration(gradient:RUi.foodGradient),
     child:const Center(child:Icon(Icons.restaurant,size:40,color:Color(0xFFC2763A))));
   // Lo agotado se atenúa en foto y nombre; la etiqueta, el lápiz y el
   // interruptor se ven enteros.
   Widget dim(Widget child)=>active?child:Opacity(opacity:.55,child:child);
   return Container(
     decoration:RUi.card(),
     clipBehavior:Clip.antiAlias,
     child:Material(type:MaterialType.transparency,child:InkWell(
       onTap:canEdit?()=>_edit(item,currency):null,
       child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
         SizedBox(height:narrow?104:130,width:double.infinity,child:Stack(fit:StackFit.expand,children:[
           dim(img.isEmpty?placeholder:Image.network(img,fit:BoxFit.cover,
             errorBuilder:(_,__,___)=>placeholder)),
           if(!active)const Positioned(left:8,top:8,
             child:RChip('Agotado',color:RUi.red,solid:true)),
           if(canEdit)Positioned(right:8,top:8,child:Container(
             width:30,height:30,
             decoration:const BoxDecoration(color:Colors.white,shape:BoxShape.circle),
             child:const Icon(Icons.edit_outlined,size:17,
               color:ExpressColors.textSoft))),
         ])),
         dim(Padding(padding:const EdgeInsets.fromLTRB(12,11,8,0),
           child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
             SizedBox(height:42,child:Text(item['name']?.toString()??'Producto',
               maxLines:2,overflow:TextOverflow.ellipsis,
               style:const TextStyle(fontWeight:FontWeight.w700,
                 letterSpacing:0,height:1.45,color:ExpressColors.text))),
             const SizedBox(height:3),
             Text(sold>0?'$sold vendidos':(active?'Disponible':'No disponible'),
               style:const TextStyle(fontSize:12,color:ExpressColors.textMuted)),
           ]))),
         Padding(padding:const EdgeInsets.fromLTRB(12,4,10,10),
           child:SizedBox(height:36,child:Row(children:[
             Expanded(child:FittedBox(fit:BoxFit.scaleDown,
               alignment:Alignment.centerLeft,
               child:Text(expressMoney(item['price']??0,currency),
                 style:TextStyle(fontSize:narrow?14:16,fontWeight:FontWeight.w900,
                   color:ExpressColors.text)))),
             const SizedBox(width:4),
             if(canEdit)RSwitch(value:active,activeColor:RUi.green,
               onChanged:saving?null:(v)=>_toggleActive(item,v)),
           ]))),
       ]))));
 }
}
