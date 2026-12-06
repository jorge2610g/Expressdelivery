import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'driver_document_preview.dart';
import 'driver_registration_status_watcher.dart';

/// Replaces only rejected identity images in every country.
/// Previously approved evidence remains untouched.
class DriverKycCorrectionPage extends StatefulWidget {
  const DriverKycCorrectionPage({super.key,this.focusSlot,this.section});
  final String? focusSlot;
  /// 'identity' (frente, reverso, facial) o 'profile'. Si es null se deduce
  /// de [focusSlot]; sin ninguno se muestran todos.
  final String? section;

  static const identitySlots=<String>['front','back','selfie'];
  static const profileSlots=<String>['profile'];

  /// Sección efectiva: 'identity', 'profile' o null (todas).
  static String? sectionFor(String? section,String? focusSlot){
    if(section=='identity'||section=='profile') return section;
    if(focusSlot=='profile') return 'profile';
    if(focusSlot!=null&&identitySlots.contains(focusSlot)) return 'identity';
    return null;
  }

  /// Casillas visibles, siempre en el mismo orden.
  static List<String> slotsFor(String? section,String? focusSlot){
    return switch(sectionFor(section,focusSlot)) {
      'identity'=>identitySlots,
      'profile'=>profileSlots,
      _=>[...identitySlots,...profileSlots],
    };
  }

  @override
  State<DriverKycCorrectionPage> createState()=>_DriverKycCorrectionPageState();
}

class _DriverKycCorrectionPageState extends State<DriverKycCorrectionPage> {
  final _picker=ImagePicker();
  late Future<Map<String,dynamic>> _future;
  late final DriverRegistrationStatusWatcher _statusWatcher;
  String? _busySlot;
  @override
  void initState(){
    super.initState();
    _reload();
    final userId=Supabase.instance.client.auth.currentUser?.id;
    _statusWatcher=DriverRegistrationStatusWatcher(
      userId:userId ?? '',
      onChanged:(){
        if(_busySlot==null) _reload();
      },
      fallbackEvery:const Duration(seconds:60),
    )..start();
  }

  @override
  void dispose(){
    _statusWatcher.dispose();
    super.dispose();
  }
  Map<String,dynamic> _map(dynamic v)=>v is Map
      ? Map<String,dynamic>.from(v):<String,dynamic>{};
  String _text(dynamic v)=>v?.toString().trim()??'';
  String _label(String slot)=>switch(slot) {
    'front'=>'Frente del carné','back'=>'Reverso del carné',
    'selfie'=>'Fotografía facial',_=>'Foto de perfil',
  };
  Future<Map<String,dynamic>> _load() async {
    final raw=await Supabase.instance.client.rpc(
      'driver_kyc_bolivia_review_state');
    var review=_map(raw);
    Map<String,dynamic> state=<String,dynamic>{};
    try {
      state=_map(await Supabase.instance.client.rpc(
        'my_driver_onboarding_state'));
    } catch (_) {}
    final docs=state['documents'] is List ? state['documents'] as List : [];
    Map<String,dynamic>? found;
    for(final item in docs) {
      final doc=_map(item);
      if(_text(review['document_id']).isNotEmpty) {
        if(_text(doc['id'])==_text(review['document_id'])) {found=doc;break;}
        continue;
      }
      final type=_text(doc['document_type']).toLowerCase();
      final manual=_text(doc['verification_method']).toLowerCase()=='manual';
      if(manual && <String>['identity','carnet','cedula','cédula','id_card']
          .any((token)=>type.contains(token))) {
        found=doc;
        review={
          ...review,
          'document_id':doc['id'],
          'review_parts':doc['review_parts'],
        };
        break;
      }
    }
    if(found!=null) {
      review={
        ...review,
        'document_number':found['document_number'],
        'expires_at':found['expires_at'],
      };
    }
    return review;
  }
  void _reload(){if(mounted) setState(()=>_future=_load());}

