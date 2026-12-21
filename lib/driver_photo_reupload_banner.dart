import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'driver_document_cards.dart';
import 'driver_setup.dart';
import 'services/express_service.dart';

/// Si la foto de perfil del conductor está rechazada y por qué.
class DriverPhotoRejection {
  const DriverPhotoRejection({this.rejected = false, this.reason = ''});

  final bool rejected;
  final String reason;
}

String _text(Object? value) => value?.toString().trim() ?? '';

/// Decide si la foto de perfil está rechazada con los mismos datos que muestra
/// «Vehículo y documentos»:
/// - el panel rechaza la foto en `review_parts` del carné (`selfie` o `profile`)
///   y la app lo lee con `driver_kyc_bolivia_review_state`;
/// - la marca antigua `profile_photo_reupload_required` también cuenta.
/// Cuando el conductor sube una foto nueva, la parte vuelve a revisión y el
/// aviso desaparece.
DriverPhotoRejection driverPhotoRejectionFrom({
  bool legacyFlag = false,
  Map<String, dynamic>? manualKyc,
  String? currentProfilePath,
}) {
  final parts = manualKyc?['review_parts'];
  if (parts is Map) {
    final selfie = parts['selfie'];
    final selfieStatus =
        selfie is Map ? _text(selfie['status']).toLowerCase() : '';
    final selfieReason = selfie is Map ? _text(selfie['reason']) : '';
    final state = driverFaceReviewState(
      selfieStatus: selfieStatus.isEmpty ? 'pending' : selfieStatus,
      profilePart: parts['profile'],
      currentProfilePath: currentProfilePath,
    );
    if (state == DriverDocState.rejected) {
      return DriverPhotoRejection(
        rejected: true,
        reason: driverFaceRejectionReason(
          selfieStatus: selfieStatus,
          selfieReason: selfieReason,
          profilePart: parts['profile'],
          currentProfilePath: currentProfilePath,
        ),
      );
    }
  }
  if (legacyFlag) return const DriverPhotoRejection(rejected: true);
  return const DriverPhotoRejection();
}

Map<String, dynamic> _asMap(Object? value) =>
    value is Map ? Map<String, dynamic>.from(value) : <String, dynamic>{};

/// Lee de la base si la foto de perfil del conductor actual está rechazada.
/// Si algo no se puede leer, no se muestra el aviso y la cuenta sigue normal.
Future<DriverPhotoRejection> loadDriverPhotoRejection() async {
  final client = Supabase.instance.client;
  var legacy = false;
  var manualKyc = <String, dynamic>{};
  var profilePath = '';
  try {
    legacy =
        await client.rpc('my_driver_profile_photo_reupload_required') == true;
  } catch (error) {
    debugPrint('Express driver photo reupload flag failed: $error');
  }
  try {
    manualKyc = _asMap(await client.rpc('driver_kyc_bolivia_review_state'));
  } catch (error) {
    debugPrint('Express driver photo review state failed: $error');
  }
  try {
    final state = _asMap(await client.rpc('my_driver_onboarding_state'));
    profilePath = _text(_asMap(state['profile'])['profile_photo_path']);
  } catch (error) {
    debugPrint('Express driver onboarding state failed: $error');
  }
  return driverPhotoRejectionFrom(
    legacyFlag: legacy,
    manualKyc: manualKyc,
    currentProfilePath: profilePath,
  );
}

/// Aviso en la cuenta del conductor cuando su foto de perfil fue rechazada.
/// Abre directamente el paso de «Foto de perfil» del registro de conductor.
class DriverPhotoReuploadBanner extends StatefulWidget {
  const DriverPhotoReuploadBanner({
    super.key,
    required this.service,
    this.loader,
  });

  final ExpressService service;

  /// Solo para pruebas: reemplaza la lectura de la base.
  final Future<DriverPhotoRejection> Function()? loader;

  @override
  State<DriverPhotoReuploadBanner> createState() =>
      _DriverPhotoReuploadBannerState();
}

class _DriverPhotoReuploadBannerState extends State<DriverPhotoReuploadBanner> {
  DriverPhotoRejection _status = const DriverPhotoRejection();

  bool get _required => _status.rejected;

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    try {
      final status = await (widget.loader ?? loadDriverPhotoRejection)();
      if (mounted) setState(() => _status = status);
    } catch (error, stack) {
      // Si no se puede leer, no se muestra el aviso y la cuenta sigue normal.
      debugPrint('Express driver photo reupload check failed: $error\n$stack');
    }
  }

  Future<void> _open() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => DriverSetupPage(
          service: widget.service,
          editExisting: true,
          focusSection: 'profile',
        ),
      ),
    );
    if (mounted) await _check();
  }

  @override
  Widget build(BuildContext context) {
    if (!_required) return const SizedBox.shrink();
    return Card(
      key: const Key('driver-photo-rejected-banner'),
      margin: const EdgeInsets.only(bottom: 14),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.account_circle_outlined),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Tu foto de perfil fue rechazada',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
            if (_status.reason.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text('Motivo: ${_status.reason}'),
            ],
            const SizedBox(height: 8),
            const Text(
              'Vuelve a subir tu foto de perfil. El administrador la revisará antes de que puedas volver a ponerte en línea.',
            ),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton(
                onPressed: _open,
                child: const Text('Subir foto'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
