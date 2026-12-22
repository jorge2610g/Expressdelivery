import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'design/passenger_palette.dart';
import 'driver_guided_capture.dart';
import 'driver_photo_upload.dart';
import 'passenger_verification.dart';

// Foto del pasajero (docs/maquetas/flujo-pasajero/ESPECIFICACION.md, 4.21, punto
// 10; capturas 27g a 27s). Sin carnet: en el primer viaje una selfie de una
// persona real queda como foto de perfil; la selfie del día se compara con ella
// y no la cambia; la foto solo se cambia desde el Perfil. El interruptor y todas
// las decisiones son del servidor (función `passenger-photo-check`).

/// Versión del texto de aceptación que ve el pasajero. Se guarda con la fecha.
const String kPassengerPhotoConsentVersion = 'pasajero-foto-2026-12';

enum PassengerPhotoKind {
  first('first_photo'),
  daily('daily_photo'),
  profile('profile_photo');

  const PassengerPhotoKind(this.code);
  final String code;
}

/// Estado leído de `passenger_photo_state_v1()`.
class PassengerPhotoState {
  const PassengerPhotoState({
    required this.enabled,
    this.needs,
    this.inReview = false,
  });

  final bool enabled;

  /// Lo que falta antes de pedir un viaje, o null si no falta nada.
  final PassengerPhotoKind? needs;

  /// La foto nueva no coincidió con la anterior y la revisa Express.
  final bool inReview;

  factory PassengerPhotoState.fromJson(Map<dynamic, dynamic> json) =>
      PassengerPhotoState(
        enabled: json['enabled'] == true,
        needs: switch (json['needs']) {
          'first_photo' => PassengerPhotoKind.first,
          'daily_photo' => PassengerPhotoKind.daily,
          _ => null,
        },
        inReview: json['in_review'] == true,
      );
}

enum PassengerPhotoDecision { approved, rejected, review, unavailable, limit }

class PassengerPhotoResult {
  const PassengerPhotoResult(this.decision, {this.reason, this.allowed = false});

  final PassengerPhotoDecision decision;

  /// no_face, not_live o mismatch.
  final String? reason;

  /// El viaje se puede pedir.
  final bool allowed;

  factory PassengerPhotoResult.fromJson(Object? json) {
    if (json is! Map) {
      return const PassengerPhotoResult(PassengerPhotoDecision.unavailable);
    }
    if (json['error'] == 'daily_limit') {
      return const PassengerPhotoResult(PassengerPhotoDecision.limit);
    }
    return PassengerPhotoResult(
      json['ok'] != true
          ? PassengerPhotoDecision.unavailable
          : switch (json['decision']) {
              'approved' => PassengerPhotoDecision.approved,
              'rejected' => PassengerPhotoDecision.rejected,
              'review' => PassengerPhotoDecision.review,
              _ => PassengerPhotoDecision.unavailable,
            },
      reason: json['reason']?.toString(),
      allowed: json['ok'] == true && json['allowed'] == true,
    );
  }
}

/// Lo que necesita el recorrido (el servicio real o uno de prueba).
abstract class PassengerPhotoActions {
  Future<PassengerPhotoState> fetchState();
  Future<Uint8List?> capture(BuildContext context, {required bool showPrep});
  Future<PassengerPhotoResult> check(PassengerPhotoKind kind, Uint8List photo);
  Future<bool> skipFirstPhoto();
}

/// Cámara guiada con los colores del pasajero, sin galería. En la app usa la
/// cámara del sistema, como el conductor.
Future<XFile?> capturePassengerFace(
  BuildContext context, {
  required bool showPrep,
}) {
  final picker = ImagePicker();
  final base = Theme.of(context);
  final accent = PassengerPalette.accent(context);
  return showDriverGuidedCapture(
    context,
    kind: DriverCaptureKind.face,
    title: 'Foto de perfil',
    subject: 'Foto de perfil',
    showPrep: showPrep,
    allowGallery: false,
    theme: base.copyWith(
      colorScheme: base.colorScheme.copyWith(
        primary: accent,
        onPrimary: PassengerPalette.isDark(context)
            ? PassengerPalette.ink
            : Colors.white,
        onSurface: PassengerPalette.text(context),
        onSurfaceVariant: PassengerPalette.muted(context),
        surfaceContainerHighest: PassengerPalette.soft(context),
        outlineVariant: PassengerPalette.border(context),
      ),
      scaffoldBackgroundColor: PassengerPalette.surface(context),
    ),
    pickFallback: (source) =>
        pickDriverPhoto(picker, source: source, frontCamera: true),
  );
}