  Future<void> _retake(
    String slot,
    String documentId,
    int expectedVersion,
  ) async {
    if(_busySlot!=null) return;
    final image=await _picker.pickImage(
      source:ImageSource.camera,imageQuality:86,maxWidth:2200);
    if(image==null||!mounted) return;
    final bytes=await image.readAsBytes();
    if(bytes.isEmpty||bytes.length>15*1024*1024) {
      if(mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content:Text('La fotografía no es válida o supera 15 MB.')));
      return;
    }
    final userId=Supabase.instance.client.auth.currentUser?.id;
    if(userId==null) return;
    final path='$userId/${slot=='profile'?'profile':'documents/$documentId'}'
      '/$slot-${DateTime.now().microsecondsSinceEpoch}.jpg';
    setState(()=>_busySlot=slot);
    try {
      await Supabase.instance.client.storage.from('driver-onboarding')
        .uploadBinary(path,bytes,fileOptions:const FileOptions(
          contentType:'image/jpeg',upsert:false));
      await Supabase.instance.client.rpc('driver_kyc_bolivia_replace_part',
        params:{
          'p_document_id':documentId,'p_slot':slot,'p_path':path,
          'p_expected_version':expectedVersion,
        });
      if(!mounted) return;
      _reload();
      await showDialog<void>(
        context:context,
        builder:(dialogContext)=>AlertDialog(
          icon:const Icon(Icons.check_circle,color:Color(0xFF067647)),
          title:const Text('Tu documento ha sido cargado exitosamente'),
          content:const Text('Tu fotografía está en revisión. '
            'Te avisaremos cuando haya novedades.'),
          actions:[
            FilledButton(onPressed:()=>Navigator.pop(dialogContext),
              child:const Text('Entendido')),
          ],
        ),
      );
    } catch (_) {
      if(mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content:Text('No se pudo guardar la fotografía. Intenta nuevamente.')));
        _reload();
      }
    } finally {
      if(mounted) setState(()=>_busySlot=null);
    }
  }

  DateTime? _expiry(dynamic v){
    final d=DateTime.tryParse(_text(v));
    // La fecha final se guarda como límite exclusivo.
    return d?.toLocal().subtract(const Duration(seconds:1));
  }

  (String,Color) _look(String status)=>switch(status) {
    'approved'=>('Aprobado',const Color(0xFF067647)),
    'rejected'=>('Rechazado',const Color(0xFFB42318)),
    _=>('En revisión',const Color(0xFFB54708)),
  };

  IconData _icon(String slot)=>switch(slot) {
    'front'=>Icons.credit_card_rounded,
    'back'=>Icons.flip_to_back_rounded,
    'selfie'=>Icons.face_retouching_natural_rounded,
    _=>Icons.account_circle_outlined,
  };

  Widget _documentHeader(
    Map<String,dynamic> state,
    Map<String,dynamic> parts,
    List<String> slots,
    String docId,
  ){
    final visible=slots.where((slot){
      final part=_map(parts[slot]);
      return _text(part['path']).isNotEmpty||_text(part['status']).isNotEmpty;
    }).toList();
    final showIdentity=DriverKycCorrectionPage.sectionFor(
      widget.section,widget.focusSlot)!='profile';
    final number=showIdentity?_text(state['document_number']):'';
    final expiry=showIdentity?_expiry(state['expires_at']):null;
    final items=<DriverDocumentPreviewItem>[];
    final indexOf=<String,int>{};
    for(final slot in visible){
      final part=_map(parts[slot]);
      final path=_text(part['path']);
      if(path.isEmpty) continue;
      final status=_text(part['status']);
      final look=_look(status);
      final version=int.tryParse(_text(part['version']))??0;
      indexOf[slot]=items.length;
      items.add(DriverDocumentPreviewItem(
        title:_label(slot),
        path:path,
        statusLabel:look.$1,
        statusColor:look.$2,
        rejectionReason:status=='rejected'?_text(part['reason']):null,
        onReplace:status=='rejected'&&_busySlot==null
            ?()=>_retake(slot,docId,version):null,
      ));
    }
    return Card(
      child:Padding(
        padding:const EdgeInsets.all(14),
        child:Column(
          crossAxisAlignment:CrossAxisAlignment.stretch,
          children:[
            if(number.isNotEmpty)
              TextFormField(
                key:ValueKey('number-$number'),
                initialValue:number,
                readOnly:true,
                decoration:const InputDecoration(
                  labelText:'Número del documento'),
              ),
            if(expiry!=null) ...[
              const SizedBox(height:10),
              Text('Vence: ${expiry.day}/${expiry.month}/${expiry.year}',
                style:const TextStyle(fontWeight:FontWeight.w700)),
            ],
            for(final slot in visible)
              Builder(key:ValueKey('slot-$slot'),builder:(context){
                final part=_map(parts[slot]);
                final status=_text(part['status']);
                final path=_text(part['path']);
                final version=int.tryParse(_text(part['version']))??0;
                final canReplace=status=='rejected'&&_busySlot==null;
                final look=_look(status);
                final idx=indexOf[slot];
                return DriverDocumentSlotRow(
                  key:ValueKey('row-$slot'),
                  label:_label(slot),
                  path:path,
                  emptyIcon:_icon(slot),
                  statusLabel:look.$1,
                  statusColor:look.$2,
                  reason:status=='rejected'?_text(part['reason']):null,
                  actionLabel:_busySlot==slot?'Guardando…'
                      :status=='rejected'?'Subir de nuevo':'Reemplazar',
                  primaryAction:status=='rejected',
                  onAction:canReplace?()=>_retake(slot,docId,version):null,
                  onView:idx==null?null:()=>showDriverDocumentPreview(
                    context,items:items,initialIndex:idx),
                );
              }),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context){
    return Scaffold(
      appBar:AppBar(title:Text(
        DriverKycCorrectionPage.sectionFor(widget.section,widget.focusSlot)
          =='profile'?'Foto de perfil':'Corregir documentos')),
      body:FutureBuilder<Map<String,dynamic>>(
        future:_future,builder:(context,snapshot){
          if(!snapshot.hasData){
            if(snapshot.hasError)return Center(child:Column(
              mainAxisSize:MainAxisSize.min,
              children:[
                const Text('No pudimos consultar los documentos.'),
                TextButton(onPressed:_reload,child:const Text('Reintentar')),
              ],
            ));
            return const Center(child:CircularProgressIndicator());
          }
          final state=snapshot.data!;
          final docId=_text(state['document_id']);
          if(docId.isEmpty) return const Center(
            child:Text('No hay una revisión manual de identidad disponible. Vuelve a Documentos para completar solo lo pendiente.'));
          final parts=_map(state['review_parts']);
          final slots=DriverKycCorrectionPage.slotsFor(
            widget.section,widget.focusSlot);
          final rejected=slots.where((slot)=>
            _text(_map(parts[slot])['status'])=='rejected').length;
          return RefreshIndicator(
            onRefresh:() async{_reload();await _future;},
            child:ListView(
              padding:const EdgeInsets.all(18),
              children:[
                Text(rejected>0?'Corrección necesaria'
                    :'Estado de tus documentos',
                  style:Theme.of(context).textTheme.titleLarge),
                const SizedBox(height:8),
                Text(rejected>0
                    ?'Sube de nuevo solo las fotografías rechazadas.'
                    :'Tus fotografías están guardadas y en revisión.'),
                const SizedBox(height:12),
                _documentHeader(state,parts,slots,docId),
                const SizedBox(height:12),
                const Text('Tu información está en revisión. Te avisaremos cuando el proceso termine.',
                  textAlign:TextAlign.center),
              ],
            ),
          );
        },
      ),
    );
  }
}
