import 'package:flutter/material.dart';

import 'design/express_tokens.dart';
import 'services/express_service.dart';

/// Cuenta de un pedido de restaurante con la comisión de Express al local.
/// Refleja la lógica de la migración 20261216160000 (solo para mostrar y probar;
/// el servidor es quien decide los montos).
class MarketplaceSettlementSplit {
  const MarketplaceSettlementSplit({
    required this.products,
    required this.deliveryFee,
    this.priorityFee = 0,
    this.serviceFee = 0,
    this.tip = 0,
    this.commissionPercent = 10,
    this.isClp = true,
  });

  final double products;
  final double deliveryFee;
  final double priorityFee;
  final double serviceFee;
  final double tip;
  final double commissionPercent;
  final bool isClp;

  double get total => products + deliveryFee + priorityFee + serviceFee + tip;

  /// Envío + prioridad + propina: se queda con el repartidor.
  double get driverTake => deliveryFee + priorityFee + tip;

  double get commission {
    final raw = products * commissionPercent / 100;
    if (isClp) return raw.roundToDouble();
    return (raw * 100).roundToDouble() / 100;
  }

  /// Efectivo: lo que el repartidor paga al local.
  double get driverPaysMerchant => total - driverTake;

  /// Efectivo: lo que el repartidor cobra al cliente.
  double get driverCollects => total;

  /// Cobra el local: lo que el local paga al repartidor.
  double get merchantPaysDriver => driverTake;

  /// Deuda del local con Express en el corte semanal.
  double get merchantOwesExpress => total - driverTake - products + commission;
}

double _n(Object? v) =>
    v is num ? v.toDouble() : double.tryParse(v?.toString() ?? '') ?? 0;

String settlementMoney(Object? value, String currency) {
  final amount = _n(value);
  final code = currency.toUpperCase();
  if (code == 'CLP') {
    final raw = amount.round().toString();
    return 'CLP ${raw.replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => '.')}';
  }
  if (code == 'BOB') {
    return 'Bs ${amount == amount.roundToDouble() ? amount.toStringAsFixed(0) : amount.toStringAsFixed(2)}';
  }
  return '$code ${amount.toStringAsFixed(2)}';
}

String _percent(Object? v) {
  final p = _n(v);
  return p == p.roundToDouble() ? p.toStringAsFixed(0) : p.toStringAsFixed(2);
}

/// Tarjeta del portal del local.
class MerchantSettlementCard extends StatelessWidget {
  const MerchantSettlementCard({
    super.key,
    required this.view,
    this.onReceived,
    this.onPaidDriver,
  });

  /// Respuesta de `marketplace_order_settlement_view`.
  final Map<String, dynamic> view;

  /// «Recibí el pago» (efectivo). Nulo = botón oculto.
  final VoidCallback? onReceived;

  /// «Ya le pagué» (cobra el local). Nulo = botón oculto.
  final VoidCallback? onPaidDriver;

  @override
  Widget build(BuildContext context) {
    if (view['applies'] != true) return const SizedBox.shrink();
    final currency = view['currency']?.toString() ?? 'CLP';
    final cash = view['collector'] == 'driver';
    final merchant = view['collector'] == 'merchant';
    if (!cash && !merchant) return const SizedBox.shrink();
    final amount = cash
        ? view['merchant_receives_from_driver']
        : view['merchant_pays_driver'];
    final extra = _n(view['commission_amount']) + _n(view['service_fee']);
    return Container(
      key: const ValueKey('merchant-settlement-card'),
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: ExpressColors.surface,
        border: Border.all(color: ExpressColors.border),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            cash
                ? 'El repartidor te paga: ${settlementMoney(amount, currency)}'
                : 'Pagar al repartidor: ${settlementMoney(amount, currency)}',
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 4),
          Text(
            cash
                ? 'El repartidor te paga los productos al retirar el pedido.'
                : 'Envío y propina: págale al retirar el pedido.',
            style: const TextStyle(color: ExpressColors.textMuted),
          ),
          if (cash && onReceived != null) ...[
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: onReceived,
              icon: const Icon(Icons.check_rounded),
              label: const Text('Recibí el pago'),
            ),
          ],
          if (merchant && onPaidDriver != null) ...[
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: onPaidDriver,
              icon: const Icon(Icons.payments_outlined),
              label: const Text('Ya le pagué'),
            ),
          ],
          const SizedBox(height: 10),
          Text(
            'Comisión Express ${_percent(view['commission_percent'])} % + cargo de servicio: '
            '${settlementMoney(extra, currency)} (se suma al corte semanal)',
            style: const TextStyle(
                fontSize: 12, color: ExpressColors.textMuted),
          ),
        ],
      ),
    );
  }
}

