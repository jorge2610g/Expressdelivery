import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'document_review_service.dart';
import 'driver_guided_capture.dart';
import 'driver_photo_upload.dart';
import 'passenger_verification.dart';

/// Versión del texto de aceptación que ve el pasajero. Se guarda con la fecha.
const String kPassengerIdentityConsentVersion = 'pasajero-2026-12';

const String passengerIdentityTitle = 'Verifica tu identidad';
const String passengerIdentityExplainText =
    'Es para tu seguridad y la de los conductores. Tus datos se guardan cifrados y no se muestran en la app.';
const String passengerIdentityTermsText =
    'Al continuar aceptas los términos y condiciones y el uso de tus datos para esta verificación.';

/// Estado leído de `passenger_identity_state_v1()`. Sin datos del documento.
class PassengerIdentityState {
  const PassengerIdentityState({
    required this.enabled,
    required this.needsIdentity,
    required this.needsSelfie,
    required this.verified,
  });

  final bool enabled;
  final bool needsIdentity;
  final bool needsSelfie;
  final bool verified;

  factory PassengerIdentityState.fromJson(Map<dynamic, dynamic> json) {
    return PassengerIdentityState(
      enabled: json['enabled'] == true,
      needsIdentity: json['needs_identity'] == true,
      needsSelfie: json['needs_selfie'] == true,
      verified: json['verified'] == true,
    );
  }
}

typedef PassengerIdentityCapture = Future<XFile?> Function(
  BuildContext context,
  DriverCaptureKind kind,
  String title,
  String subject,
  bool showPrep,
);

/// Foto del carnet o de la cara: captura guiada en la web, cámara del sistema en el teléfono
/// (igual que el conductor).
Future<XFile?> capturePassengerPhoto(
  BuildContext context,
  DriverCaptureKind kind,
  String title,
  String subject,
  bool showPrep,
) {
  final picker = ImagePicker();
  Future<XFile?> pick(ImageSource source) => pickDriverPhoto(
        picker,
        source: source,
        frontCamera: kind == DriverCaptureKind.face,
      );
  if (kIsWeb) {
    return showDriverGuidedCapture(
      context,
      kind: kind,
      title: title,
      subject: subject,
      showPrep: showPrep,
      allowGallery: false,
      pickFallback: pick,
    );
  }
  return pick(ImageSource.camera);
}

class PassengerIdentityService {
  PassengerIdentityService(this.client, {PassengerIdentityCapture? capture})
      : capture = capture ?? capturePassengerPhoto;

  final SupabaseClient client;
  final PassengerIdentityCapture capture;

  String get _userId => client.auth.currentUser?.id ?? '';

  Future<PassengerIdentityState> fetchState() async {
    final raw = await client.rpc('passenger_identity_state_v1');
    if (raw is! Map) {
      throw StateError('Respuesta inesperada de passenger_identity_state_v1');
    }
    return PassengerIdentityState.fromJson(raw);
  }

  Future<String?> _upload(XFile file, String type) async {
    final extension = passengerImageExtension(file.name) ?? 'jpg';
    final bytes = await file.readAsBytes();
    if (driverPhotoTooLarge(bytes.length)) return null;
    final path = passengerVerificationObjectPath(
      userId: _userId,
      documentType: type,
      extension: extension,
      timestampMs: DateTime.now().millisecondsSinceEpoch,
    );
    await client.storage.from('passenger-verification').uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(
            upsert: false,
            contentType: passengerContentType(extension),
          ),
        );
    return path;
  }

  /// Primera vez: carnet (frente y reverso) y selfie. null = el pasajero salió sin terminar;
  /// false = falló algo técnico; true = enviado.
  Future<bool?> submitIdentity(BuildContext context) async {
    final front = await capture(
      context, DriverCaptureKind.documentFront, 'Frente del documento', 'Carnet de identidad', true,
    );
    if (front == null || !context.mounted) return null;
    final back = await capture(
      context, DriverCaptureKind.documentBack, 'Reverso del documento', 'Carnet de identidad', false,
    );
    if (back == null || !context.mounted) return null;
    final selfie = await capture(
      context, DriverCaptureKind.face, 'Selfie', 'Selfie', true,
    );
    if (selfie == null) return null;
    final frontPath = await _upload(front, 'identity_front');
    final backPath = await _upload(back, 'identity_back');
    final selfiePath = await _upload(selfie, 'face_selfie');
    if (frontPath == null || backPath == null || selfiePath == null) return false;
    final res = await client.rpc('passenger_identity_submit_v1', params: {
      'p_front': frontPath,
      'p_back': backPath,
      'p_selfie': selfiePath,
      'p_consent_version': kPassengerIdentityConsentVersion,
    });
    if (res is Map && res['ok'] == true) {
      kick('identity');
      return true;
    }
    return false;
  }

  /// Días siguientes: solo la selfie de hoy. null = el pasajero salió sin terminar.
  Future<bool?> submitSelfie(BuildContext context) async {
    final selfie = await capture(
      context, DriverCaptureKind.face, 'Selfie', 'Selfie', true,
    );
    if (selfie == null) return null;
    final path = await _upload(selfie, 'face_selfie');
    if (path == null) return false;
    final res = await client.rpc('passenger_identity_selfie_v1', params: {'p_selfie': path});
    if (res is Map && res['ok'] == true) {
      kick('selfie');
      return true;
    }
    return false;
  }

  /// Pide al servidor leer y comparar. No espera: el pasajero nunca queda bloqueado.
  void kick(String kind) {
    unawaited(
      client.functions
          .invoke('passenger-identity-run', body: {'kind': kind})
          .then<void>((_) {}, onError: (Object _) {}),
    );
  }
}

