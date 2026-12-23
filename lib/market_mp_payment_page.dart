import 'dart:async';

import 'package:flutter/material.dart';

import 'design/express_skeleton.dart';
import 'design/passenger_order_theme.dart';
import 'design/passenger_palette.dart';
import 'market_qr_payment_page.dart';
import 'payment_tab.dart';

/// Pago con Mercado Pago: abre el cobro encima de Express y espera aquí a que el
/// servidor lo confirme (webhook o consulta). Nunca da por pagado lo que diga
/// el navegador.
class MarketMpPaymentPage extends StatefulWidget {
  final Future<Map<String, dynamic>> Function() createPayment;
  final Future<Map<String, dynamic>> Function() verify;
  final Future<Map<String, dynamic>> Function() readOrder;

  /// Sale al seguimiento del pedido, pagado o no.
  final void Function(BuildContext context) onDone;

  final Future<bool> Function(Uri uri) openTab;
  final Future<void> Function() closeTab;

  const MarketMpPaymentPage({
    super.key,
    required this.createPayment,
    required this.verify,
    required this.readOrder,
    required this.onDone,
    this.openTab = openPaymentTab,
    this.closeTab = closePaymentTab,
  });

  @override
  State<MarketMpPaymentPage> createState() => _MarketMpPaymentPageState();
}

class _MarketMpPaymentPageState extends State<MarketMpPaymentPage> {
  Map<String, dynamic> _order = {};
  String _merchantName = 'el local';
  bool _loading = true;
  bool _opening = false;
  bool _checking = false;
  bool _done = false;
  bool _paid = false;
  int _ticks = 0;
  String? _error;
  Timer? _poll;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onResume: () {
        // El pago pudo confirmarse mientras la ventana tapaba Express.
        if (_paid) {
          _showPaid();
        } else {
          unawaited(_check(verify: true));
        }
      },
    );
    unawaited(_open());
    _poll = Timer.periodic(
      const Duration(seconds: 3),
      // El pedido avisa del webhook; cada dos vueltas se consulta el pago.
      (_) => unawaited(_check(verify: (++_ticks).isEven)),
    );
  }

  @override
  void dispose() {
    _poll?.cancel();
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _open() async {
    if (_opening || _done || _paid) return;
    setState(() {
      _opening = true;
      _error = null;
    });
    try {
      final pay = await widget.createPayment();
      if (!mounted || _done) return;
      if (pay['approved'] == true) {
        await _onPaid();
        return;
      }
      final uri = Uri.tryParse(pay['checkout_url']?.toString() ?? '');
      if (uri == null || !uri.hasScheme || !await widget.openTab(uri)) {
        throw StateError('sin cobro');
      }
    } catch (_) {
      if (mounted && !_done) {
        _error = 'No pudimos abrir Mercado Pago. Inténtalo de nuevo.';
      }
    } finally {
      if (mounted && !_done) {
        setState(() {
          _opening = false;
          _loading = false;
        });
      }
    }
  }

  Future<void> _check({required bool verify}) async {
    if (_checking || _done || _paid || !mounted) return;
    _checking = true;
    try {
      await _readOrder();
      if (!mounted || _done) return;
      if (marketQrOutcome(_order) == MarketQrOutcome.cancelled) {
        // Pedido cancelado: el seguimiento lo explica.
        await widget.closeTab();
        _leave();
        return;
      }
      var paid = marketQrOutcome(_order) == MarketQrOutcome.paid;
      if (!paid && verify) paid = (await widget.verify())['approved'] == true;
      if (paid) await _onPaid();
    } catch (_) {
      // Sin señal: se reintenta en la siguiente vuelta.
    } finally {
      _checking = false;
    }
  }

  Future<void> _readOrder() async {
    final detail = await widget.readOrder();
    if (!mounted) return;
    if (detail['order'] is Map) {
      _order = Map<String, dynamic>.from(detail['order'] as Map);
    }
    if (detail['merchant'] is Map) {
      final name = (detail['merchant'] as Map)['name']?.toString() ?? '';
      if (name.isNotEmpty) _merchantName = name;
    }
    if (!_done) setState(() {});
  }

  Future<void> _onPaid() async {
    if (_paid || _done) return;
    _paid = true;
    _poll?.cancel();
    if (_order.isEmpty) {
      try {
        await _readOrder();
      } catch (_) {}
    }
    await widget.closeTab();
    if (!mounted) return;
    // Con la ventana aún encima se espera a volver, para que se vea el aviso.
    final state = WidgetsBinding.instance.lifecycleState;
    if (state == null || state == AppLifecycleState.resumed) _showPaid();
  }

  void _showPaid() {
    if (_done || !mounted) return;
    _done = true;
    final onDone = widget.onDone;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => MarketQrPaidPage(
          merchantName: _merchantName,
          amountText: marketPaymentMoney(
            _order['total_amount'],
            _order['currency_code'],
          ),
          paidWith: 'Mercado Pago',
          onContinue: onDone,
        ),
      ),
    );
  }

  void _leave() {
    if (_done || !mounted) return;
    _done = true;
    _poll?.cancel();
    widget.onDone(context);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leave();
      },
      child: PassengerOrderTheme(
        child: Builder(
          builder: (context) => Scaffold(
            appBar: AppBar(
              title: const Text(
                'Paga con Mercado Pago',
                style: TextStyle(fontWeight: FontWeight.w900),
              ),
            ),
            body: SafeArea(
              child: _loading
                  ? const ExpressSkeleton(ExpressSkeletonKind.detail)
                  : ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        const MarketQrStepsBar(step: 2),
                        const SizedBox(height: 36),
                        const Icon(
                          Icons.credit_card_rounded,
                          size: 64,
                          color: PassengerPalette.blue,
                        ),
                        const SizedBox(height: 16),
                        if (_order.isNotEmpty)
                          Text(
                            marketPaymentMoney(
                              _order['total_amount'],
                              _order['currency_code'],
                            ),
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 26,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        const SizedBox(height: 14),
                        if (_error != null)
                          Text(
                            _error!,
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: PassengerPalette.red),
                          )
                        else
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const SizedBox.square(
                                dimension: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Flexible(
                                child: Text(
                                  'Esperando tu pago… Lo confirmamos solo.',
                                  style: TextStyle(
                                    color: PassengerPalette.muted(context),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        const SizedBox(height: 28),
                        FilledButton(
                          style: FilledButton.styleFrom(
                            minimumSize: const Size.fromHeight(50),
                          ),
                          onPressed: _opening ? null : _open,
                          child: const Text('Abrir Mercado Pago'),
                        ),
                        const SizedBox(height: 8),
                        OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size.fromHeight(50),
                          ),
                          onPressed: _leave,
                          child: const Text('Ver mi pedido'),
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
