import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
    this.status = 'none',
    this.checkPending = false,
    this.reasons = const <String>[],
    this.attemptsLeft,
    this.maxAttempts,
    this.lockedUntil,
  });

  final bool enabled;
  final bool needsIdentity;
  final bool needsSelfie;
  final bool verified;

  /// none, pending, retry, manual_review o approved.
  final String status;
  final bool checkPending;
  final List<String> reasons;

  /// Intentos que le quedan (null si el servidor aún no los informa).
  final int? attemptsLeft;
  final int? maxAttempts;
  final DateTime? lockedUntil;

  bool lockedAt(DateTime now) =>
      lockedUntil != null && now.isBefore(lockedUntil!);

  factory PassengerIdentityState.fromJson(Map<dynamic, dynamic> json) {
    final rawReasons = json['reasons'];
    return PassengerIdentityState(
      enabled: json['enabled'] == true,
      needsIdentity: json['needs_identity'] == true,
      needsSelfie: json['needs_selfie'] == true,
      verified: json['verified'] == true,
      status: json['status']?.toString() ?? 'none',
      checkPending: json['check_pending'] == true,
      reasons: rawReasons is List
          ? rawReasons.map((e) => e.toString()).toList()
          : const <String>[],
      attemptsLeft: (json['attempts_left'] as num?)?.toInt(),
      maxAttempts: (json['max_attempts'] as num?)?.toInt(),
      lockedUntil: DateTime.tryParse(
        json['locked_until']?.toString() ?? '',
      )?.toLocal(),
    );
  }
}

/// Motivo del rechazo en palabras simples para el pasajero.
String passengerIdentityReasonText(List<String> reasons) {
  for (final reason in reasons) {
    switch (reason) {
      case 'not_bolivian':
        return 'El carnet no es boliviano';
      case 'not_identity_document':
        return 'La foto no parece un carnet de identidad';
      case 'expired':
        return 'El carnet está vencido';
      case 'face_mismatch':
      case 'selfie_mismatch':
        return 'La cara de tu selfie no coincide con el carnet';
      case 'liveness_failed':
      case 'selfie_liveness_failed':
        return 'No pudimos confirmar que la selfie sea en vivo';
      case 'country_unknown':
        return 'No pudimos confirmar que el carnet sea boliviano';
      case 'name_unreadable':
        return 'No se lee bien el nombre del carnet';
      case 'number_mismatch':
        return 'El número que escribiste no coincide con el del carnet';
      case 'expiry_mismatch':
        return 'La fecha de vencimiento que escribiste no coincide con la del carnet';
      case 'number_unreadable':
        return 'No se alcanza a leer el número del carnet. Toma la foto con más luz y sin reflejos';
      case 'expiry_unreadable':
        return 'No se alcanza a leer la fecha de vencimiento del carnet. Toma la foto con más luz y sin reflejos';
      case 'face_unavailable':
        return 'No se ve bien la cara del carnet. Toma la foto de frente, con buena luz y sin reflejos';
    }
  }
  return 'No pudimos leer bien tu documento';
}

/// «Podrás volver a probar hoy a las 18:20» / «mañana a las 18:20».
String passengerIdentityLockText(DateTime until, DateTime now) {
  final hh = until.hour.toString().padLeft(2, '0');
  final mm = until.minute.toString().padLeft(2, '0');
  final sameDay =
      until.year == now.year &&
      until.month == now.month &&
      until.day == now.day;
  return 'Podrás volver a probar ${sameDay ? 'hoy' : 'mañana'} a las $hh:$mm.';
}

/// Fecha de vencimiento escrita como dd/mm/aaaa. null si no es una fecha real.
DateTime? parsePassengerCardExpiry(String raw) {
  final m = RegExp(
    r'^(\d{1,2})[/.\-](\d{1,2})[/.\-](\d{4})$',
  ).firstMatch(raw.trim());
  if (m == null) return null;
  final day = int.parse(m.group(1)!);
  final month = int.parse(m.group(2)!);
  final year = int.parse(m.group(3)!);
  if (year < 2000 || year > 2100 || month < 1 || month > 12 || day < 1)
    return null;
  final date = DateTime(year, month, day);
  if (date.month != month || date.day != day) return null;
  return date;
}

/// Número de carnet escrito: entre 5 y 20 letras o cifras.
bool passengerCardNumberValid(String raw) {
  final clean = raw.replaceAll(RegExp(r'[^A-Za-z0-9]'), '');
  return clean.length >= 5 && clean.length <= 20;
}

