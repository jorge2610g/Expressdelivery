import 'design/passenger_palette.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show AuthChangeEvent, FunctionException, PostgrestException;

import 'core/supabase_client.dart';

/// Estado que devuelve `whatsapp_verification_status_v1`.
class WhatsAppVerificationStatus {
  const WhatsAppVerificationStatus({
    required this.required,
    required this.verified,
    this.phone,
  });

  final bool required;
  final bool verified;
  final String? phone;

  factory WhatsAppVerificationStatus.fromJson(dynamic raw) {
    final map = raw is Map ? Map<String, dynamic>.from(raw) : const {};
    return WhatsAppVerificationStatus(
      required: map['required'] == true,
      verified: map['verified'] == true,
      phone: map['phone']?.toString(),
    );
  }
}

/// Código de 6 dígitos que la persona copió desde el WhatsApp («Copiar código»).
/// Solo acepta un texto que sea exactamente 6 dígitos, para no pegar cualquier cosa.
String? whatsAppCodeFromClipboard(String? text) {
  final value = (text ?? '').trim();
  return RegExp(r'^\d{6}$').hasMatch(value) ? value : null;
}

/// Mensaje claro para cada error que devuelve la función `whatsapp-verify`.
String whatsAppVerificationErrorText(String? code) {
  switch (code) {
    case 'wrong_code':
      return 'Ese código no es correcto. Revísalo e inténtalo de nuevo.';
    case 'expired':
      return 'El código venció. Pide uno nuevo.';
    case 'too_many':
      return 'Hiciste muchos intentos. Espera un rato y pide un código nuevo.';
    case 'wait':
      return 'Espera unos segundos antes de pedir otro código.';
    case 'send_failed':
      return 'No pudimos enviar el WhatsApp. Revisa que el número sea correcto e inténtalo de nuevo.';
    case 'bad_code':
      return 'Escribe los 6 dígitos del código.';
    case 'phone_daily_limit':
      return 'Ya pediste varios códigos para este número hoy. Inténtalo mañana.';
    case 'user_daily_limit':
      return 'Hiciste muchos intentos hoy. Inténtalo mañana.';
    case 'global_daily_limit':
      return 'Hay muchas solicitudes en este momento. Inténtalo más tarde.';
    case 'phone_in_use':
      return 'Ese número ya está registrado en otra cuenta.';
    case 'invalid_phone':
      return 'Escribe un número válido con código de país.';
    case 'same_phone':
      return 'Ese ya es tu número actual.';
    default:
      return 'No se pudo completar. Inténtalo de nuevo.';
  }
}

/// Pide verificar el número por WhatsApp cuando el panel lo exige:
/// «Verificar WhatsApp» (cuentas nuevas) o «WhatsApp crítico» (todas).
///
/// Si no se puede consultar o el envío de WhatsApp aún no está configurado,
/// la app NO se bloquea.
class WhatsAppVerificationGate extends StatefulWidget {
  const WhatsAppVerificationGate({
    super.key,
    required this.child,
    this.onSignOut,
    this.statusLoader,
    this.interval = const Duration(minutes: 5),
    this.invoker,
  });

  final Widget child;
  final Future<void> Function()? onSignOut;
  final Future<WhatsAppVerificationStatus> Function()? statusLoader;
  final Duration interval;
  // Para pruebas: reemplaza la llamada a la función whatsapp-verify.
  final Future<Map<String, dynamic>> Function(Map<String, dynamic> body)?
  invoker;

  @override
  State<WhatsAppVerificationGate> createState() =>
      _WhatsAppVerificationGateState();
}

class _WhatsAppVerificationGateState extends State<WhatsAppVerificationGate> {
  StreamSubscription<dynamic>? _authSub;
  Timer? _timer;
  bool _checking = false;
  WhatsAppVerificationStatus? _status;

  @override
  void initState() {
    super.initState();
    try {
      _authSub = supabase.auth.onAuthStateChange.listen((event) {
        if (event.event == AuthChangeEvent.signedOut) {
          if (mounted) setState(() => _status = null);
        } else if (event.session != null) {
          _check();
        }
      });
    } catch (_) {}
    _timer = Timer.periodic(widget.interval, (_) => _check());
    _check();
  }

  @override
  void dispose() {
    _authSub?.cancel();
    _timer?.cancel();
    super.dispose();
  }

  Future<WhatsAppVerificationStatus> _load() async {
    final loader = widget.statusLoader;
    if (loader != null) return loader();
    final value = await supabase.rpc('whatsapp_verification_status_v1');
    return WhatsAppVerificationStatus.fromJson(value);
  }

