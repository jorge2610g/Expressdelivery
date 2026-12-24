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
String? driverActiveServiceMessage(Object error) => RegExp(
      r'Termina tu servicio antes de cambiar tu[^.]*\.',
    ).firstMatch(error.toString())?.group(0);

Future<String?> _loadApprovalStatus(String userId) async {
  final row = await supabase
      .from('driver_profiles')
      .select('approval_status')
      .eq('id', userId)
      .maybeSingle();
  return row?['approval_status']?.toString();
}

Future<void> showDriverVerification(
  BuildContext context, {
  required String userId,
  required String message,
  Future<String?> Function()? loadStatus,
}) =>
    showDriverSheet<void>(
      context,
      builder: (_) => [
        DriverVerificationStatus(
          message: message,
          loadStatus: loadStatus ?? () => _loadApprovalStatus(userId),
        ),
      ],
    );

class DriverVerificationStatus extends StatefulWidget {
  const DriverVerificationStatus({
    super.key,
    required this.message,
    required this.loadStatus,
    this.every = const Duration(seconds: 3),
    this.limit = const Duration(seconds: 90),
  });

  final String message;
  final Future<String?> Function() loadStatus;
  final Duration every;
  final Duration limit;

  @override
  State<DriverVerificationStatus> createState() =>
      _DriverVerificationStatusState();
}

class _DriverVerificationStatusState extends State<DriverVerificationStatus> {
  Timer? _timer;
  Duration _waited = Duration.zero;
  bool _approved = false;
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
    if (status == 'approved') {
      _timer?.cancel();
      setState(() => _approved = true);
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

  @override
  Widget build(BuildContext context) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DriverBadgeMessage(
            icon: _approved
                ? Icons.verified_rounded
                : Icons.hourglass_top_rounded,
            tone: _approved ? DriverTone.blue : DriverTone.wait,
            title: _approved
                ? 'Aprobado'
                : _slow
                    ? 'Sigue en revisión'
                    : 'Verificando',
            text: _approved
                ? 'Ya puedes ponerte en línea.'
                : _slow
                    ? 'Te avisaremos cuando termine.'
                    : widget.message,
          ),
          const SizedBox(height: 8),
          DriverSheetButton(
            label: 'Entendido',
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      );
}
