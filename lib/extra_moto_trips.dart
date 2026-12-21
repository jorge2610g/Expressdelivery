import 'dart:async';

import 'package:flutter/material.dart';


import 'driver_wallet_gateway_dialog.dart';
import 'services/express_service.dart';

import 'design/express_tokens.dart';
// Viajes adicionales de mototaxi (interruptor «Varios mototaxis a la vez» del panel).
// Solo Moto Express y Moto Plus. El segundo y el tercer viaje se pagan por QR
// antes de enviar la solicitud; si se cancelan, el dinero queda en la billetera.

double? _asNum(Object? v) {
  if (v is num) return v.toDouble();
  return double.tryParse(v?.toString() ?? '');
}

/// Paga por QR (o simula el pago en cuentas de Prueba) lo que falta en la
/// billetera para un viaje adicional. Devuelve true si el pago se confirmó.
Future<bool> payExtraTripShortfall(
  BuildContext context,
  ExpressService service,
  double amount,
  String currency,
) async {
  final status = await service.extraTripStatus(amount: amount);
  if (!context.mounted) return false;
  if (status['simulated_payment'] == true) {
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => _QrWithSearchingBeneath(
        dialog: AlertDialog(
        title: const Text('Pago del segundo mototaxi (Prueba)'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 150,
            height: 150,
            color: Colors.white,
            alignment: Alignment.center,
            child: const Icon(Icons.qr_code_2_rounded,
                size: 120, color: Colors.black87),
          ),
          const SizedBox(height: 10),
          Text('$currency ${amount.toStringAsFixed(2)}',
              style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          const Text(
            'Cuenta de Prueba: este pago es simulado y no mueve dinero real.',
            textAlign: TextAlign.center,
          ),
        ]),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Simular pago'),
          ),
        ],
        ),
      ),
    );
    if (ok != true) return false;
    await service.simulateExtraTripPrepay(amount);
    return true;
  }
  final checkout = await service.createExtraTripPrepayGateway(amount);
  if (!context.mounted) return false;
  var approved = false;
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _QrWithSearchingBeneath(
      dialog: DriverWalletGatewayDialog(
        service: service,
        checkout: checkout,
        onApproved: () {
          approved = true;
        },
      ),
    ),
  );
  return approved;
}

/// El QR de pago arriba y, debajo, el aviso «Buscando conductores…». Al
/// confirmarse el pago se cierra el QR y la búsqueda sigue en pantalla.
class _QrWithSearchingBeneath extends StatelessWidget {
  final Widget dialog;
  const _QrWithSearchingBeneath({required this.dialog});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      type: MaterialType.transparency,
      child: SafeArea(
        child: Center(
          child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(child: dialog),
                Container(
                  margin: const EdgeInsets.fromLTRB(24, 10, 24, 0),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surface,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 3),
                    ),
                    const SizedBox(width: 12),
                    Flexible(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text('Buscando conductores…',
                              style: theme.textTheme.titleSmall
                                  ?.copyWith(fontWeight: FontWeight.w700)),
                          Text('Se publica apenas se confirme el pago.',
                              style: theme.textTheme.bodySmall),
                        ],
                      ),
                    ),
                  ]),
                ),
              ],
            ),
        ),
      ),
    );
  }
}

/// Antes de publicar un viaje adicional, el pasajero elige cómo pagarlo:
/// con el saldo de su billetera o con QR. Nunca se paga solo por tener saldo.
/// Si elige QR teniendo saldo suficiente, el QR cubre el precio completo y el
/// saldo queda intacto. Lanza [ExtraPrepayCancelled] si cancela.
Future<void> chooseExtraTripPayment(
  BuildContext context,
  ExpressService service,
  double fare,
  String currency,
) async {
  if (fare <= 0) return;
  final status = await service.extraTripStatus(amount: fare);
  if (!context.mounted) return;
  if (status['enabled'] != true || (_asNum(status['active_count']) ?? 0) < 1) {
    return;
  }
  final available = _asNum(status['available_balance']) ?? 0;
  final enough = available >= fare;
  String two(double v) => v.toStringAsFixed(v == v.roundToDouble() ? 0 : 2);
  var selected = enough ? 'wallet' : 'qr';
  final choice = await showDialog<String>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) => StatefulBuilder(
      builder: (context, setLocal) => AlertDialog(
        title: const Text('¿Cómo pagas este mototaxi?'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('Precio fijo: $currency ${two(fare)}',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          const SizedBox(height: 12),
          RadioListTile<String>(
            value: 'wallet',
            groupValue: selected,
            onChanged: enough ? (v) => setLocal(() => selected = v!) : null,
            title: const Text('Saldo de mi billetera'),
            subtitle: Text(enough
                ? 'Disponible: $currency ${two(available)}'
                : 'Disponible: $currency ${two(available)} · no alcanza'),
          ),
          RadioListTile<String>(
            value: 'qr',
            groupValue: selected,
            onChanged: (v) => setLocal(() => selected = v!),
            title: const Text('Pagar con QR'),
            subtitle: Text(enough
                ? 'Pagas $currency ${two(fare)} y tu saldo no se toca'
                : 'Pagas lo que falta con QR'),
          ),
        ]),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, selected),
            child: const Text('Pagar'),
          ),
        ],
      ),
    ),
  );
  if (choice == null) throw const ExtraPrepayCancelled();
  if (choice == 'qr' && enough) {
    if (!context.mounted) throw const ExtraPrepayCancelled();
    final paid = await payExtraTripShortfall(context, service, fare, currency);
    if (!paid) throw const ExtraPrepayCancelled();
  }
}

