import 'package:flutter/material.dart';
import 'design/express_skeleton.dart';
import 'friendly_app_error.dart';
import 'core/runtime_channel.dart';
import 'core/supabase_client.dart';
import 'marketplace_chat_attachments.dart';
import 'money_format.dart';
import 'design/express_tokens.dart';
import 'restaurant_ui.dart';

class MarketplaceMerchantSettlementsPage extends StatefulWidget {
  const MarketplaceMerchantSettlementsPage({
    super.key,required this.merchantId,required this.merchantName,this.debugCuts});
  final String merchantId,merchantName;
  /// Solo para capturas sin red.
  final List<Map<String,dynamic>>? debugCuts;
  @override
  State<MarketplaceMerchantSettlementsPage> createState() =>
    _MarketplaceMerchantSettlementsPageState();
}
class _MarketplaceMerchantSettlementsPageState
    extends State<MarketplaceMerchantSettlementsPage> {
  late Future<List<Map<String,dynamic>>> future;
  bool busy=false;
  @override
  void initState(){super.initState();_refresh();}
  void _refresh(){
    if(widget.debugCuts!=null){future=Future.value(widget.debugCuts!);return;}
    future=()async{
      final data=await supabase.rpc('marketplace_merchant_weekly_cuts',
        params:{'p_merchant_id':widget.merchantId,
          'p_channel':ExpressRuntimeChannel.name});
      return data is List?data.whereType<Map>().map((x)=>Map<String,dynamic>.from(x)).toList()
        :<Map<String,dynamic>>[];
    }();
  }
  String _money(Object? amount,Object? currency)=>expressMoney(amount,currency);
  String _status(String raw)=>switch(raw){
    'paid'=>'Pagado','under_review'=>'En revisión',
    'rejected'=>'Rechazado',_=>'Pendiente'
  };
  Future<void> _report(Map<String,dynamic> cut)async {
    if(busy)return;
    final reference=TextEditingController();
    var method='transfer';
    String? receiptPath;
    final confirmed=await showDialog<bool>(context:context,
      builder:(context)=>StatefulBuilder(builder:(context,setLocal)=>AlertDialog(
        title:const Text('Informar pago a Express'),
        content:ConstrainedBox(constraints:const BoxConstraints(maxWidth:460),
          child:SingleChildScrollView(child:Column(
            mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.start,
            children:[
              Text('Servicio Express · cobrado por adelantado',
                style:Theme.of(context).textTheme.titleMedium),
              const SizedBox(height:8),
              Text(_money(cut['amount'],cut['currency_code']),
                style:Theme.of(context).textTheme.headlineSmall),
              const SizedBox(height:12),
              DropdownButtonFormField<String>(
                initialValue:method,
                decoration:const InputDecoration(labelText:'Método del pago'),
                items:const [
                  DropdownMenuItem(value:'transfer',child:Text('Transferencia')),
                  DropdownMenuItem(value:'deposit',child:Text('Depósito bancario')),
                ],
                onChanged:(v)=>setLocal(()=>method=v??'transfer')),
              const SizedBox(height:12),
              TextField(controller:reference,
                decoration:const InputDecoration(
                  labelText:'Número de operación o referencia')),
              const SizedBox(height:10),
              OutlinedButton.icon(
                onPressed:()async{
                  try{
                    final path=await marketplacePickAndUploadChatImage(
                      cut['id'].toString(),bucket:'marketplace-weekly-receipts');
                    if(context.mounted && path!=null)setLocal(()=>receiptPath=path);
                  }catch(e){
                    if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content:Text(friendlyActionError('Imagen no enviada', e))));
                  }
                },
                icon:Icon(receiptPath==null?Icons.add_photo_alternate_outlined:
                  Icons.check_circle_outline),
                label:Text(receiptPath==null?'Adjuntar comprobante':
                  'Comprobante adjuntado')),
              const SizedBox(height:8),
              const Text('Informar este pago no elimina la deuda. '
                'Express revisará el comprobante antes de marcarlo como pagado.',
                style:TextStyle(fontSize:12)),
            ]))),
        actions:[
          TextButton(onPressed:()=>Navigator.pop(context,false),
            child:const Text('Cancelar')),
          FilledButton(onPressed:()=>Navigator.pop(context,true),
            child:const Text('Enviar aviso')),
        ],
      )));
    final ref=reference.text.trim();reference.dispose();
    if(confirmed!=true||!mounted)return;
    if(ref.length<4){
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content:Text('Indica una referencia de al menos 4 caracteres.')));
      return;
    }
    setState(()=>busy=true);
    try{
      await supabase.rpc('marketplace_report_weekly_cut',params:{
        'p_cut_id':cut['id'],'p_reference':ref,
        'p_method':method,'p_receipt_path':receiptPath
      });
      if(mounted){
        setState(_refresh);
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content:Text('Pago informado; esperando confirmación de Express.')));
      }
    }catch(e){
      if(mounted)ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content:Text(friendlyActionError('No se pudo informar', e))));
    }finally{if(mounted)setState(()=>busy=false);}
  }
  (Color,IconData) _statusStyle(String raw)=>switch(raw){
    'paid'=>(RUi.green,Icons.check_circle),
    'under_review'=>(RUi.blue,Icons.hourglass_top),
    'rejected'=>(RUi.red,Icons.error_outline),
    _=>(RUi.amber,Icons.schedule),
  };
  double _sum(Iterable<Map<String,dynamic>> l)=>l.fold<double>(0,
    (a,c)=>a+(expressMoneyDouble(c['amount'])??0));
  int _orders(Iterable<Map<String,dynamic>> l)=>l.fold<int>(0,
    (a,c)=>a+((c['orders'] is num)?(c['orders'] as num).toInt():0));
  @override
  Widget build(BuildContext context){
    final standalone=Navigator.of(context).canPop();
    return Scaffold(
      backgroundColor:ExpressColors.ground,
      appBar:standalone?AppBar(title:const Text('Balance'),
        actions:[IconButton(onPressed:()=>setState(_refresh),
          icon:const Icon(Icons.refresh))]):null,
      body:FutureBuilder<List<Map<String,dynamic>>>(future:future,
        builder:(context,snapshot){
          if(snapshot.connectionState!=ConnectionState.done){
            return const ExpressSkeleton(ExpressSkeletonKind.cards);}
          if(snapshot.hasError){return Center(child:Text(
            friendlyActionError('No se pudieron cargar los cortes', snapshot.error)));}
          final cuts=snapshot.data??<Map<String,dynamic>>[];
          return RPage(maxWidth:1000,onRefresh:()async{setState(_refresh);},children:[
            RSectionTitle(widget.merchantName,sub:'Balance y cortes semanales'),
            if(cuts.isEmpty)const REmpty(
              icon:Icons.account_balance_wallet_outlined,
              title:'Todavía no hay cortes semanales cerrados',
              sub:'Se generan después de finalizar las entregas y la semana correspondiente.')
            else ..._content(cuts),
          ]);
        }),
    );
  }
  List<Widget> _content(List<Map<String,dynamic>> cuts){
    final currency=cuts.first['currency_code'];
    final due=cuts.where((c)=>c['status']=='pending'||c['status']=='rejected').toList();
    final review=cuts.where((c)=>c['status']=='under_review').toList();
    final paid=cuts.where((c)=>c['status']=='paid').toList();
    final last=cuts.first;
    final upToDate=due.isEmpty;
    return [
      RHero(padding:const EdgeInsets.all(24),child:Column(
        crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text(upToDate?'ESTÁS AL DÍA CON EXPRESS':'POR PAGAR A EXPRESS',
            style:const TextStyle(fontSize:13,fontWeight:FontWeight.w800,
              letterSpacing:.6,color:Color(0xCCFFFFFF))),
          const SizedBox(height:6),
          FittedBox(fit:BoxFit.scaleDown,alignment:Alignment.centerLeft,
            child:Text(_money(upToDate?last['amount']:_sum(due),currency),
              style:const TextStyle(fontSize:44,fontWeight:FontWeight.w900,
                color:Colors.white))),
          const SizedBox(height:4),
          Text(upToDate
            ?'Último corte: ${last['week_start']} – ${last['week_end']}'
            :'${due.length} ${due.length==1?'corte pendiente':'cortes pendientes'}',
            style:const TextStyle(fontSize:15,color:Color(0xE6FFFFFF))),
          const SizedBox(height:14),
          Wrap(spacing:8,runSpacing:8,children:[
            _heroChip('${_orders(upToDate?[last]:due)} pedidos entregados'),
            _heroChip('Servicio Express cobrado por adelantado'),
          ]),
        ])),
      const SizedBox(height:16),
      RGrid(minWidth:160,children:[
        RStat(label:'Pagado',value:_money(_sum(paid),currency),
          icon:Icons.check_circle_outline,color:RUi.green,
          hint:'${paid.length} ${paid.length==1?'corte':'cortes'}'),
        RStat(label:'En revisión',value:_money(_sum(review),currency),
          icon:Icons.hourglass_top,color:RUi.blue,
          hint:'${review.length} ${review.length==1?'corte':'cortes'}'),
      ]),
      const SizedBox(height:22),
      const RSectionTitle('Cortes semanales',
        sub:'Solo ves el importe de Servicio Express a liquidar. '
          'La entrega de efectivo al repartidor se controla por pedido.'),
      for(final cut in cuts)Padding(padding:const EdgeInsets.only(bottom:12),
        child:_cutCard(cut)),
    ];
  }
  Widget _heroChip(String t)=>Container(
    padding:const EdgeInsets.symmetric(horizontal:11,vertical:5),
    decoration:BoxDecoration(color:Colors.white.withValues(alpha:.16),
      borderRadius:BorderRadius.circular(ExpressRadii.pill)),
    child:Text(t,style:const TextStyle(fontSize:12.5,fontWeight:FontWeight.w800,
      color:Colors.white)));
  Widget _cutCard(Map<String,dynamic> cut){
    final status=cut['status']?.toString()??'';
    final (color,icon)=_statusStyle(status);
    final note=switch(status){
      'under_review'=>'Comprobante enviado. Express está verificando el pago.',
      'paid'=>'Pago verificado correctamente.',
      'rejected'=>'Aviso rechazado. Revisa y vuelve a informar el pago.',
      _=>null,
    };
    final canReport=status=='pending'||status=='rejected';
    final amount=FittedBox(fit:BoxFit.scaleDown,alignment:Alignment.centerLeft,
      child:Text(_money(cut['amount'],cut['currency_code']),
        style:const TextStyle(fontSize:26,fontWeight:FontWeight.w900,
          color:ExpressColors.text)));
    final button=canReport?FilledButton.icon(
      onPressed:busy?null:()=>_report(cut),
      icon:const Icon(Icons.send_outlined,size:18),
      label:const Text('Informar pago a Express')):null;
    return RCard(child:LayoutBuilder(builder:(context,c){
      final wide=c.maxWidth>560;
      return Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Row(children:[
          Container(width:40,height:40,
            decoration:BoxDecoration(color:color.withValues(alpha:.12),
              borderRadius:BorderRadius.circular(12)),
            child:Icon(icon,color:color,size:22)),
          const SizedBox(width:12),
          Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            Text('${cut['week_start']} – ${cut['week_end']}',
              style:const TextStyle(fontSize:15,fontWeight:FontWeight.w900,
                color:ExpressColors.text)),
            Text('${cut['orders']??0} pedidos entregados',
              style:const TextStyle(fontSize:12.5,color:ExpressColors.textMuted)),
          ])),
          RChip(_status(status),color:color),
        ]),
        const SizedBox(height:12),
        if(wide)Row(children:[
          Expanded(child:amount),
          if(button!=null)button,
        ])else...[
          amount,
          if(button!=null)...[const SizedBox(height:10),
            SizedBox(width:double.infinity,child:button)],
        ],
        if(note!=null)Padding(padding:const EdgeInsets.only(top:8),
          child:Text(note,style:TextStyle(fontSize:12.5,
            fontWeight:FontWeight.w600,color:color))),
      ]);
    }));
  }
}
