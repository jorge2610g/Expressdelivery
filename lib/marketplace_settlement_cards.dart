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
    this.changeTo,
    this.onChangePayment,
  });

  /// Respuesta de `marketplace_order_settlement_view`.
  final Map<String, dynamic> view;

  /// Forma de pago a la que se puede cambiar: `cash`, `transfer` o nulo (sin botón).
  final String? changeTo;
  final void Function(String method)? onChangePayment;

  @override
  Widget build(BuildContext context) {
    if (view['applies'] != true) return const SizedBox.shrink();
    final currency = view['currency']?.toString() ?? 'CLP';
    final cash = view['collector'] == 'driver';
    final merchant = view['collector'] == 'merchant';
    // Cobro dividido por Mercado Pago: Express ya tiene su parte y le paga al repartidor.
    if (view['collector'] == 'express') {
      return const Padding(
        key: ValueKey('merchant-settlement-card'),
        padding: EdgeInsets.symmetric(vertical: 8),
        child: Text('Pagado con Mercado Pago. No le pagues al repartidor: le paga Express.',
            style: TextStyle(fontWeight: FontWeight.w700)),
      );
    }
    if (!cash && !merchant) return const SizedBox.shrink();
    final amount = cash
        ? view['merchant_receives_from_driver']
        : view['merchant_pays_driver'];
    // Lo que el repartidor respondió en su teléfono al retirar.
    final checks = view['checks'];
    final check = checks is Map ? checks[cash ? 'paid_merchant' : 'merchant_paid_me'] : null;
    final confirmed = check is Map && check['ok'] == true;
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
                : 'Envío y propina: págale cuando llegue a retirar.',
            style: const TextStyle(color: ExpressColors.textMuted),
          ),
          if (confirmed)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Row(children: [
                const Icon(Icons.check_circle_rounded, size: 20, color: Color(0xFF16A34A)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    cash
                        ? 'El repartidor confirmó que te pagó'
                        : 'El repartidor confirmó que le pagaste',
                    style: const TextStyle(
                        fontWeight: FontWeight.w800, color: Color(0xFF166534)),
                  ),
                ),
              ]),
            ),
          if (changeTo != null)
            TextButton(
              key: const ValueKey('change-payment'),
              onPressed:
                  onChangePayment == null ? null : () => onChangePayment!(changeTo!),
              child: Text(changeTo == 'transfer'
                  ? 'Cambiar a transferencia'
                  : 'Cambiar a efectivo'),
            ),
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
    if (_view['collector'] == 'express') {
      return Padding(
        key: const ValueKey('driver-settlement-card'),
        padding: const EdgeInsets.only(top: 8),
        child: Text(
            'Express te paga: ${settlementMoney(_view['express_pays_driver'], currency)}. '
            'No cobres al cliente ni al local.',
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
      );
    }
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
