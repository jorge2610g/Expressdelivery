import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show FunctionException;

import 'core/supabase_client.dart';

/// La prueba solo aparece con el interruptor del panel encendido y en cuentas de Prueba.
bool facePilotVisible({required bool enabled, required bool previewMode}) =>
    enabled && previewMode;

typedef FacePilotInvoker =
    Future<Map<String, dynamic>> Function(Map<String, dynamic> body);
typedef FacePilotPicker = Future<Uint8List?> Function({required bool selfie});

/// Resultado simple para mostrar al equipo.
class FacePilotOutcome {
  const FacePilotOutcome({
    this.noFace = false,
    this.docNoFace = false,
    this.autoCropped = false,
    this.stored = false,
    this.isLive,
    this.similarityPercent,
    this.decision,
    this.error,
  });

  final bool noFace;
  final bool docNoFace;
  final bool autoCropped;
  final bool stored;
  final bool? isLive;
  final double? similarityPercent;
  final String? decision;
  final String? error;

  factory FacePilotOutcome.fromResponse(Map<String, dynamic> data) {
    if (data['ok'] != true) {
      return FacePilotOutcome(error: facePilotErrorMessage(data));
    }
    final sim = data['similarity_percent'];
    return FacePilotOutcome(
      docNoFace: data['no_face_in_document'] == true,
      autoCropped: data['auto_cropped'] == true,
      isLive: data['is_live'] is bool ? data['is_live'] as bool : null,
      similarityPercent: sim is num ? sim.toDouble() : null,
      decision: data['decision']?.toString(),
    );
  }
}

/// Prueba con las fotos ya guardadas (carnet guardado y foto de perfil).
FacePilotOutcome facePilotStoredOutcome(Map<String, dynamic> data) {
  if (data['ok'] != true) {
    return FacePilotOutcome(error: facePilotErrorMessage(data), stored: true);
  }
  final sim = data['similarity_percent'];
  return FacePilotOutcome(
    stored: true,
    noFace: data['no_face_detected'] == true,
    autoCropped: data['auto_cropped'] == true,
    similarityPercent: sim is num ? sim.toDouble() : null,
  );
}

String facePilotErrorMessage(Map<String, dynamic> data) {
  switch (data['error']?.toString()) {
    case 'monthly_cap':
      return 'Se alcanzó el límite de pruebas de este mes.';
    case 'daily_limit':
      return 'Hiciste demasiadas pruebas hoy. Intenta mañana.';
    case 'too_soon':
      return 'Espera unos segundos antes de probar de nuevo.';
    case 'invalid_image':
      return 'Las fotos deben ser JPG o PNG.';
    case 'image_too_large':
      return 'Cada foto debe pesar menos de 4 MB.';
    case 'missing_photos':
      return 'No tienes guardados el carnet y la foto de perfil.';
    case 'same_image':
      return 'El carnet guardado y la foto de perfil son el mismo archivo.';
    case 'unsupported_format':
      return 'Una de las fotos guardadas no es JPG o PNG.';
    case 'not_configured':
      return 'La prueba todavía no está lista.';
    case 'disabled':
    case 'not_allowed':
      return 'Esta prueba no está disponible.';
  }
  return 'No se pudo completar la prueba. Inténtalo otra vez.';
}

String facePilotDecisionLabel(String? decision) {
  switch (decision) {
    case 'pass':
      return 'Aprobaría';
    case 'fail':
      return 'No aprobaría';
    default:
      return 'Revisión manual';
  }
}

/// Tarjeta mínima del piloto: selfie con la cámara + foto del carnet.
class FacePilotCard extends StatefulWidget {
  const FacePilotCard({
    super.key,
    this.invoker,
    this.picker,
    this.storedInvoker,
  });

  final FacePilotInvoker? invoker;
  final FacePilotInvoker? storedInvoker;
  final FacePilotPicker? picker;

  @override
  State<FacePilotCard> createState() => _FacePilotCardState();
}

class _FacePilotCardState extends State<FacePilotCard> {
  Uint8List? _selfie;
  Uint8List? _document;
  bool _busy = false;
  FacePilotOutcome? _outcome;

  Future<Uint8List?> _pick({required bool selfie}) async {
    final custom = widget.picker;
    if (custom != null) return custom(selfie: selfie);
    final image = await ImagePicker().pickImage(
      source: selfie ? ImageSource.camera : ImageSource.gallery,
      imageQuality: 85,
      maxWidth: 1280,
      preferredCameraDevice: CameraDevice.front,
    );
    return image?.readAsBytes();
  }

  Future<Map<String, dynamic>> _invoke(Map<String, dynamic> body) async {
    final custom = widget.invoker;
    if (custom != null) return custom(body);
    try {
      final response = await supabase.functions.invoke(
        'luxand-face-check',
        body: body,
      );
      return response.data is Map
          ? Map<String, dynamic>.from(response.data as Map)
          : <String, dynamic>{};
    } on FunctionException catch (e) {
      if (e.details is Map) return Map<String, dynamic>.from(e.details as Map);
      if (e.status == 503) return {'ok': false, 'error': 'not_configured'};
      return <String, dynamic>{};
    }
  }