class PassengerPhotoService implements PassengerPhotoActions {
  PassengerPhotoService(this.client);

  final SupabaseClient client;
  String? _lastPath;

  @override
  Future<PassengerPhotoState> fetchState() async {
    final raw = await client.rpc('passenger_photo_state_v1');
    if (raw is! Map) {
      throw StateError('Respuesta inesperada de passenger_photo_state_v1');
    }
    return PassengerPhotoState.fromJson(raw);
  }

  @override
  Future<Uint8List?> capture(
    BuildContext context, {
    required bool showPrep,
  }) async =>
      (await capturePassengerFace(context, showPrep: showPrep))?.readAsBytes();

  @override
  Future<PassengerPhotoResult> check(
    PassengerPhotoKind kind,
    Uint8List photo,
  ) async {
    const unavailable =
        PassengerPhotoResult(PassengerPhotoDecision.unavailable);
    final userId = client.auth.currentUser?.id;
    if (userId == null || driverPhotoTooLarge(photo.length)) return unavailable;
    final png = photo.length > 1 && photo[0] == 0x89 && photo[1] == 0x50;
    final path = passengerVerificationObjectPath(
      userId: userId,
      documentType: 'face_selfie',
      extension: png ? 'png' : 'jpg',
      timestampMs: DateTime.now().millisecondsSinceEpoch,
    );
    try {
      await client.storage.from('passenger-verification').uploadBinary(
            path,
            photo,
            fileOptions: FileOptions(
              upsert: false,
              contentType: png ? 'image/png' : 'image/jpeg',
            ),
          );
      _lastPath = path;
      final response = await client.functions.invoke(
        'passenger-photo-check',
        body: {
          'kind': kind.code,
          'path': path,
          if (kind == PassengerPhotoKind.first)
            'consent': kPassengerPhotoConsentVersion,
        },
      ).timeout(const Duration(seconds: 50));
      return PassengerPhotoResult.fromJson(response.data);
    } catch (error, stack) {
      debugPrint('Express passenger photo check failed: $error\n$stack');
      // Sin respuesta, la selfie del día no corta el viaje. Si antes no se pudo
      // confirmar que era la misma persona, el servidor igual lo rechaza.
      return PassengerPhotoResult(
        PassengerPhotoDecision.unavailable,
        allowed: kind == PassengerPhotoKind.daily,
      );
    }
  }

  @override
  Future<bool> skipFirstPhoto() async {
    try {
      final raw = await client.rpc(
        'passenger_photo_skip_v1',
        params: {'p_path': _lastPath},
      );
      return raw is Map && raw['ok'] == true;
    } catch (_) {
      return false;
    }
  }
}

/// Antes de pedir un viaje. null = apagado o no se pudo consultar (se sigue
/// como siempre; el servidor igual lo exige), true = puede pedir, false = no.
Future<bool?> ensurePassengerPhoto(
  BuildContext context, {
  PassengerPhotoActions? service,
}) async {
  final photo = service ?? PassengerPhotoService(Supabase.instance.client);
  final PassengerPhotoState state;
  try {
    state = await photo.fetchState();
  } catch (error, stack) {
    debugPrint('Express passenger photo state failed: $error\n$stack');
    return null;
  }
  if (!state.enabled) return null;
  final kind = state.needs;
  if (kind == null) return true;
  if (!context.mounted) return false;
  final decision = await showPassengerPhotoFlow(context, kind, service: photo);
  return decision ?? false;
}

/// Abre el recorrido. true = terminó bien.
Future<bool?> showPassengerPhotoFlow(
  BuildContext context,
  PassengerPhotoKind kind, {
  PassengerPhotoActions? service,
}) =>
    Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        fullscreenDialog: true,
        builder: (_) => PassengerPhotoFlowPage(
          kind: kind,
          service: service ?? PassengerPhotoService(Supabase.instance.client),
        ),
      ),
    );