/// Pone las barras solas mientras se escribe la fecha (dd/mm/aaaa).
class _DateSlashFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final digits = newValue.text.replaceAll(RegExp(r'[^0-9]'), '');
    final cut = digits.length > 8 ? digits.substring(0, 8) : digits;
    final buffer = StringBuffer();
    for (var i = 0; i < cut.length; i++) {
      if (i == 2 || i == 4) buffer.write('/');
      buffer.write(cut[i]);
    }
    final text = buffer.toString();
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}

enum PassengerIdentitySubmitStatus { sent, cancelled, failed, locked }

class PassengerIdentitySubmitResult {
  const PassengerIdentitySubmitResult(this.status);
  final PassengerIdentitySubmitStatus status;
}

/// Lo que necesita la pantalla de verificación (el servicio real o uno de prueba).
abstract class PassengerIdentityActions {
  Future<PassengerIdentityState> fetchState();
  Future<PassengerIdentitySubmitResult> submitIdentity(
    BuildContext context, {
    required String number,
    required DateTime expiry,
  });
  Future<bool?> submitSelfie(BuildContext context);
}

typedef PassengerIdentityCapture =
    Future<XFile?> Function(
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

class PassengerIdentityService implements PassengerIdentityActions {
  PassengerIdentityService(this.client, {PassengerIdentityCapture? capture})
    : capture = capture ?? capturePassengerPhoto;

  final SupabaseClient client;
  final PassengerIdentityCapture capture;

  String get _userId => client.auth.currentUser?.id ?? '';

  @override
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
    await client.storage
        .from('passenger-verification')
        .uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(
            upsert: false,
            contentType: passengerContentType(extension),
          ),
        );
    return path;
  }

  /// Carnet (frente y reverso) y selfie, la primera vez o al reintentar.
  @override
  Future<PassengerIdentitySubmitResult> submitIdentity(
    BuildContext context, {
    required String number,
    required DateTime expiry,
  }) async {
    const cancelled = PassengerIdentitySubmitResult(
      PassengerIdentitySubmitStatus.cancelled,
    );
    const failed = PassengerIdentitySubmitResult(
      PassengerIdentitySubmitStatus.failed,
    );
    final front = await capture(
      context,
      DriverCaptureKind.documentFront,
      'Frente del documento',
      'Carnet de identidad',
      true,
    );
    if (front == null || !context.mounted) return cancelled;
    final back = await capture(
      context,
      DriverCaptureKind.documentBack,
      'Reverso del documento',
      'Carnet de identidad',
      false,
    );
    if (back == null || !context.mounted) return cancelled;
    final selfie = await capture(
      context,
      DriverCaptureKind.face,
      'Selfie',
      'Selfie',
      true,
    );
    if (selfie == null) return cancelled;
    final frontPath = await _upload(front, 'identity_front');
    final backPath = await _upload(back, 'identity_back');
    final selfiePath = await _upload(selfie, 'face_selfie');
    if (frontPath == null || backPath == null || selfiePath == null)
      return failed;
    final res = await client.rpc(
      'passenger_identity_submit_v1',
      params: {
        'p_front': frontPath,
        'p_back': backPath,
        'p_selfie': selfiePath,
        'p_consent_version': kPassengerIdentityConsentVersion,
        'p_document_number': number.trim(),
        'p_expiry_date':
            '${expiry.year.toString().padLeft(4, '0')}-${expiry.month.toString().padLeft(2, '0')}-${expiry.day.toString().padLeft(2, '0')}',
      },
    );
    if (res is Map && res['ok'] == true) {
      kick('identity');
      return const PassengerIdentitySubmitResult(
        PassengerIdentitySubmitStatus.sent,
      );
    }
    if (res is Map && res['error'] == 'locked') {
      return const PassengerIdentitySubmitResult(
        PassengerIdentitySubmitStatus.locked,
      );
    }
    return failed;
  }

  /// Días siguientes: solo la selfie de hoy. null = el pasajero salió sin terminar.
  @override
  Future<bool?> submitSelfie(BuildContext context) async {
    final selfie = await capture(
      context,
      DriverCaptureKind.face,
      'Selfie',
      'Selfie',
      true,
    );
    if (selfie == null) return null;
    final path = await _upload(selfie, 'face_selfie');
    if (path == null) return false;
    final res = await client.rpc(
      'passenger_identity_selfie_v1',
      params: {'p_selfie': path},
    );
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

/// Verificación del documento en el último paso antes de buscar conductor. Devuelve null cuando la función
/// está apagada o no se pudo consultar (se sigue sin bloquear), true si ya puede continuar y false si no
/// pasó la verificación (atrás, error, bloqueo de 24 h o revisión): el viaje no se pide.
Future<bool?> ensurePassengerIdentity(
  BuildContext context, {
  PassengerIdentityActions? service,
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
  if (state.verified && !state.needsIdentity && !state.needsSelfie) return true;
  if (!context.mounted) return false;
  final ok = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    isDismissible: false,
    enableDrag: false,
    builder: (_) =>
        PassengerIdentityGateSheet(service: identity, initial: state),
  );
  return ok == true;
}

enum _GatePhase {
  consent,
  data,
  selfie,
  verifying,
  slow,
  success,
  failed,
  locked,
  sendError,
}

/// Pantalla que bloquea el pedido mientras se verifica el documento: verificando, verificado,
/// no se pudo (con el motivo y los intentos), sin intentos (24 h) y en revisión.
class PassengerIdentityGateSheet extends StatefulWidget {
  const PassengerIdentityGateSheet({
    super.key,
    required this.service,
    required this.initial,
    this.pollInterval = const Duration(seconds: 2),
    this.now,
  });

  final PassengerIdentityActions service;
  final PassengerIdentityState initial;
  final Duration pollInterval;
  final DateTime Function()? now;

  @override
  State<PassengerIdentityGateSheet> createState() =>
      _PassengerIdentityGateSheetState();
}

class _PassengerIdentityGateSheetState
    extends State<PassengerIdentityGateSheet> {
  late _GatePhase _phase;
  late PassengerIdentityState _state = widget.initial;
  Timer? _timer;
  int _ticks = 0;
  bool _selfieMode = false;
  final TextEditingController _numberController = TextEditingController();
  final TextEditingController _expiryController = TextEditingController();
  String? _formError;

  DateTime get _now => widget.now?.call() ?? DateTime.now();

  @override
  void initState() {
    super.initState();
    _phase = _phaseFor(_state);
    if (_phase == _GatePhase.verifying) _startPolling();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _numberController.dispose();
    _expiryController.dispose();
    super.dispose();
  }

  _GatePhase _phaseFor(PassengerIdentityState state) {
    if (state.lockedAt(_now) &&
        (state.needsIdentity ||
            state.status == 'retry' ||
            state.status == 'manual_review')) {
      return _GatePhase.locked;
    }
    if (state.checkPending ||
        (state.status == 'pending' && !state.needsIdentity))
      return _GatePhase.verifying;
    if (state.verified && !state.needsIdentity && !state.needsSelfie)
      return _GatePhase.success;
    if (state.needsSelfie) return _GatePhase.selfie;
    // Sin revisión de administrador: «manual_review» (de un servidor viejo) se trata como un intento fallido.
    if (state.status == 'retry' || state.status == 'manual_review')
      return _GatePhase.failed;
    return _GatePhase.consent;
  }

  void _startPolling() {
    _timer?.cancel();
    _ticks = 0;
    _timer = Timer.periodic(widget.pollInterval, (_) => _poll());
  }

  Future<void> _poll() async {
    _ticks++;
    try {
      final state = await widget.service.fetchState();
      if (!mounted) return;
      final next = _phaseFor(state);
      if (next != _GatePhase.verifying) {
        _timer?.cancel();
        _show(state, next);
        return;
      }
      _state = state;
    } catch (_) {
      // Sigue esperando.
    }
    if (_ticks >= 45 && mounted) {
      _timer?.cancel();
      setState(() => _phase = _GatePhase.slow);
    }
  }

  void _show(PassengerIdentityState state, _GatePhase next) {
    if (next == _GatePhase.success && _selfieMode) {
      Navigator.pop(context, true);
      return;
    }
    setState(() {
      _state = state;
      _phase = next;
    });
  }

  /// Valida lo escrito y recién ahí abre la cámara.
  Future<void> _submitData() async {
    final expiry = parsePassengerCardExpiry(_expiryController.text);
    if (!passengerCardNumberValid(_numberController.text)) {
      setState(
        () =>
            _formError = 'Escribe el número de tu carnet tal como sale en él.',
      );
      return;
    }
    if (expiry == null) {
      setState(
        () => _formError =
            'Escribe la fecha de vencimiento como día/mes/año, por ejemplo 18/02/2032.',
      );
      return;
    }
    final today = _now;
    if (expiry.isBefore(DateTime(today.year, today.month, today.day))) {
      setState(() => _formError = 'Ese carnet ya está vencido.');
      return;
    }
    setState(() => _formError = null);
    await _capture();
  }

  Future<void> _capture() async {
    final expiry = parsePassengerCardExpiry(_expiryController.text);
    if (expiry == null) {
      setState(() => _phase = _GatePhase.data);
      return;
    }
    final result = await widget.service.submitIdentity(
      context,
      number: _numberController.text.trim(),
      expiry: expiry,
    );
    if (!mounted) return;
    switch (result.status) {
      case PassengerIdentitySubmitStatus.cancelled:
        return;
      case PassengerIdentitySubmitStatus.failed:
        setState(() => _phase = _GatePhase.sendError);
        return;
      case PassengerIdentitySubmitStatus.sent:
        setState(() => _phase = _GatePhase.verifying);
        _startPolling();
        return;
      case PassengerIdentitySubmitStatus.locked:
        await _refresh();
        return;
    }
  }

  Future<void> _takeSelfie() async {
    _selfieMode = true;
    final done = await widget.service.submitSelfie(context);
    if (!mounted || done == null) return;
    if (done == false) {
      setState(() => _phase = _GatePhase.sendError);
      return;
    }
    setState(() => _phase = _GatePhase.verifying);
    _startPolling();
  }

  Future<void> _refresh() async {
    try {
      final state = await widget.service.fetchState();
      if (!mounted) return;
      _show(state, _phaseFor(state));
    } catch (_) {
      if (mounted) setState(() => _phase = _GatePhase.sendError);
    }
  }

  void _close(bool ok) => Navigator.pop(context, ok);

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    Widget title(String value) => Text(
      value,
      textAlign: TextAlign.center,
      style: text.titleLarge?.copyWith(fontWeight: FontWeight.w800),
    );
    Widget icon(IconData data, Color color) => Container(
      width: 56,
      height: 56,
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .14),
        shape: BoxShape.circle,
      ),
      child: Icon(data, color: color, size: 30),
    );
    Widget body(String value) => Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Text(value, textAlign: TextAlign.center),
    );
    Widget button(
      String label,
      VoidCallback onTap, {
      bool primary = true,
      Key? key,
    }) => Padding(
      padding: const EdgeInsets.only(top: 14),
      child: SizedBox(
        width: double.infinity,
        child: primary
            ? FilledButton(key: key, onPressed: onTap, child: Text(label))
            : OutlinedButton(key: key, onPressed: onTap, child: Text(label)),
      ),
    );
    Widget attempts() {
      final max = _state.maxAttempts ?? 3;
      final left = _state.attemptsLeft;
      if (left == null) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < max; i++)
                  Container(
                    width: 26,
                    height: 8,
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    decoration: BoxDecoration(
                      color: i < left
                          ? const Color(0xFF1565C0)
                          : const Color(0xFFD0D5DC),
                      borderRadius: BorderRadius.circular(9),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Te quedan $left de $max intentos',
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
          ],
        ),
      );
    }

    final List<Widget> children;
    final String key;
    switch (_phase) {
      case _GatePhase.consent:
        key = 'passenger-identity-consent';
        children = [
          icon(Icons.badge_outlined, const Color(0xFF1565C0)),
          title(passengerIdentityTitle),
          body(documentReviewConsentText),
          body(passengerIdentityExplainText),
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              passengerIdentityTermsText,
              textAlign: TextAlign.center,
              style: text.bodySmall,
            ),
          ),
          button(
            'Aceptar y continuar',
            () => setState(() => _phase = _GatePhase.data),
            key: const Key('passenger-identity-accept'),
          ),
          button('Ahora no', () => _close(false), primary: false),
        ];
      case _GatePhase.data:
        key = 'passenger-identity-data';
        children = [
          icon(Icons.edit_note_rounded, const Color(0xFF1565C0)),
          title('Datos de tu carnet'),
          body(
            'Escribe tu número de carnet y la fecha de vencimiento. Los compararemos con la foto.',
          ),
          Padding(
            padding: const EdgeInsets.only(top: 14),
            child: TextField(
              key: const Key('passenger-identity-number'),
              controller: _numberController,
              textCapitalization: TextCapitalization.characters,
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9 \-]')),
                LengthLimitingTextInputFormatter(24),
              ],
              decoration: const InputDecoration(
                labelText: 'Número de carnet',
                hintText: 'Ej. 12345678',
                border: OutlineInputBorder(),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: TextField(
              key: const Key('passenger-identity-expiry'),
              controller: _expiryController,
              keyboardType: TextInputType.number,
              inputFormatters: [_DateSlashFormatter()],
              decoration: const InputDecoration(
                labelText: 'Fecha de vencimiento',
                hintText: 'dd/mm/aaaa',
                border: OutlineInputBorder(),
              ),
            ),
          ),
          if (_formError != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(
                _formError!,
                key: const Key('passenger-identity-form-error'),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Color(0xFFB3261E),
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          button(
            'Continuar y tomar fotos',
            _submitData,
            key: const Key('passenger-identity-data-continue'),
          ),
          button('Ahora no', () => _close(false), primary: false),
        ];
      case _GatePhase.selfie:
        key = 'passenger-identity-selfie';
        children = [
          icon(Icons.face_retouching_natural, const Color(0xFF1565C0)),
          title('Selfie de hoy'),
          body(
            'Para tu seguridad, toma una selfie rápida antes de pedir tu viaje.',
          ),
          button('Tomar selfie', _takeSelfie),
          button('Ahora no', () => _close(false), primary: false),
        ];
      case _GatePhase.verifying:
        key = 'passenger-identity-verifying';
        children = [
          icon(Icons.badge_outlined, const Color(0xFF1565C0)),
          title('Estamos verificando tu documento'),
          body('Esto toma unos segundos. No cierres la app.'),
          const Padding(
            padding: EdgeInsets.only(top: 14),
            child: LinearProgressIndicator(minHeight: 6),
          ),
        ];
      case _GatePhase.slow:
        key = 'passenger-identity-slow';
        children = [
          icon(Icons.hourglass_bottom_rounded, const Color(0xFFEF6C00)),
          title('Está tardando más de lo normal'),
          body(
            'Seguimos verificando tu documento. Vuelve a pedir tu viaje en unos minutos.',
          ),
          button('Entendido', () => _close(false)),
        ];
      case _GatePhase.success:
        key = 'passenger-identity-success';
        children = [
          icon(Icons.check_circle_rounded, const Color(0xFF17A34A)),
          title('Documento verificado exitosamente'),
          body('Ya puedes pedir tu viaje.'),
          button(
            'Continuar con mi viaje',
            () => _close(true),
            key: const Key('passenger-identity-continue'),
          ),
        ];
      case _GatePhase.failed:
        key = 'passenger-identity-failed';
        children = [
          icon(Icons.warning_amber_rounded, const Color(0xFFD92D20)),
          title('No pudimos verificar tu documento'),
          Container(
            margin: const EdgeInsets.only(top: 10),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xFFFDECEA),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              'Motivo: ${passengerIdentityReasonText(_state.reasons)}',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Color(0xFFB3261E),
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          attempts(),
          button(
            'Volver a subir',
            () => setState(() => _phase = _GatePhase.data),
            key: const Key('passenger-identity-retry'),
          ),
          button('Ahora no', () => _close(false), primary: false),
        ];
      case _GatePhase.locked:
        key = 'passenger-identity-locked';
        final until = _state.lockedUntil;
        children = [
          icon(Icons.hourglass_top_rounded, const Color(0xFFEF6C00)),
          title('Llegaste al límite de intentos'),
          attempts(),
          body('Intenta de nuevo en 24 horas.'),
          if (until != null)
            Text(
              passengerIdentityLockText(until, _now),
              textAlign: TextAlign.center,
            ),
          button('Entendido', () => _close(false)),
        ];
      case _GatePhase.sendError:
        key = 'passenger-identity-send-error';
        children = [
          icon(Icons.cloud_off_rounded, const Color(0xFFD92D20)),
          title('No se pudo enviar tu documento'),
          body('Revisa tu conexión e intenta de nuevo.'),
          button('Intentar de nuevo', () {
            if (_selfieMode) {
              _takeSelfie();
            } else {
              _capture();
            }
          }),
          button('Ahora no', () => _close(false), primary: false),
        ];
    }
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
        child: Column(
          key: Key(key),
          mainAxisSize: MainAxisSize.min,
          children: children,
        ),
      ),
    );
  }
}
