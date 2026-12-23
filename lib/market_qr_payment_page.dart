import 'design/express_skeleton.dart';
import 'design/passenger_order_theme.dart';
import 'design/passenger_palette.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'services/express_service.dart';

/// Resultado del pago QR de un pedido del Market.
enum MarketQrOutcome { pending, paid, expired, cancelled }

/// Un pedido con QR sin pagar todavía no pertenece al seguimiento: se paga antes.
bool marketOrderNeedsQrPayment(Map<String, dynamic>? order) {
  if (order == null) return false;
  if (order['payment_method']?.toString() != 'global_qr') return false;
  if (order['payment_status']?.toString() != 'qr_pending') return false;
  final status = order['status']?.toString() ?? '';
  return status == 'awaiting_payment' || status.isEmpty;
}

/// Estado del pago según el pedido que devuelve el servidor.
MarketQrOutcome marketQrOutcome(Map<String, dynamic>? order) {
  if (order == null) return MarketQrOutcome.pending;
  final payment = order['payment_status']?.toString() ?? '';
  final status = order['status']?.toString() ?? '';
  if (payment == 'paid') return MarketQrOutcome.paid;
  if (payment == 'expired') return MarketQrOutcome.expired;
  if (payment == 'disabled' || status == 'cancelled') {
    return MarketQrOutcome.cancelled;
  }
  return MarketQrOutcome.pending;
}

/// Cuenta regresiva «mm:ss» hasta [expiry]; «—» si no hay fecha.
String marketQrTimeLeft(DateTime? expiry, DateTime now) {
  if (expiry == null) return '—';
  final seconds = expiry.toUtc().difference(now.toUtc()).inSeconds;
  if (seconds <= 0) return '00:00';
  return '${(seconds ~/ 60).toString().padLeft(2, '0')}:'
      '${(seconds % 60).toString().padLeft(2, '0')}';
}

/// Importe con la moneda del pedido.
String marketPaymentMoney(Object? value, Object? currency) =>
    _money(value, currency);

String _money(Object? value, Object? currencyRaw) {
  final amount = value is num
      ? value.toDouble()
      : double.tryParse(value?.toString() ?? '') ?? 0;
  final currency = (currencyRaw?.toString() ?? 'BOB').toUpperCase();
  if (currency == 'CLP') {
    final raw = amount.round().toString().replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (_) => '.',
    );
    return 'CLP $raw';
  }
  if (currency == 'BOB') {
    return 'Bs ${amount == amount.roundToDouble() ? amount.toStringAsFixed(0) : amount.toStringAsFixed(2)}';
  }
  return '$currency ${amount.toStringAsFixed(2)}';
}

/// Pantalla «Paga con QR»: el pedido solo llega al local cuando se confirma el pago.
class MarketQrPaymentPage extends StatefulWidget {
  final ExpressService service;
  final String orderId;

  /// Abre el seguimiento del pedido ya pagado (lo arma quien conoce esa pantalla).
  final Widget Function(String orderId) trackingBuilder;

  /// Se llama una vez cuando el pago se confirma (p. ej. para vaciar el carrito).
  final VoidCallback? onPaid;

  /// true si se abrió desde el checkout (al fallar se vuelve a él).
  final bool fromCheckout;

  const MarketQrPaymentPage({
    super.key,
    required this.service,
    required this.orderId,
    required this.trackingBuilder,
    this.onPaid,
    this.fromCheckout = false,
  });

  @override
  State<MarketQrPaymentPage> createState() => _MarketQrPaymentPageState();
}

class _MarketQrPaymentPageState extends State<MarketQrPaymentPage> {
  Timer? _clock;
  Timer? _poll;
  Map<String, dynamic> _order = {};
  String _merchantName = 'el local';
  bool _loading = true;
  bool _busy = false;
  bool _checking = false;
  bool _done = false;
  String? _error;
  String? _info;
  String? _qrPayload;
  Uint8List? _qrBytes;

  bool get _realTest => _providerFlag('preview_real_qr');
  bool get _simTest => _providerFlag('preview_test_qr');

  bool _providerFlag(String key) =>
      _order['channel']?.toString() == 'preview' &&
      _order['provider_data'] is Map &&
      (_order['provider_data'] as Map)[key] == true;

  @override
  void initState() {
    super.initState();
    unawaited(_start());
  }