  Future<void> _check() async {
    if (_checking) return;
    if (widget.statusLoader == null && supabase.auth.currentSession == null) {
      return;
    }
    _checking = true;
    try {
      final status = await _load();
      if (mounted) setState(() => _status = status);
    } catch (_) {
      // Sin conexión o sin la función en el servidor: no se bloquea a nadie.
    } finally {
      _checking = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final status = _status;
    final blocked = status != null && status.required;
    return Stack(
      children: [
        widget.child,
        if (blocked)
          Positioned.fill(
            // La compuerta vive en MaterialApp.builder, encima del Navigator, donde
            // no hay Overlay. Sin uno propio, tocar o escribir en el campo del código
            // falla con "Null check operator" en Overlay.of (TextSelectionOverlay).
            child: Overlay.wrap(
              child: WhatsAppVerificationPage(
                phone: status.phone ?? '',
                onVerified: _check,
                onSignOut: widget.onSignOut,
                invoker: widget.invoker,
                onNotConfigured: () {
                  if (mounted) {
                    setState(
                      () => _status = const WhatsAppVerificationStatus(
                        required: false,
                        verified: false,
                      ),
                    );
                  }
                },
              ),
            ),
          ),
      ],
    );
  }
}

/// Pantalla de verificación. Si [newPhone] no es nulo, verifica ese número
/// NUEVO (cambio de número): el servidor lo guarda solo al confirmar el código.
/// [onClose] muestra el botón «Cerrar» (verificación al pedir viaje, al
/// ponerse en línea o al cambiar de número).
class WhatsAppVerificationPage extends StatefulWidget {
  const WhatsAppVerificationPage({
    super.key,
    required this.phone,
    required this.onVerified,
    required this.onNotConfigured,
    this.onSignOut,
    this.onClose,
    this.newPhone,
    this.invoker,
  });

  final String phone;
  final String? newPhone;
  final Future<void> Function() onVerified;
  final VoidCallback onNotConfigured;
  final Future<void> Function()? onSignOut;
  final VoidCallback? onClose;
  final Future<Map<String, dynamic>> Function(Map<String, dynamic> body)?
  invoker;

  @override
  State<WhatsAppVerificationPage> createState() =>
      _WhatsAppVerificationPageState();
}

class _WhatsAppVerificationPageState extends State<WhatsAppVerificationPage>
    with WidgetsBindingObserver {
  bool get _isChange => widget.newPhone != null;
  String get _target => widget.newPhone ?? widget.phone;

  final _code = TextEditingController();
  String? _lastPasted;
  bool _sent = false;
  bool _busy = false;
  String? _error;
  int _cooldown = 0;
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _tick?.cancel();
    _code.dispose();
    super.dispose();
  }