/// Ejecuta la creación de un viaje; si el servidor pide pagar un viaje adicional
/// por adelantado (error EXTRA_PREPAY), cobra la diferencia y reintenta.
/// Lanza [ExtraPrepayCancelled] si el pasajero no completa el pago.
class ExtraPrepayCancelled implements Exception {
  const ExtraPrepayCancelled();
}

Future<T> runWithExtraPrepay<T>(
  BuildContext context,
  ExpressService service,
  Future<T> Function() create, {
  String currency = '',
}) async {
  for (var attempt = 0;; attempt++) {
    try {
      return await create();
    } catch (e) {
      final m = RegExp(r'EXTRA_PREPAY:([0-9]+(?:\.[0-9]+)?)').firstMatch(e.toString());
      if (m == null || attempt >= 2 || !context.mounted) rethrow;
      final amount = double.tryParse(m.group(1) ?? '');
      if (amount == null || amount <= 0) rethrow;
      final paid = await payExtraTripShortfall(context, service, amount, currency);
      if (!paid) throw const ExtraPrepayCancelled();
    }
  }
}

String _tripStatusShort(Map<String, dynamic> t) {
  final status = t['status']?.toString() ?? '';
  final name = (t['driver_name'] ?? '').toString();
  switch (status) {
    case 'searching':
    case 'offers_received':
      return 'Buscando conductor';
    case 'driver_waiting':
      return '${name.isEmpty ? 'Tu conductor' : name} ya llegó';
    case 'driver_assigned':
    case 'driver_arriving':
      return '${name.isEmpty ? 'Conductor' : name} en camino';
    case 'passenger_on_way':
    case 'in_progress':
      return '${name.isEmpty ? 'Conductor' : name} · en viaje';
    default:
      return name.isEmpty ? status : name;
  }
}

/// Tarjeta sobre el panel del inicio: «N solicitudes activas». Con el
/// interruptor apagado (o sin viajes) muestra [fallback].
class ActiveRequestsCard extends StatefulWidget {
  final ExpressService service;
  final VoidCallback onOpenMain;
  final VoidCallback onChanged;
  final Widget fallback;
  /// Panel normal de pedir viaje que va debajo de la tarjeta.
  final Widget? bottomPanel;
  const ActiveRequestsCard({
    super.key,
    required this.service,
    required this.onOpenMain,
    required this.onChanged,
    required this.fallback,
    this.bottomPanel,
  });

  @override
  State<ActiveRequestsCard> createState() => _ActiveRequestsCardState();
}