/// Pide el carnet y la selfie al pasajero antes de pedir un viaje, con el mismo flujo del conductor.
/// Devuelve null cuando la función está apagada o no se pudo consultar (se sigue con el flujo de siempre),
/// y true cuando puede continuar; false si salió sin completar (atrás, «Ahora no»): el viaje no se pide aún.
/// Un fallo técnico nunca bloquea: continúa y queda para revisión.
Future<bool?> ensurePassengerIdentity(
  BuildContext context, {
  PassengerIdentityService? service,
}) async {
  final client = Supabase.instance.client;
  if (client.auth.currentUser == null) return null;
  final identity = service ?? PassengerIdentityService(client);
  final PassengerIdentityState state;
  try {
    state = await identity.fetchState();
  } catch (error, stack) {
    debugPrint('Express passenger identity state failed: $error\n$stack');
    return null;
  }
  if (!state.enabled) return null;
  if (!state.needsIdentity && !state.needsSelfie) return true;
  if (!context.mounted) return true;

  try {
    if (state.needsIdentity) {
      final accepted = await showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        builder: (_) => const _PassengerIdentityConsentSheet(),
      );
      // Si sale (Ahora no, atrás) no se salta la verificación: el viaje no se pide todavía.
      if (accepted != true || !context.mounted) return false;
      final sent = await identity.submitIdentity(context);
      if (sent == null) return false;
      if (sent == false || !context.mounted) return true;
      await showModalBottomSheet<void>(
        context: context,
        isDismissible: false,
        enableDrag: false,
        builder: (_) => _PassengerIdentityPendingSheet(service: identity),
      );
      return true;
    }
    if (await identity.submitSelfie(context) == null) return false;
  } catch (error, stack) {
    debugPrint('Express passenger identity failed: $error\n$stack');
  }
  return true;
}

class _PassengerIdentityConsentSheet extends StatelessWidget {
  const _PassengerIdentityConsentSheet();

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
        child: Column(
          key: const Key('passenger-identity-consent'),
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(passengerIdentityTitle, style: text.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 10),
            const Text(documentReviewConsentText),
            const SizedBox(height: 8),
            const Text(passengerIdentityExplainText),
            const SizedBox(height: 8),
            Text(passengerIdentityTermsText, style: text.bodySmall),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Aceptar y continuar'),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Ahora no'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Mientras el servidor revisa: si la verificación pasa sola se cierra y el viaje sigue; si no,
/// el pasajero puede seguir con su viaje igual.
class _PassengerIdentityPendingSheet extends StatefulWidget {
  const _PassengerIdentityPendingSheet({required this.service});

  final PassengerIdentityService service;

  @override
  State<_PassengerIdentityPendingSheet> createState() => _PassengerIdentityPendingSheetState();
}

class _PassengerIdentityPendingSheetState extends State<_PassengerIdentityPendingSheet> {
  Timer? _timer;
  int _ticks = 0;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 3), (_) => _poll());
  }

  Future<void> _poll() async {
    _ticks++;
    try {
      final state = await widget.service.fetchState();
      if (!mounted) return;
      if (state.verified) {
        _timer?.cancel();
        Navigator.pop(context);
        return;
      }
    } catch (_) {
      // Sigue esperando; el botón deja continuar.
    }
    if (_ticks >= 10) _timer?.cancel();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
        child: Column(
          key: const Key('passenger-identity-pending'),
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(documentReviewPendingTitle, style: text.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 10),
            const Text(documentReviewPendingText),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Seguir con mi viaje'),
            ),
          ],
        ),
      ),
    );
  }
}