  // Al volver del WhatsApp con el código copiado, se escribe solo.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _pasteFromClipboard(auto: true);
  }

  Future<void> _pasteFromClipboard({bool auto = false}) async {
    if (!_sent || _busy) return;
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      final code = whatsAppCodeFromClipboard(data?.text);
      if (code == null || !mounted) return;
      if (auto && code == _lastPasted) return;
      _lastPasted = code;
      _code.text = code;
      _confirm();
    } catch (_) {
      // Sin permiso para leer el portapapeles: queda el botón «Pegar código».
    }
  }

  void _startCooldown(int seconds) {
    _tick?.cancel();
    setState(() => _cooldown = seconds);
    _tick = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      setState(() => _cooldown = _cooldown > 0 ? _cooldown - 1 : 0);
      if (_cooldown == 0) t.cancel();
    });
  }

  Future<Map<String, dynamic>> _call(Map<String, dynamic> body) async {
    final invoker = widget.invoker;
    if (invoker != null) return invoker(body);
    try {
      final response = await supabase.functions.invoke(
        'whatsapp-verify',
        body: body,
      );
      return response.data is Map
          ? Map<String, dynamic>.from(response.data as Map)
          : <String, dynamic>{};
    } on FunctionException catch (e) {
      // Las respuestas 4xx/5xx traen el código estable en el cuerpo.
      if (e.details is Map) return Map<String, dynamic>.from(e.details as Map);
      if (e.status == 503) return <String, dynamic>{'error': 'not_configured'};
      return <String, dynamic>{};
    }
  }

  Future<void> _send() async {
    if (_busy || _cooldown > 0) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final data = await _call(
        _isChange
            ? {'action': 'send_change', 'phone': widget.newPhone}
            : {'action': 'send'},
      );
      if (!mounted) return;
      if (data['error']?.toString() == 'not_configured') {
        // El envío por WhatsApp aún no está conectado: no se deja a nadie fuera.
        widget.onNotConfigured();
        return;
      }
      if (data['ok'] == true && data['applied'] == true) {
        // Verificación apagada en tu zona: el número ya se cambió sin código.
        await widget.onVerified();
        return;
      }
      if (data['ok'] == true) {
        setState(() => _sent = true);
        _startCooldown((data['resend_in'] as num?)?.toInt() ?? 45);
      } else {
        setState(
          () =>
              _error = whatsAppVerificationErrorText(data['error']?.toString()),
        );
      }
    } catch (error) {
      if (!mounted) return;
      if (error.toString().contains('not_configured') ||
          error.toString().contains('503')) {
        // El envío por WhatsApp aún no está conectado: no se deja a nadie fuera.
        widget.onNotConfigured();
        return;
      }
      setState(() => _error = whatsAppVerificationErrorText(null));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirm() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final data = await _call(
        _isChange
            ? {
                'action': 'confirm_change',
                'phone': widget.newPhone,
                'code': _code.text,
              }
            : {'action': 'confirm', 'code': _code.text},
      );
      if (!mounted) return;
      if (data['ok'] == true) {
        await widget.onVerified();
      } else {
        setState(
          () =>
              _error = whatsAppVerificationErrorText(data['error']?.toString()),
        );
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = whatsAppVerificationErrorText(null));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surface,
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Icon(
                    Icons.verified_user_rounded,
                    size: 56,
                    color: Color(0xFF22A06B),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    _isChange
                        ? 'Verifica tu nuevo número'
                        : 'Verifica tu WhatsApp',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    _sent
                        ? 'Te enviamos un código de 6 dígitos por WhatsApp al $_target.'
                        : _isChange
                        ? 'Para cambiar tu número, confirma que $_target es tu WhatsApp. Te enviaremos un código.'
                        : 'Para tu seguridad y la de tus viajes, confirma que $_target es tu número de WhatsApp. Te enviaremos un código.',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 20),
                  if (_sent) ...[
                    TextField(
                      controller: _code,
                      autofocus: true,
                      keyboardType: TextInputType.number,
                      textAlign: TextAlign.center,
                      maxLength: 6,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      style: const TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 8,
                      ),
                      decoration: const InputDecoration(
                        counterText: '',
                        hintText: '000000',
                      ),
                      onChanged: (v) {
                        if (v.length == 6) _confirm();
                      },
                    ),
                    const SizedBox(height: 10),
                    FilledButton(
                      onPressed: _busy ? null : _confirm,
                      child: _busy
                          ? const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('Verificar'),
                    ),
                    TextButton.icon(
                      onPressed: _busy ? null : () => _pasteFromClipboard(),
                      icon: const Icon(Icons.content_paste_rounded, size: 18),
                      label: const Text('Pegar código copiado'),
                    ),
                    TextButton(
                      onPressed: (_busy || _cooldown > 0) ? null : _send,
                      child: Text(
                        _cooldown > 0
                            ? 'Pedir otro código en $_cooldown s'
                            : 'Pedir otro código',
                      ),
                    ),
                  ] else
                    FilledButton.icon(
                      onPressed: _busy ? null : _send,
                      icon: _busy
                          ? const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.chat_rounded),
                      label: const Text('Enviar código por WhatsApp'),
                    ),
                  if (_error != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      _error!,
                      textAlign: TextAlign.center,
                      style: TextStyle(color: scheme.error),
                    ),
                  ],
                  if (widget.onClose != null) ...[
                    const SizedBox(height: 8),
                    TextButton(
                      key: const ValueKey('whatsapp-verify-close'),
                      onPressed: _busy ? null : widget.onClose,
                      child: const Text('Cerrar'),
                    ),
                  ],
                  if (widget.onSignOut != null) ...[
                    const SizedBox(height: 16),
                    TextButton(
                      onPressed: () => widget.onSignOut!(),
                      child: const Text('Cerrar sesión'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Etiqueta del perfil: «WhatsApp verificado» o «WhatsApp sin verificar».
/// Si falta verificar, al tocarla se abre la verificación.
class WhatsAppStatusChip extends StatefulWidget {
  const WhatsAppStatusChip({
    super.key,
    this.statusLoader,
    this.passenger = false,
  });

  /// Colores de la paleta única del pasajero (verde de la paleta al verificar).
  final bool passenger;

  final Future<WhatsAppVerificationStatus> Function()? statusLoader;

  @override
  State<WhatsAppStatusChip> createState() => _WhatsAppStatusChipState();
}

class _WhatsAppStatusChipState extends State<WhatsAppStatusChip> {
  WhatsAppVerificationStatus? _status;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final loader = widget.statusLoader;
      final status = loader != null
          ? await loader()
          : WhatsAppVerificationStatus.fromJson(
              await supabase.rpc('whatsapp_verification_status_v1'),
            );
      if (mounted) setState(() => _status = status);
    } catch (_) {}
  }

  void _verify() {
    final phone = _status?.phone ?? '';
    if (phone.isEmpty) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (routeContext) => WhatsAppVerificationPage(
          phone: phone,
          onVerified: () async {
            await _load();
            if (routeContext.mounted) Navigator.of(routeContext).pop();
          },
          onNotConfigured: () => Navigator.of(routeContext).pop(),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final status = _status;
    if (status == null || (status.phone ?? '').isEmpty) {
      return const SizedBox.shrink();
    }
    final ok = status.verified;
    // Verificación apagada (nada se exige): no mostrar «sin verificar».
    if (!ok && !status.required) return const SizedBox.shrink();
    final color = widget.passenger
        ? (ok ? PassengerPalette.green : PassengerPalette.amber)
        : (ok ? const Color(0xFF1B8A4B) : const Color(0xFFB26A00));
    return Center(
      child: Padding(
        padding: const EdgeInsets.only(top: 8),
        child: ActionChip(
          key: const ValueKey('whatsapp-status-chip'),
          avatar: Icon(
            ok ? Icons.verified_rounded : Icons.error_outline_rounded,
            size: 18,
            color: color,
          ),
          label: Text(
            ok
                ? 'WhatsApp verificado'
                : 'WhatsApp sin verificar · toca para verificar',
            style: TextStyle(
              color: color,
              fontWeight: widget.passenger ? FontWeight.w700 : FontWeight.w800,
              fontSize: widget.passenger ? 13 : null,
            ),
          ),
          side: BorderSide(
            color: widget.passenger && ok
                ? PassengerPalette.greenBorder
                : color.withValues(alpha: .45),
          ),
          backgroundColor: widget.passenger && ok
              ? PassengerPalette.greenLight
              : color.withValues(alpha: .08),
          onPressed: ok ? null : _verify,
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Verificación al pedir viaje, al ponerse en línea y al cambiar de número.
// El servidor la exige (código estable `whatsapp_verification_required`); aquí
// el cliente muestra el mismo flujo y, al terminar, repite la acción.
// ---------------------------------------------------------------------------

/// Estado de la cuenta con su teléfono actual (`whatsapp_verification_account_v1`).
class WhatsAppAccountState {
  const WhatsAppAccountState({
    required this.enabled,
    required this.verified,
    this.phone,
    this.requirement,
  });

  final bool enabled;
  final bool verified;
  final String? phone;

  /// null = no se exige nada; `no_phone` o `unverified`.
  final String? requirement;

  factory WhatsAppAccountState.fromJson(dynamic raw) {
    final map = raw is Map ? Map<String, dynamic>.from(raw) : const {};
    return WhatsAppAccountState(
      enabled: map['enabled'] == true,
      verified: map['verified'] == true,
      phone: map['phone']?.toString(),
      requirement: map['requirement']?.toString(),
    );
  }
}

/// Código de la respuesta del servidor cuando falta verificar, o null.
String? whatsAppRequiredCode(Object error) {
  String text = '';
  if (error is PostgrestException) {
    text = '${error.hint} ${error.details} ${error.message}';
  } else {
    text = error.toString();
  }
  if (text.contains('whatsapp_verification_required')) {
    return 'whatsapp_verification_required';
  }
  if (text.contains('whatsapp_phone_required')) {
    return 'whatsapp_phone_required';
  }
  return null;
}

Future<WhatsAppAccountState?> _loadWhatsAppAccount() async {
  try {
    if (supabase.auth.currentSession == null) return null;
    return WhatsAppAccountState.fromJson(
      await supabase.rpc('whatsapp_verification_account_v1'),
    );
  } catch (_) {
    // Sin conexión o sin la función en el servidor: no se bloquea a nadie.
    return null;
  }
}

/// Abre la verificación de [phone] (o del número nuevo [newPhone]).
/// Devuelve true si quedó verificado.
Future<bool> showWhatsAppVerification(
  BuildContext context, {
  required String phone,
  String? newPhone,
  Future<Map<String, dynamic>> Function(Map<String, dynamic> body)? invoker,
}) async {
  final result = await Navigator.of(context).push<bool>(
    MaterialPageRoute<bool>(
      fullscreenDialog: true,
      builder: (routeContext) => WhatsAppVerificationPage(
        phone: phone,
        newPhone: newPhone,
        invoker: invoker,
        onVerified: () async {
          if (routeContext.mounted) Navigator.of(routeContext).pop(true);
        },
        // El envío por WhatsApp aún no está conectado: no se deja a nadie fuera.
        onNotConfigured: () {
          // En un cambio de número no se guardó nada: no cuenta como hecho.
          if (routeContext.mounted) {
            Navigator.of(routeContext).pop(newPhone == null);
          }
        },
        onClose: () {
          if (routeContext.mounted) Navigator.of(routeContext).pop(false);
        },
      ),
    ),
  );
  return result == true;
}

/// Pide el primer número de teléfono (sin él no se puede verificar) y lo guarda.
Future<String?> askAndSaveFirstPhone(BuildContext context) async {
  final controller = TextEditingController();
  String? error;
  final value = await showDialog<String>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        title: const Text('Tu número de WhatsApp'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              key: const ValueKey('whatsapp-first-phone'),
              controller: controller,
              keyboardType: TextInputType.phone,
              autofocus: true,
              decoration: InputDecoration(
                hintText: '+56 9 1234 5678',
                errorText: error,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cerrar'),
          ),
          FilledButton(
            onPressed: () {
              final digits = controller.text.replaceAll(RegExp(r'[^0-9]'), '');
              if (!controller.text.trim().startsWith('+') ||
                  !RegExp(r'^[1-9][0-9]{7,14}$').hasMatch(digits)) {
                setState(
                  () => error = 'Escribe tu número con código de país, +56…',
                );
                return;
              }
              Navigator.pop(dialogContext, '+$digits');
            },
            child: const Text('Continuar'),
          ),
        ],
      ),
    ),
  );
  controller.dispose();
  if (value == null) return null;
  try {
    final id = supabase.auth.currentUser?.id;
    if (id == null) return null;
    await supabase.from('users').update({'phone': value}).eq('id', id);
    return value;
  } catch (_) {
    return null;
  }
}

/// Antes de una acción que el servidor condiciona (pedir viaje, ponerse en
/// línea): si falta verificar el WhatsApp, abre el flujo. Devuelve true si se
/// puede continuar. Si no se puede consultar, no bloquea (el servidor decide).
Future<bool> ensureWhatsAppForAction(
  BuildContext context, {
  Future<WhatsAppAccountState?> Function()? accountLoader,
  Future<bool> Function(BuildContext context, String phone)? verifier,
  Future<String?> Function(BuildContext context)? phoneAsker,
}) async {
  final account = await (accountLoader ?? _loadWhatsAppAccount)();
  if (account == null || !account.enabled || account.requirement == null) {
    return true;
  }
  if (!context.mounted) return false;
  var phone = account.phone ?? '';
  if (account.requirement == 'no_phone' || phone.isEmpty) {
    final saved = await (phoneAsker ?? askAndSaveFirstPhone)(context);
    if (saved == null || !context.mounted) return false;
    phone = saved;
  }
  return (verifier ?? (c, p) => showWhatsAppVerification(c, phone: p))(
    context,
    phone,
  );
}

/// Ejecuta [action] y, si el servidor responde que falta verificar el WhatsApp,
/// muestra el flujo y repite la acción una vez. Si la persona cierra sin
/// verificar, se vuelve a lanzar el error original.
Future<T> runWithWhatsAppVerification<T>(
  BuildContext context,
  Future<T> Function() action, {
  Future<bool> Function(BuildContext context)? ensure,
}) async {
  try {
    return await action();
  } catch (error) {
    if (whatsAppRequiredCode(error) == null || !context.mounted) rethrow;
    final done = await (ensure ?? ensureWhatsAppForAction)(context);
    if (!done || !context.mounted) rethrow;
    return action();
  }
}

/// Cambio de número: verifica el NUEVO número por WhatsApp y el servidor lo
/// guarda al confirmar el código. Devuelve true si el número quedó cambiado.
Future<bool> changePhoneWithWhatsApp(
  BuildContext context,
  String newPhone, {
  String currentPhone = '',
  Future<Map<String, dynamic>> Function(Map<String, dynamic> body)? invoker,
}) {
  return showWhatsAppVerification(
    context,
    phone: currentPhone,
    newPhone: newPhone,
    invoker: invoker,
  );
}