class _ActiveRequestsCardState extends State<ActiveRequestsCard> {
  // Se recuerda el último resultado para que la tarjeta no parpadee con la
  // barra antigua cada vez que se vuelve al inicio.
  static bool _lastEnabled = false;
  static List<Map<String, dynamic>> _lastTrips = const [];
  Timer? _timer;
  bool _enabled = _lastEnabled;
  List<Map<String, dynamic>> _trips = _lastTrips;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
    _timer = Timer.periodic(const Duration(seconds: 10), (_) => unawaited(_load()));
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final status = await widget.service.extraTripStatus();
      final on = status['enabled'] == true;
      final trips =
          on ? await widget.service.extraTrips() : const <Map<String, dynamic>>[];
      if (mounted) {
        setState(() {
          _enabled = on;
          _trips = trips;
          _lastEnabled = on;
          _lastTrips = trips;
        });
      }
    } catch (_) {
      // Sin respuesta se conserva la tarjeta de siempre.
    }
  }

  Future<void> _open() async {
    if (_trips.length == 1) {
      ExpressService.setFocusedRideRequest(_trips.first['request_id']?.toString());
      widget.onOpenMain();
      return;
    }
    await Navigator.push<void>(
      context,
      MaterialPageRoute<void>(
        builder: (_) => ActiveRequestsPage(
          service: widget.service,
          onOpenMain: widget.onOpenMain,
        ),
      ),
    );
    if (!mounted) return;
    await _load();
    widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    if (!_enabled || _trips.isEmpty) return widget.fallback;
    final theme = Theme.of(context);
    final one = _trips.length == 1;
    final card = Material(
          elevation: 8,
          color: theme.colorScheme.surface,
          borderRadius: BorderRadius.circular(22),
          child: InkWell(
            borderRadius: BorderRadius.circular(22),
            onTap: _open,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
              child: Row(children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primary.withValues(alpha: .12),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(Icons.two_wheeler_rounded,
                      color: theme.colorScheme.primary),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        one
                            ? _tripStatusShort(_trips.first)
                            : '${_trips.length} solicitudes activas',
                        style: TextStyle(
                          color: theme.colorScheme.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        one
                            ? (_trips.first['destination_address'] ?? '').toString()
                            : 'Toca para ver cada viaje',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right_rounded),
              ]),
            ),
          ),
        );
    final panel = widget.bottomPanel;
    if (panel == null) {
      return Align(
        alignment: Alignment.bottomCenter,
        child: SafeArea(
          top: false,
          minimum: const EdgeInsets.fromLTRB(14, 0, 14, 10),
          child: card,
        ),
      );
    }
    return Align(
      alignment: Alignment.bottomCenter,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
            child: card,
          ),
          panel,
        ],
      ),
    );
  }
}

/// Lista «Solicitudes activas»: una tarjeta por viaje para saltar de uno a otro.
class ActiveRequestsPage extends StatefulWidget {
  final ExpressService service;
  final VoidCallback onOpenMain;
  const ActiveRequestsPage({
    super.key,
    required this.service,
    required this.onOpenMain,
  });

  @override
  State<ActiveRequestsPage> createState() => _ActiveRequestsPageState();
}

class _ActiveRequestsPageState extends State<ActiveRequestsPage> {
  Timer? _timer;
  List<Map<String, dynamic>> _trips = const [];
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
    _timer = Timer.periodic(const Duration(seconds: 8), (_) => unawaited(_load()));
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final trips = await widget.service.extraTrips();
      if (mounted) {
        setState(() {
          _trips = trips;
          _loaded = true;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loaded = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Solicitudes activas')),
      body: !_loaded
          ? const Center(child: CircularProgressIndicator())
          : _trips.isEmpty
              ? const Center(child: Text('No tienes viajes activos.'))
              : ListView(
                  padding: const EdgeInsets.all(14),
                  children: [
                    for (var i = 0; i < _trips.length; i++)
                      _item(theme, _trips[i], i),
                  ],
                ),
    );
  }

  Widget _item(ThemeData theme, Map<String, dynamic> t, int i) {
    final prepaid = t['extra_trip'] == true;
    final fare = _asNum(t['fare']);
    final currency = (t['currency'] ?? '').toString();
    const colors = <Color>[ExpressColors.blue, ExpressColors.danger, ExpressColors.blue];
    final color = colors[i % colors.length];
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: color.withValues(alpha: .5), width: 1.5),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () {
          // Misma pantalla del viaje, con los datos de la solicitud elegida.
          ExpressService.setFocusedRideRequest(t['request_id']?.toString());
          Navigator.pop(context);
          widget.onOpenMain();
        },
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: .12),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(_tripStatusShort(t),
                    style: TextStyle(color: color, fontWeight: FontWeight.w700)),
              ),
              const Spacer(),
              if (fare != null)
                Text('$currency ${fare.toStringAsFixed(2)}',
                    style: const TextStyle(fontWeight: FontWeight.w700)),
            ]),
            const SizedBox(height: 10),
            Text((t['pickup_address'] ?? '').toString(),
                maxLines: 2, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Text((t['destination_address'] ?? '').toString(),
                maxLines: 2, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Text(
              prepaid
                  ? 'Viaje ${i + 1} · ✓ Pagado · no pagas nada'
                  : 'Viaje ${i + 1} · Por pagar al finalizar',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: prepaid ? ExpressColors.ok : theme.colorScheme.primary,
              ),
            ),
          ]),
        ),
      ),
    );
  }
}