/// Tarjeta «Liberar pedido al repartidor» del local (interruptor
/// `marketplace_pickup_release_enabled`). El repartidor no puede recoger el
/// pedido hasta que el local lo libera.
class MerchantReleaseCard extends StatelessWidget {
  const MerchantReleaseCard({
    super.key,
    required this.state,
    this.busy = false,
    this.onPaidDriver,
    this.onCash,
    this.onRelease,
    this.onChangePayment,
  });

  /// Respuesta de `marketplace_order_release_state_v1`.
  final Map<String, dynamic> state;
  final bool busy;

  /// «Ya le pagué el envío» (cobró el local).
  final VoidCallback? onPaidDriver;

  /// «El cliente paga en efectivo» (cobró el local).
  final VoidCallback? onCash;

  /// «Liberar pedido» (pedido en efectivo).
  final VoidCallback? onRelease;

  /// Cambiar a efectivo / transferencia. Recibe el método nuevo.
  final void Function(String method)? onChangePayment;

  @override
  Widget build(BuildContext context) {
    if (state['applies'] != true) return const SizedBox.shrink();
    final currency = state['currency']?.toString() ?? 'CLP';
    final released = state['released'] == true;
    final merchantCollects = state['collector'] == 'merchant';
    final owes = _n(state['owes_driver_amount']);
    final canRelease = state['can_release'] == true;
    final canChange = state['can_change_payment'] == true;
    final method = state['payment_method']?.toString();
    // Ya no se puede liberar (p. ej. el pedido ya fue retirado): sin tarjeta.
    if (!released && !canRelease) return const SizedBox.shrink();
    return Container(
      key: const ValueKey('merchant-release-card'),
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: ExpressColors.surface,
        border: Border.all(color: ExpressColors.border),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Liberar pedido al repartidor',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 4),
          Text(
            released
                ? 'Pedido liberado: el repartidor ya puede retirarlo.'
                : 'El repartidor no puede retirar el pedido hasta que lo liberes.',
            style: const TextStyle(color: ExpressColors.textMuted),
          ),
          if (!released && canRelease) ...[
            const SizedBox(height: 12),
            if (merchantCollects) ...[
              FilledButton.icon(
                key: const ValueKey('release-paid-driver'),
                onPressed: busy ? null : onPaidDriver,
                icon: const Icon(Icons.payments_outlined),
                label: Text(owes > 0
                    ? 'Ya le pagué el envío (${settlementMoney(owes, currency)})'
                    : 'Liberar pedido'),
              ),
              if (method == 'transfer') ...[
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  key: const ValueKey('release-cash'),
                  onPressed: busy ? null : onCash,
                  icon: const Icon(Icons.attach_money_rounded),
                  label: const Text('El cliente paga en efectivo'),
                ),
              ],
            ] else
              FilledButton.icon(
                key: const ValueKey('release-order'),
                onPressed: busy ? null : onRelease,
                icon: const Icon(Icons.lock_open_rounded),
                label: const Text('Liberar pedido'),
              ),
          ],
          if (canChange && onChangePayment != null) ...[
            const SizedBox(height: 8),
            TextButton(
              key: const ValueKey('release-change-payment'),
              onPressed: busy
                  ? null
                  : () => onChangePayment!(method == 'cash' ? 'transfer' : 'cash'),
              child: Text(method == 'cash'
                  ? 'Cambiar a transferencia'
                  : 'Cambiar a efectivo'),
            ),
          ],
        ],
      ),
    );
  }
}