enum _Step { ask, checking, rejected, failed, review, limit }

class PassengerPhotoFlowPage extends StatefulWidget {
  const PassengerPhotoFlowPage({
    super.key,
    required this.kind,
    required this.service,
  });

  final PassengerPhotoKind kind;
  final PassengerPhotoActions service;

  @override
  State<PassengerPhotoFlowPage> createState() => _PassengerPhotoFlowPageState();
}

class _PassengerPhotoFlowPageState extends State<PassengerPhotoFlowPage> {
  _Step _step = _Step.ask;
  Uint8List? _photo;
  PassengerPhotoResult? _result;
  bool _busy = false;

  bool get _first => widget.kind == PassengerPhotoKind.first;
  bool get _daily => widget.kind == PassengerPhotoKind.daily;
  bool get _profile => widget.kind == PassengerPhotoKind.profile;

  @override
  void initState() {
    super.initState();
    // Desde el Perfil no hay pantalla previa: abre la preparación de la cámara.
    if (_profile) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _take(showPrep: true);
      });
    }
  }

  void _close(bool ok) => Navigator.of(context).pop(ok);

  Future<void> _take({required bool showPrep}) async {
    if (_busy) return;
    _busy = true;
    Uint8List? photo;
    try {
      photo = await widget.service.capture(context, showPrep: showPrep);
    } finally {
      _busy = false;
    }
    if (!mounted) return;
    if (photo == null) {
      if (_profile && _step == _Step.ask) _close(false);
      return;
    }
    _photo = photo;
    await _check();
  }

  Future<void> _check() async {
    final photo = _photo;
    if (photo == null || _busy) return;
    _busy = true;
    setState(() => _step = _Step.checking);
    final result = await widget.service.check(widget.kind, photo);
    _busy = false;
    if (!mounted) return;
    if (result.decision == PassengerPhotoDecision.approved || result.allowed) {
      if (result.decision == PassengerPhotoDecision.approved && !_daily) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(
            content: Text(
              _first ? 'Foto de perfil guardada.' : 'Foto actualizada.',
            ),
          ),
        );
      }
      _close(true);
      return;
    }
    setState(() {
      _result = result;
      _step = switch (result.decision) {
        PassengerPhotoDecision.rejected => _Step.rejected,
        PassengerPhotoDecision.review => _Step.review,
        PassengerPhotoDecision.limit => _Step.limit,
        _ => _Step.failed,
      };
    });
  }

  Future<void> _skip() async {
    if (_busy) return;
    _busy = true;
    final ok = await widget.service.skipFirstPhoto();
    _busy = false;
    if (!mounted) return;
    if (ok) {
      _close(true);
      return;
    }
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      const SnackBar(
        content: Text('No pudimos continuar. Revisa tu conexión y reintenta.'),
      ),
    );
  }

  Widget _primary(String label, VoidCallback onTap) => SizedBox(
        width: double.infinity,
        height: 52,
        child: FilledButton(
          onPressed: onTap,
          style: FilledButton.styleFrom(
            backgroundColor: PassengerPalette.blue,
            foregroundColor: Colors.white,
            shape: const StadiumBorder(),
            textStyle:
                const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          ),
          child: Text(label),
        ),
      );

  Widget _outlined(String label, VoidCallback onTap) => Padding(
        padding: const EdgeInsets.only(top: 10),
        child: SizedBox(
          width: double.infinity,
          height: 52,
          child: OutlinedButton(
            onPressed: onTap,
            style: OutlinedButton.styleFrom(
              foregroundColor: PassengerPalette.accent(context),
              side: BorderSide(
                color: PassengerPalette.isDark(context)
                    ? PassengerPalette.border(context)
                    : PassengerPalette.fieldLine,
              ),
              shape: const StadiumBorder(),
              textStyle:
                  const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),
            child: Text(label),
          ),
        ),
      );

  Widget _text(String label, VoidCallback onTap) => Padding(
        padding: const EdgeInsets.only(top: 6),
        child: TextButton(
          onPressed: onTap,
          style: TextButton.styleFrom(
            foregroundColor: PassengerPalette.accent(context),
            minimumSize: const Size(double.infinity, 48),
            textStyle:
                const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
          ),
          child: Text(label),
        ),
      );

  Widget _title(String value) => Text(
        value,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 24,
          height: 1.2,
          fontWeight: FontWeight.w900,
          color: PassengerPalette.text(context),
        ),
      );

  Widget _body(String value) => Text(
        value,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 16,
          height: 1.45,
          color: PassengerPalette.muted(context),
        ),
      );

  /// Contenido centrado que se desplaza en pantallas bajas.
  Widget _centered(List<Widget> children) => Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(mainAxisSize: MainAxisSize.min, children: children),
          ),
        ),
      );

  Widget _outcome({
    required IconData icon,
    required Color color,
    required String title,
    required String text,
    required List<Widget> actions,
  }) =>
      Semantics(
        liveRegion: true,
        child: _centered([
          Icon(icon, size: 56, color: color),
          const SizedBox(height: 16),
          _title(title),
          const SizedBox(height: 10),
          _body(text),
          const SizedBox(height: 24),
          ...actions,
        ]),
      );

  Widget _ask() => Column(
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: IconButton(
              tooltip: 'Volver',
              onPressed: () => _close(false),
              icon: Icon(
                Icons.arrow_back_rounded,
                color: PassengerPalette.text(context),
              ),
            ),
          ),
          Expanded(
            child: _centered([
              Container(
                width: 112,
                height: 112,
                decoration: BoxDecoration(
                  color: PassengerPalette.accentSoft(context),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  _daily ? Icons.face_rounded : Icons.add_a_photo_rounded,
                  size: 56,
                  color: PassengerPalette.accent(context),
                ),
              ),
              const SizedBox(height: 22),
              _title(
                _daily
                    ? 'Selfie de hoy'
                    : 'Tómate una selfie para tu primer viaje',
              ),
              const SizedBox(height: 10),
              _body(
                _daily
                    ? 'Para tu seguridad, toma una selfie rápida antes de pedir tu viaje. Tu foto de perfil no cambia.'
                    : 'Comprobamos que eres una persona real y queda como tu foto de perfil. No necesitas tu carnet.',
              ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
            child: Column(
              children: [
                if (_first)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: Text(
                      'Al continuar aceptas los términos y condiciones y el uso de tu foto para esta verificación.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.4,
                        color: PassengerPalette.muted(context),
                      ),
                    ),
                  ),
                _primary('Tomar selfie', () => _take(showPrep: true)),
                _text('Ahora no', () => _close(false)),
              ],
            ),
          ),
        ],
      );

  Widget _checking() {
    final photo = _photo;
    return Semantics(
      liveRegion: true,
      child: _centered([
        SizedBox(
          width: 152,
          height: 152,
          child: Stack(
            alignment: Alignment.center,
            children: [
              SizedBox(
                width: 146,
                height: 146,
                child: CircularProgressIndicator(
                  strokeWidth: 6,
                  color: PassengerPalette.accent(context),
                  backgroundColor: PassengerPalette.accentSoft(context),
                ),
              ),
              ClipOval(
                child: SizedBox(
                  width: 128,
                  height: 128,
                  child: photo == null
                      ? null
                      : Image.memory(
                          photo,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => ColoredBox(
                            color: PassengerPalette.soft(context),
                          ),
                        ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        _title('Comprobando tu foto…'),
        const SizedBox(height: 10),
        _body(
          _daily
              ? 'Revisamos que seas tú. Tarda unos segundos.'
              : 'Revisamos que sea una persona real. Tarda unos segundos.',
        ),
      ]),
    );
  }

  String get _why {
    final reason = switch (_result?.reason) {
      'no_face' => 'No vemos tu cara en la foto.',
      'mismatch' => 'La cara no coincide con tu foto de perfil.',
      _ =>
        'Tiene que ser una foto tuya, tomada en el momento. No sirven dibujos ni fotos de otra foto.',
    };
    return _first ? reason : '$reason Tu foto de perfil no cambió.';
  }

  @override
  Widget build(BuildContext context) {
    final close = _text('Cerrar', () => _close(false));
    final Widget child = switch (_step) {
      _Step.ask => _profile ? const SizedBox.shrink() : _ask(),
      _Step.checking => _checking(),
      _Step.rejected => _outcome(
          icon: Icons.no_accounts_rounded,
          color: PassengerPalette.red,
          title: _daily
              ? 'No pudimos confirmar que eres tú'
              : 'No aceptamos esta foto',
          text: _why,
          actions: [
            _primary('Tomar otra foto', () => _take(showPrep: false)),
            close,
          ],
        ),
      _Step.failed => _outcome(
          icon: Icons.cloud_off_rounded,
          color: PassengerPalette.orange,
          title: 'No pudimos comprobar tu foto',
          text: _first
              ? 'Reintenta, o pide tu viaje y te la pedimos la próxima vez.'
              : 'Intenta de nuevo en unos minutos. Tu foto de perfil no cambió.',
          actions: [
            _primary('Reintentar', _check),
            if (_first) _outlined('Pedir mi viaje sin foto', _skip),
            close,
          ],
        ),
      _Step.review => _outcome(
          icon: Icons.hourglass_top_rounded,
          color: PassengerPalette.accent(context),
          title: 'Tu foto quedó en revisión',
          text:
              'No se parece a tu foto anterior, así que la revisa una persona de Express. Mientras tanto sigue tu foto de siempre.',
          actions: [_primary('Entendido', () => _close(true))],
        ),
      _Step.limit => _outcome(
          icon: Icons.hourglass_top_rounded,
          color: PassengerPalette.orange,
          title: 'Llegaste al límite de intentos',
          text: 'Intenta de nuevo en 24 horas.',
          actions: [_primary('Entendido', () => _close(false))],
        ),
    };
    return PopScope(
      canPop: _step != _Step.checking,
      child: Scaffold(
        backgroundColor: PassengerPalette.surface(context),
        body: SafeArea(child: child),
      ),
    );
  }
}

/// Retrato del pasajero en su Perfil: su foto comprobada y, si no tiene, lo que
/// se veía antes ([fallback]). Con [onChange] lleva el botón de cámara.
class PassengerPortrait extends StatefulWidget {
  const PassengerPortrait({
    super.key,
    required this.path,
    required this.fallback,
    this.onChange,
    this.load,
  });

  final String? path;
  final Widget fallback;
  final VoidCallback? onChange;

  /// Solo para pruebas: reemplaza la descarga.
  final Future<Uint8List> Function(String path)? load;

  @override
  State<PassengerPortrait> createState() => _PassengerPortraitState();
}

class _PassengerPortraitState extends State<PassengerPortrait> {
  Uint8List? _bytes;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(PassengerPortrait oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.path != widget.path) _load();
  }

  Future<void> _load() async {
    final path = widget.path?.trim() ?? '';
    if (path.isEmpty) {
      if (_bytes != null) setState(() => _bytes = null);
      return;
    }
    try {
      final bytes = await (widget.load ??
          Supabase.instance.client.storage
              .from('passenger-profile')
              .download)(path);
      if (mounted && widget.path?.trim() == path) {
        setState(() => _bytes = bytes);
      }
    } catch (_) {
      // Sin conexión: queda lo que ya se veía.
    }
  }

  @override
  Widget build(BuildContext context) {
    final bytes = _bytes;
    final portrait = bytes == null
        ? widget.fallback
        : ClipOval(
            child: Image.memory(
              bytes,
              key: const Key('passenger-portrait-photo'),
              width: 86,
              height: 86,
              fit: BoxFit.cover,
              gaplessPlayback: true,
              errorBuilder: (_, __, ___) => widget.fallback,
            ),
          );
    final onChange = widget.onChange;
    if (onChange == null) return portrait;
    return Semantics(
      button: true,
      label: 'Cambiar foto de perfil',
      child: GestureDetector(
        key: const Key('passenger-portrait-change'),
        behavior: HitTestBehavior.opaque,
        onTap: onChange,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            portrait,
            Positioned(
              right: -4,
              bottom: -4,
              child: Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: PassengerPalette.blue,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: PassengerPalette.surface(context),
                    width: 2,
                  ),
                ),
                child: const Icon(
                  Icons.photo_camera_rounded,
                  size: 16,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
