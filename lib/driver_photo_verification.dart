import 'dart:async';

import 'package:flutter/material.dart';

import 'core/supabase_client.dart';
import 'driver_notice_sheet.dart';
import 'driver_page_kit.dart';

/// Verificación automática al renovar foto, carnet o licencia: la ventana
/// refresca el estado sola y avisa al aprobarse. El aviso del servidor llega
/// igual si la persona la cierra antes.
const driverPhotoVerifyingText =
    'Estamos verificando tu foto. Suele tardar menos de un minuto.';
const driverDocumentsVerifyingText =
    'Estamos verificando tus documentos. Suele tardar menos de un minuto.';

/// El servidor dice si la verificación corre sola; si no, revisa una persona.
bool driverAutoVerification(dynamic rpcResult) =>
    rpcResult is Map && rpcResult['auto_verification'] == true;

/// Mensaje del servidor que hay que mostrar tal cual, también en Producción.
String? driverRenewalRejection(Object error) => RegExp(
      r'(Termina tu servicio antes de cambiar tu|Ya estamos verificando tu cambio anterior|Toma una foto nueva)[^.]*\.(?: Espera un momento\.)?',
    ).firstMatch(error.toString())?.group(0);

/// Lo que un conductor aprobado renueva sin salir de línea.
enum DriverRenewalKind { photo, documents }

/// `true` cuando sigue aprobado y lo nuevo se verifica aparte.
bool driverKeepsOnline(dynamic rpcResult) =>
    rpcResult is Map && rpcResult['renewal'] == true;

Future<String?> _loadApprovalStatus(String userId) async {
  final row = await supabase
      .from('driver_profiles')
      .select('approval_status')
      .eq('id', userId)
      .maybeSingle();
  return row?['approval_status']?.toString();
}

Future<String?> _loadRenewalStatus() async {
  final row = await supabase.rpc('my_driver_renewal_v1');
  return row is Map ? row['status']?.toString() : null;
}

/// [renewal] es nulo cuando el conductor quedó pendiente y se mira su
/// aprobación; si no, se mira la renovación.
Future<void> showDriverVerification(
  BuildContext context, {
  required String message,
  String? userId,
  DriverRenewalKind? renewal,
  Future<String?> Function()? loadStatus,
}) =>
    showDriverSheet<void>(
      context,
      builder: (_) => [
        DriverVerificationStatus(
          message: message,
          renewal: renewal,
          loadStatus: loadStatus ??
              (renewal == null
                  ? () => _loadApprovalStatus(userId!)
                  : _loadRenewalStatus),
        ),
      ],
    );

class DriverVerificationStatus extends StatefulWidget {
  const DriverVerificationStatus({
    super.key,
    required this.message,
    required this.loadStatus,
    this.renewal,
    this.every = const Duration(seconds: 3),
    this.limit = const Duration(seconds: 90),
  });

  final String message;

  /// `approved`, o en una renovación también `retry` y `manual`.
  final Future<String?> Function() loadStatus;
  final DriverRenewalKind? renewal;
  final Duration every;
  final Duration limit;

  @override
  State<DriverVerificationStatus> createState() =>
      _DriverVerificationStatusState();
}

class _DriverVerificationStatusState extends State<DriverVerificationStatus> {
  Timer? _timer;
  Duration _waited = Duration.zero;
  String? _result;
  bool _slow = false;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(widget.every, (_) => _refresh());
  }

  Future<void> _refresh() async {
    _waited += widget.every;
    if (_loading) return;
    _loading = true;
    String? status;
    try {
      status = await widget.loadStatus();
    } catch (_) {
      // Un corte de red no cambia nada: se vuelve a mirar.
    }
    _loading = false;
    if (!mounted) return;
    if (status == 'approved' || status == 'retry' || status == 'manual') {
      _timer?.cancel();
      setState(() => _result = status);
    } else if (_waited >= widget.limit) {
      _timer?.cancel();
      setState(() => _slow = true);
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  (IconData, DriverTone, String, String) _view() {
    final renewal = widget.renewal;
    final photo = renewal == DriverRenewalKind.photo;
    final keep = photo
        ? 'Puedes seguir trabajando con tu foto actual.'
        : 'Puedes seguir trabajando con tus documentos actuales.';
    switch (_result) {
      case 'approved':
        return (
          Icons.verified_rounded,
          DriverTone.blue,
          renewal == null ? 'Aprobado' : 'Aprobada',
          renewal == null
              ? 'Ya puedes ponerte en línea.'
              : photo
                  ? 'Tu foto nueva fue aprobada.'
                  : 'Tus documentos nuevos fueron aprobados.',
        );
      case 'retry':
        return (
          Icons.refresh_rounded,
          DriverTone.wait,
          'Súbela de nuevo',
          'No pudimos verificarlo. $keep',
        );
      case 'manual':
        return (
          Icons.hourglass_top_rounded,
          DriverTone.wait,
          'En revisión',
          'Una persona va a revisar tu cambio. Te avisaremos cuando termine.',
        );
    }
    final wait = _slow ? 'Te avisaremos cuando termine.' : widget.message;
    return (
      Icons.hourglass_top_rounded,
      DriverTone.wait,
      _slow ? 'Sigue en revisión' : 'Verificando',
      renewal == null ? wait : '$wait $keep',
    );
  }

  @override
  Widget build(BuildContext context) {
    final (icon, tone, title, text) = _view();
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DriverBadgeMessage(icon: icon, tone: tone, title: title, text: text),
        const SizedBox(height: 8),
        DriverSheetButton(
          label: 'Entendido',
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }
}
