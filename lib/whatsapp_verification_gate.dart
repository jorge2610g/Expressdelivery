import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show AuthChangeEvent;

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
  });

  final Widget child;
  final Future<void> Function()? onSignOut;
  final Future<WhatsAppVerificationStatus> Function()? statusLoader;
  final Duration interval;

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
            child: _WhatsAppVerificationPage(
              phone: status.phone ?? '',
              onVerified: _check,
              onSignOut: widget.onSignOut,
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
      ],
    );
  }
}

class _WhatsAppVerificationPage extends StatefulWidget {
  const _WhatsAppVerificationPage({
    required this.phone,
    required this.onVerified,
    required this.onNotConfigured,
    this.onSignOut,
  });

  final String phone;
  final Future<void> Function() onVerified;
  final VoidCallback onNotConfigured;
  final Future<void> Function()? onSignOut;

  @override
  State<_WhatsAppVerificationPage> createState() =>
      _WhatsAppVerificationPageState();
}

class _WhatsAppVerificationPageState extends State<_WhatsAppVerificationPage>
    with WidgetsBindingObserver {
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
    final response = await supabase.functions.invoke(
      'whatsapp-verify',
      body: body,
    );
    return response.data is Map
        ? Map<String, dynamic>.from(response.data as Map)
        : <String, dynamic>{};
  }

  Future<void> _send() async {
    if (_busy || _cooldown > 0) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final data = await _call({'action': 'send'});
      if (!mounted) return;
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
      final data = await _call({'action': 'confirm', 'code': _code.text});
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
                    'Verifica tu WhatsApp',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    _sent
                        ? 'Te enviamos un código de 6 dígitos por WhatsApp al ${widget.phone}.'
                        : 'Para tu seguridad y la de tus viajes, confirma que ${widget.phone} es tu número de WhatsApp. Te enviaremos un código.',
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
  const WhatsAppStatusChip({super.key, this.statusLoader});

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
        builder: (routeContext) => _WhatsAppVerificationPage(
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
    final color = ok ? const Color(0xFF1B8A4B) : const Color(0xFFB26A00);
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
            style: TextStyle(color: color, fontWeight: FontWeight.w800),
          ),
          side: BorderSide(color: color.withValues(alpha: .45)),
          backgroundColor: color.withValues(alpha: .08),
          onPressed: ok ? null : _verify,
        ),
      ),
    );
  }
}