  @override
  void dispose() {
    _clock?.cancel();
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _readOrder() async {
    final detail = await widget.service.marketplaceOrderDetail(widget.orderId);
    if (!mounted) return;
    if (detail['order'] is Map) {
      _order = Map<String, dynamic>.from(detail['order'] as Map);
    }
    if (detail['merchant'] is Map) {
      final name = (detail['merchant'] as Map)['name']?.toString() ?? '';
      if (name.isNotEmpty) _merchantName = name;
    }
  }

  void _startClock() {
    _clock?.cancel();
    _clock = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && !_done) setState(() {});
    });
  }

  Future<void> _start() async {
    if (!mounted) return;
    _clock?.cancel();
    _poll?.cancel();
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await _readOrder();
      if (!mounted) return;
      if (_resolve()) return;
      if ((_order['online_checkout_url']?.toString() ?? '').isEmpty) {
        await widget.service.marketplaceGlobalQrAction(
          orderId: widget.orderId,
          action: 'create',
        );
        await _readOrder();
        if (!mounted) return;
        if (_resolve()) return;
        if ((_order['online_checkout_url']?.toString() ?? '').isEmpty) {
          throw StateError('QR vacío');
        }
      }
      setState(() => _loading = false);
      _startClock();
      _poll?.cancel();
      _poll = Timer.periodic(
        const Duration(seconds: 5),
        (_) => unawaited(_check(silent: true)),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error =
            'No pudimos generar el QR. Revisa tu conexión e inténtalo de nuevo.';
      });
    }
  }

  /// Navega si el pago ya tiene resultado. Devuelve true si salió de la pantalla.
  bool _resolve({bool unverified = false}) {
    if (_done || !mounted) return true;
    final outcome = marketQrOutcome(_order);
    if (outcome == MarketQrOutcome.pending) return false;
    _done = true;
    _clock?.cancel();
    _poll?.cancel();
    if (outcome == MarketQrOutcome.paid) {
      widget.onPaid?.call();
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => MarketQrPaidPage(
            merchantName: _merchantName,
            amountText: _money(_order['total_amount'], _order['currency_code']),
            onContinue: (ctx) => Navigator.of(ctx).pushReplacement(
              MaterialPageRoute(
                builder: (_) => widget.trackingBuilder(widget.orderId),
              ),
            ),
          ),
        ),
      );
    } else {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => MarketQrFailedPage(
            cancelled: outcome == MarketQrOutcome.cancelled,
            unverified: unverified,
            fromCheckout: widget.fromCheckout,
          ),
        ),
      );
    }
    return true;
  }

  Future<void> _check({bool silent = false, String action = 'verify'}) async {
    if (_checking || _done || !mounted) return;
    _checking = true;
    if (!silent) setState(() => _busy = true);
    try {
      await widget.service.marketplaceGlobalQrAction(
        orderId: widget.orderId,
        action: action,
      );
      await _readOrder();
      if (!mounted) return;
      if (_resolve()) return;
      if (!silent) setState(() => _info = 'Todavía no recibimos tu pago.');
    } catch (_) {
      if (mounted && !silent) {
        setState(
          () => _info = 'No pudimos consultar el pago. Inténtalo de nuevo.',
        );
      }
    } finally {
      _checking = false;
      if (mounted && !_done) setState(() => _busy = false);
    }
  }

  Future<void> _cancel() async {
    if (_busy || _done) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('¿Cancelar el pago?'),
        content: const Text(
          'No enviaremos tu pedido al local. No pagues con este QR.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Volver'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Cancelar pago'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    var unverified = false;
    try {
      final result = await widget.service.marketplaceGlobalQrAction(
        orderId: widget.orderId,
        action: 'cancel',
      );
      unverified = result['provider_status_unchecked'] == true;
      // Confirma el estado final con el servidor antes de prometer nada.
      try {
        final check = await widget.service.marketplaceGlobalQrAction(
          orderId: widget.orderId,
          action: 'verify',
        );
        if (check['approved'] == true || check['late_after_close'] == true) {
          unverified = true;
        }
      } catch (_) {
        unverified = true;
      }
      if (!mounted) return;
      try {
        await _readOrder();
      } catch (_) {
        unverified = true;
      }
      if (!mounted) return;
      if (marketQrOutcome(_order) == MarketQrOutcome.pending) {
        // El servidor no confirmó el cierre: se cierra la pantalla sin afirmarlo.
        unverified = true;
        _order['payment_status'] = 'disabled';
      }
      _resolve(unverified: unverified);
    } catch (_) {
      if (mounted) {
        setState(() {
          _busy = false;
          _info = 'No se pudo cancelar. Inténtalo de nuevo.';
        });
      }
    }
  }

  Widget _qr() {
    final raw = _order['online_checkout_url']?.toString() ?? '';
    const size = 240.0;
    if (_simTest && raw.isNotEmpty) {
      return QrImageView(data: raw, size: size, backgroundColor: Colors.white);
    }
    final payload = raw.contains(',')
        ? raw.substring(raw.indexOf(',') + 1)
        : raw;
    try {
      // Se decodifica una sola vez: el reloj redibuja la pantalla cada segundo y
      // una imagen nueva en cada redibujo hacía parpadear el QR.
      if (_qrPayload != payload || _qrBytes == null) {
        _qrBytes = base64Decode(payload.replaceAll(RegExp(r'\s'), ''));
        _qrPayload = payload;
      }
      return Image.memory(
        _qrBytes!,
        gaplessPlayback: true,
        width: size,
        height: size,
        fit: BoxFit.contain,
        errorBuilder: (_, __, ___) => const SizedBox(
          width: size,
          height: size,
          child: Center(
            child: Text(
              'No pudimos mostrar el QR.',
              style: TextStyle(color: PassengerPalette.ink),
            ),
          ),
        ),
      );
    } catch (_) {
      return const SizedBox(
        width: size,
        height: size,
        child: Center(
          child: Text(
            'El QR recibido no es válido.',
            style: TextStyle(color: PassengerPalette.ink),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final expiry = DateTime.tryParse(
      _order['payment_expires_at']?.toString() ?? '',
    );
    return PopScope(
      canPop: true,
      child: PassengerOrderTheme(
        child: Builder(
          builder: (context) => Scaffold(
            appBar: AppBar(
              title: const Text(
                'Paga con QR',
                style: TextStyle(fontWeight: FontWeight.w900),
              ),
            ),
            body: SafeArea(
              child: _loading
                  ? const ExpressSkeleton(ExpressSkeletonKind.qr)
                  : _error != null
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.error_outline_rounded,
                              size: 48,
                              color: PassengerPalette.red,
                            ),
                            const SizedBox(height: 12),
                            Text(_error!, textAlign: TextAlign.center),
                            const SizedBox(height: 16),
                            FilledButton(
                              style: FilledButton.styleFrom(
                                minimumSize: const Size(160, 48),
                              ),
                              onPressed: _start,
                              child: const Text('Reintentar'),
                            ),
                          ],
                        ),
                      ),
                    )
                  : ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        const MarketQrStepsBar(step: 2),
                        const SizedBox(height: 8),
                        Text(
                          'Tu pedido aún no se envía al local',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: PassengerPalette.muted(context),
                          ),
                        ),
                        const SizedBox(height: 14),
                        Center(
                          child: Container(
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: PassengerPalette.line),
                            ),
                            padding: const EdgeInsets.all(10),
                            child: _qr(),
                          ),
                        ),
                        if (_realTest) ...[
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: PassengerPalette.gray,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Text(
                              'Prueba real: este QR cobra 1 Bs con Veripagos.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: PassengerPalette.ink,
                                fontWeight: FontWeight.w900,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        ],
                        const SizedBox(height: 14),
                        Text(
                          _money(
                            _order['total_amount'],
                            _order['currency_code'],
                          ),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 26,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Vence en ${marketQrTimeLeft(expiry, DateTime.now())}',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: PassengerPalette.muted(context),
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 14),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const SizedBox.square(
                              dimension: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                            const SizedBox(width: 10),
                            Flexible(
                              child: Text(
                                'Esperando tu pago… Lo detectamos solo, no cierres esta pantalla.',
                                style: TextStyle(
                                  color: PassengerPalette.muted(context),
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ],
                        ),
                        if (_info != null) ...[
                          const SizedBox(height: 8),
                          Text(
                            _info!,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: PassengerPalette.muted(context),
                            ),
                          ),
                        ],
                        const SizedBox(height: 18),
                        FilledButton(
                          style: FilledButton.styleFrom(
                            minimumSize: const Size.fromHeight(50),
                          ),
                          onPressed: _busy
                              ? null
                              : () => _check(
                                  action: _simTest ? 'simulate' : 'verify',
                                ),
                          child: _busy
                              ? const SizedBox.square(
                                  dimension: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Text('Ya pagué'),
                        ),
                        const SizedBox(height: 8),
                        OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size.fromHeight(50),
                          ),
                          onPressed: _busy ? null : _cancel,
                          child: const Text('Cancelar'),
                        ),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Barra de 3 pasos (Pedido, Pago, Seguimiento).
class MarketQrStepsBar extends StatelessWidget {
  final int step;
  const MarketQrStepsBar({super.key, required this.step});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    const labels = ['Pedido', 'Pago', 'Seguimiento'];
    return Semantics(
      label: 'Paso $step de 3',
      child: Row(
        children: [
          for (var i = 0; i < 3; i++) ...[
            Expanded(
              child: Column(
                children: [
                  Container(
                    height: 5,
                    decoration: BoxDecoration(
                      color: i < step ? scheme.primary : scheme.outlineVariant,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    labels[i],
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: i + 1 == step
                          ? FontWeight.w900
                          : FontWeight.w500,
                      color: PassengerPalette.muted(context),
                    ),
                  ),
                ],
              ),
            ),
            if (i < 2) const SizedBox(width: 6),
          ],
        ],
      ),
    );
  }
}

/// «¡Pago recibido!»: abre el seguimiento solo a los 3 s o al tocar el botón.
class MarketQrPaidPage extends StatefulWidget {
  final String merchantName;
  final String amountText;
  final void Function(BuildContext context) onContinue;
  final Duration autoOpen;
  final String paidWith;

  const MarketQrPaidPage({
    super.key,
    required this.merchantName,
    required this.amountText,
    required this.onContinue,
    this.autoOpen = const Duration(seconds: 3),
    this.paidWith = 'QR Veripagos',
  });

  @override
  State<MarketQrPaidPage> createState() => _MarketQrPaidPageState();
}

class _MarketQrPaidPageState extends State<MarketQrPaidPage> {
  Timer? _timer;
  bool _opened = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer(widget.autoOpen, _open);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _open() {
    if (_opened || !mounted) return;
    _opened = true;
    _timer?.cancel();
    widget.onContinue(context);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return PopScope(
      canPop: false,
      child: PassengerOrderTheme(
        child: Builder(
          builder: (context) => Scaffold(
            body: SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  children: [
                    const MarketQrStepsBar(step: 3),
                    const Spacer(),
                    const CircleAvatar(
                      radius: 44,
                      backgroundColor: PassengerPalette.green,
                      child: Icon(
                        Icons.check_rounded,
                        size: 56,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 20),
                    const Text(
                      '¡Pago recibido!',
                      style: TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Tu pedido ya se envió a ${widget.merchantName}. '
                      'Te avisamos cuando lo empiecen a preparar.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: PassengerPalette.muted(context)),
                    ),
                    const SizedBox(height: 18),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('Pagado con ${widget.paidWith}'),
                          Text(
                            widget.amountText,
                            style: const TextStyle(fontWeight: FontWeight.w900),
                          ),
                        ],
                      ),
                    ),
                    const Spacer(),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(50),
                      ),
                      onPressed: _open,
                      child: const Text('Ver mi pedido'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Texto de la pantalla de fallo según lo que el servidor confirmó.
String marketQrFailedMessage({required bool unverified}) => unverified
    ? 'Cancelamos tu pedido. Si ya habías pagado, escríbenos por soporte.'
    : 'No recibimos el pago, así que no enviamos tu pedido al local. '
          'No se te cobró nada.';

/// «El QR venció» / «Pago cancelado»: el pedido no se envió al local.
class MarketQrFailedPage extends StatelessWidget {
  final bool cancelled;

  /// El servidor no confirmó que no hubo pago (no se afirma que no se cobró).
  final bool unverified;

  /// true si se llegó desde el checkout; si no, un solo botón vuelve al Market.
  final bool fromCheckout;

  const MarketQrFailedPage({
    super.key,
    required this.cancelled,
    this.unverified = false,
    this.fromCheckout = true,
  });

  void _backToCheckout(BuildContext context) => Navigator.of(context).pop();

  void _backToMarket(BuildContext context) =>
      Navigator.of(context).popUntil((route) => route.isFirst);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return PassengerOrderTheme(
      child: Builder(
        builder: (context) => Scaffold(
          appBar: AppBar(
            title: Text(
              cancelled ? 'Pago cancelado' : 'El QR venció',
              style: const TextStyle(fontWeight: FontWeight.w900),
            ),
          ),
          body: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                children: [
                  const Spacer(),
                  Icon(
                    cancelled
                        ? Icons.cancel_outlined
                        : Icons.timer_off_outlined,
                    size: 72,
                    color: scheme.error,
                  ),
                  const SizedBox(height: 18),
                  Text(
                    cancelled ? 'Pago cancelado' : 'El QR venció',
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    marketQrFailedMessage(unverified: unverified),
                    textAlign: TextAlign.center,
                    style: TextStyle(color: PassengerPalette.muted(context)),
                  ),
                  const Spacer(),
                  if (fromCheckout) ...[
                    FilledButton(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(50),
                      ),
                      onPressed: () => _backToCheckout(context),
                      child: const Text('Volver a intentar'),
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(50),
                      ),
                      onPressed: () => _backToCheckout(context),
                      child: const Text('Cambiar forma de pago'),
                    ),
                  ] else
                    FilledButton(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(50),
                      ),
                      onPressed: () => _backToMarket(context),
                      child: const Text('Volver al Market'),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