/// Tarjeta del repartidor con las preguntas Sí/No.
class DriverSettlementCard extends StatefulWidget {
  const DriverSettlementCard({
    super.key,
    required this.orderId,
    required this.deliveryStatus,
    this.service,
    this.debugView,
  });

  final String orderId;

  /// Estado de `delivery_requests` (accepted, picked_up, in_transit).
  final String? deliveryStatus;
  final ExpressService? service;

  /// Solo capturas/pruebas.
  final Map<String, dynamic>? debugView;

  @override
  State<DriverSettlementCard> createState() => _DriverSettlementCardState();
}

class _DriverSettlementCardState extends State<DriverSettlementCard> {
  Map<String, dynamic> _view = const {};
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.debugView != null) {
      _view = widget.debugView!;
    } else {
      _load();
    }
  }

  Future<void> _load() async {
    final v = await widget.service!.marketplaceOrderSettlementView(widget.orderId);
    if (mounted) setState(() => _view = v);
  }

  Map<String, dynamic>? _check(String kind) {
    final c = _view['checks'];
    if (c is Map && c[kind] is Map) {
      return Map<String, dynamic>.from(c[kind] as Map);
    }
    return null;
  }

  Future<void> _answer(String kind, bool ok) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (widget.service != null) {
        final checks = await widget.service!.marketplaceDriverSettlementCheck(
            orderId: widget.orderId, kind: kind, ok: ok);
        _view = {..._view, 'checks': checks};
      } else {
        _view = {
          ..._view,
          'checks': {
            ...(_view['checks'] is Map ? _view['checks'] as Map : const {}),
            kind: {'ok': ok}
          }
        };
      }
    } catch (_) {
      _error = 'No se pudo guardar. Intenta de nuevo.';
    }
    if (mounted) setState(() => _busy = false);
  }

  Widget _question(String kind, String text) {
    final c = _check(kind);
    if (c != null) {
      final ok = c['ok'] == true;
      return Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Text(
          ok ? 'Listo: $text · Sí' : 'Avisamos a administración',
          style: TextStyle(
              fontWeight: FontWeight.w800,
              color: ok ? const Color(0xFF14A05A) : const Color(0xFFDC2626)),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(text, style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          Row(children: [
            Expanded(
              child: FilledButton(
                onPressed: _busy ? null : () => _answer(kind, true),
                child: const Text('Sí'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton(
                onPressed: _busy ? null : () => _answer(kind, false),
                child: const Text('No'),
              ),
            ),
          ]),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_view['applies'] != true) return const SizedBox.shrink();
    final currency = _view['currency']?.toString() ?? 'CLP';
    final cash = _view['collector'] == 'driver';
    final merchant = _view['collector'] == 'merchant';
    final status = widget.deliveryStatus;
    final atPickup = status == 'accepted';
    final atDelivery = status == 'picked_up' || status == 'in_transit';
    final pay = settlementMoney(_view['merchant_receives_from_driver'], currency);
    final get = settlementMoney(_view['merchant_pays_driver'], currency);
    final total = settlementMoney(_view['total'], currency);
    if (!cash && !merchant) return const SizedBox.shrink();
    return Container(
      key: const ValueKey('driver-settlement-card'),
      width: double.infinity,
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: ExpressColors.surface,
        border: Border.all(color: ExpressColors.border),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (cash) ...[
            Text('Paga al local: $pay',
                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
            const SizedBox(height: 2),
            Text('Cobra al cliente: $total',
                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
            if (atPickup || _check('paid_merchant') != null)
              _question('paid_merchant', '¿Pagaste $pay al local?'),
            if (atDelivery || _check('collected_customer') != null)
              _question('collected_customer', '¿Cobraste $total al cliente?'),
          ] else ...[
            Text('El local te paga: $get',
                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
            const SizedBox(height: 2),
            const Text('No cobres al cliente.',
                style: TextStyle(color: ExpressColors.textMuted)),
            if (atPickup || _check('merchant_paid_me') != null)
              _question('merchant_paid_me', '¿El local te pagó el envío?'),
          ],
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(_error!,
                  style: const TextStyle(color: Color(0xFFDC2626))),
            ),
        ],
      ),
    );
  }
}