  Future<void> _compareStored() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _outcome = null;
    });
    FacePilotOutcome outcome;
    try {
      final custom = widget.storedInvoker;
      Map<String, dynamic> data;
      if (custom != null) {
        data = await custom(const {});
      } else {
        try {
          final response = await supabase.functions.invoke(
            'luxand-stored-photos-check',
            body: const <String, dynamic>{},
          );
          data = response.data is Map
              ? Map<String, dynamic>.from(response.data as Map)
              : <String, dynamic>{};
        } on FunctionException catch (e) {
          data = e.details is Map
              ? Map<String, dynamic>.from(e.details as Map)
              : (e.status == 503
                    ? {'ok': false, 'error': 'not_configured'}
                    : <String, dynamic>{});
        }
      }
      outcome = facePilotStoredOutcome(data);
    } catch (_) {
      outcome = const FacePilotOutcome(
        error: 'No se pudo completar la prueba. Inténtalo otra vez.',
      );
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _outcome = outcome;
    });
  }

  Future<void> _take(bool selfie) async {
    try {
      final bytes = await _pick(selfie: selfie);
      if (bytes == null || !mounted) return;
      setState(() {
        if (selfie) {
          _selfie = bytes;
        } else {
          _document = bytes;
        }
        _outcome = null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(
        () => _outcome = const FacePilotOutcome(
          error: 'No pudimos abrir la cámara o las fotos.',
        ),
      );
    }
  }

  Future<void> _send() async {
    final s = _selfie;
    final d = _document;
    if (_busy || s == null || d == null) return;
    setState(() {
      _busy = true;
      _outcome = null;
    });
    FacePilotOutcome outcome;
    try {
      final data = await _invoke({
        'selfie_base64': base64Encode(s),
        'document_base64': base64Encode(d),
      });
      outcome = FacePilotOutcome.fromResponse(data);
    } catch (_) {
      outcome = const FacePilotOutcome(
        error: 'No se pudo completar la prueba. Inténtalo otra vez.',
      );
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _outcome = outcome;
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final o = _outcome;
    return Card(
      key: const ValueKey('face-pilot-card'),
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.face_retouching_natural_rounded),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Probar verificación facial',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Tómate una selfie y elige la foto de tu carnet. Es solo una prueba del equipo.',
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  key: const ValueKey('face-pilot-selfie'),
                  onPressed: _busy ? null : () => _take(true),
                  icon: Icon(
                    _selfie == null
                        ? Icons.photo_camera_front_rounded
                        : Icons.check_circle_rounded,
                  ),
                  label: Text(
                    _selfie == null ? 'Tomar selfie' : 'Selfie lista',
                  ),
                ),
                OutlinedButton.icon(
                  key: const ValueKey('face-pilot-document'),
                  onPressed: _busy ? null : () => _take(false),
                  icon: Icon(
                    _document == null
                        ? Icons.badge_outlined
                        : Icons.check_circle_rounded,
                  ),
                  label: Text(
                    _document == null
                        ? 'Elegir foto del carnet'
                        : 'Carnet listo',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            FilledButton(
              key: const ValueKey('face-pilot-send'),
              onPressed: (_busy || _selfie == null || _document == null)
                  ? null
                  : _send,
              child: _busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Enviar'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              key: const ValueKey('face-pilot-stored'),
              onPressed: _busy ? null : _compareStored,
              icon: const Icon(Icons.compare_rounded),
              label: const Text('Comparar mis fotos guardadas'),
            ),
            if (o != null) ...[
              const SizedBox(height: 12),
              if (o.error != null)
                Text(o.error!, key: const ValueKey('face-pilot-error'))
              else if (o.docNoFace)
                const Text(
                  'No se encontró ninguna cara en la foto del carnet. Prueba con una foto más nítida.',
                  key: ValueKey('face-pilot-doc-noface'),
                )
              else if (o.noFace)
                const Text(
                  'No se encontró cara en el carnet o en la foto de perfil guardados.',
                  key: ValueKey('face-pilot-noface'),
                )
              else if (o.stored) ...[
                Text(
                  'Carnet guardado vs foto de perfil: ${o.similarityPercent == null ? 'sin dato' : '${o.similarityPercent!.toStringAsFixed(o.similarityPercent! % 1 == 0 ? 0 : 1)} %'}',
                  key: const ValueKey('face-pilot-stored-result'),
                ),
                if (o.autoCropped)
                  const Text(
                    'Carnet recortado automáticamente.',
                    key: ValueKey('face-pilot-cropped'),
                  ),
              ] else ...[
                Text(
                  'Es una persona real: ${o.isLive == null ? 'sin dato' : (o.isLive! ? 'sí' : 'no')}',
                  key: const ValueKey('face-pilot-live'),
                ),
                Text(
                  'Coincide con el carnet: ${o.similarityPercent == null ? 'sin dato' : '${o.similarityPercent!.toStringAsFixed(o.similarityPercent! % 1 == 0 ? 0 : 1)} %'}',
                  key: const ValueKey('face-pilot-similarity'),
                ),
                if (o.autoCropped)
                  const Text(
                    'Carnet recortado automáticamente.',
                    key: ValueKey('face-pilot-cropped'),
                  ),
                Text(
                  'Decisión sugerida: ${facePilotDecisionLabel(o.decision)}',
                  key: const ValueKey('face-pilot-decision'),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}
