import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import 'design/express_skeleton.dart';
import 'whatsapp_verification_gate.dart';

import 'cancellation_fee_confirmation.dart';
import 'driver_wallet_gateway_dialog.dart';
import 'location_picker.dart';
import 'map_provider.dart';
import 'services/express_service.dart';

/// Viajes adicionales de mototaxi (interruptor «Varios mototaxis a la vez» del panel).
/// Solo Moto Express y Moto Plus. El segundo y el tercer viaje se pagan por QR
/// antes de enviar la solicitud; si se cancelan, el dinero queda en la billetera.
const _extraMotoServices = <String, String>{
  'motorcycle': 'Moto Express',
  'motorcycle_comfort': 'Moto Plus',
};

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
              style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900)),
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
                                  ?.copyWith(fontWeight: FontWeight.w900)),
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
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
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
  /// Solo la tarjeta, para ponerla dentro del inicio.
  final bool inline;
  const ActiveRequestsCard({
    super.key,
    required this.service,
    required this.onOpenMain,
    required this.onChanged,
    required this.fallback,
    this.bottomPanel,
    this.inline = false,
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
                          fontWeight: FontWeight.w900,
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
    if (widget.inline) return card;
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
          ? const ExpressSkeleton(ExpressSkeletonKind.cards)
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
    const colors = <Color>[Color(0xFF1F3FAE), Color(0xFFE4572E), Color(0xFF7B3FE4)];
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
                    style: TextStyle(color: color, fontWeight: FontWeight.w800)),
              ),
              const Spacer(),
              if (fare != null)
                Text('$currency ${fare.toStringAsFixed(2)}',
                    style: const TextStyle(fontWeight: FontWeight.w900)),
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
                fontWeight: FontWeight.w800,
                color: prepaid ? const Color(0xFF14A05A) : theme.colorScheme.primary,
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

class ExtraMotoTripsPage extends StatefulWidget {
  final ExpressService service;
  final PickedLocation? pickup;
  final String? countryCode;
  final LatLng? zoneCenter;
  final double? zoneRadiusKm;
  const ExtraMotoTripsPage({
    super.key,
    required this.service,
    required this.pickup,
    this.countryCode,
    this.zoneCenter,
    this.zoneRadiusKm,
  });

  @override
  State<ExtraMotoTripsPage> createState() => _ExtraMotoTripsPageState();
}

class _ExtraMotoTripsPageState extends State<ExtraMotoTripsPage> {
  Timer? _timer;
  Map<String, dynamic> _status = const {};
  List<Map<String, dynamic>> _trips = const [];
  double? _fare;
  String _currency = '';
  String? _quoteMessage;
  bool _quoting = false;
  bool _busy = false;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    unawaited(_reload());
    _timer = Timer.periodic(
      const Duration(seconds: 8),
      (_) => unawaited(_reload()),
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _reload() async {
    try {
      final results = await Future.wait([
        widget.service.extraTripStatus(amount: _fare),
        widget.service.extraTrips(),
      ]);
      if (!mounted) return;
      setState(() {
        _status = results[0] as Map<String, dynamic>;
        _trips = results[1] as List<Map<String, dynamic>>;
        _loaded = true;
      });
      if (_fare == null && !_quoting && _quoteMessage == null &&
          _template != null && _status['can_request_more'] == true) {
        unawaited(_requote());
      }
    } catch (_) {
      if (mounted) setState(() => _loaded = true);
    }
  }

  void _snack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  /// Viaje que se repite: el original (el más antiguo que sigue activo).
  Map<String, dynamic>? get _template {
    for (final t in _trips) {
      if (t['extra_trip'] != true) return t;
    }
    return _trips.isEmpty ? null : _trips.first;
  }

  PickedLocation? _loc(Map<String, dynamic> t, String prefix) {
    final lat = _asNum(t['${prefix}_latitude']);
    final lng = _asNum(t['${prefix}_longitude']);
    if (lat == null || lng == null) return null;
    return PickedLocation(
      label: (t['${prefix}_address'] ?? '').toString(),
      latitude: lat,
      longitude: lng,
    );
  }

  Future<({double km, int minutes})> _route(
    PickedLocation from,
    PickedLocation to,
  ) async {
    final a = LatLng(from.latitude, from.longitude);
    final b = LatLng(to.latitude, to.longitude);
    final direct = const Distance().as(LengthUnit.Meter, a, b) / 1000;
    var km = direct;
    var minutes = (direct / 30 * 60).clamp(1, 240).round();
    try {
      final route = await ExpressMapProvider.drivingRoute(from: a, to: b);
      if (route.distanceMeters != null) km = route.distanceMeters! / 1000;
      if (route.durationSeconds != null) {
        minutes = (route.durationSeconds! / 60).clamp(1, 1440).round();
      }
    } catch (_) {
      // Se usa la distancia directa como respaldo; el servidor fija el precio.
    }
    return (km: km, minutes: minutes);
  }

  Future<void> _requote() async {
    final t = _template;
    if (t == null) return;
    final from = _loc(t, 'pickup');
    final to = _loc(t, 'destination');
    if (from == null || to == null) {
      setState(() => _quoteMessage = 'No pudimos leer la ruta de tu viaje.');
      return;
    }
    setState(() {
      _quoting = true;
      _fare = null;
      _quoteMessage = null;
    });
    try {
      final storedKm = _asNum(t['route_distance_km']);
      final storedMin = _asNum(t['route_duration_minutes']);
      final route = (storedKm != null && storedKm > 0)
          ? (km: storedKm, minutes: (storedMin ?? 1).round().clamp(1, 1440))
          : await _route(from, to);
      final quote = await widget.service.quoteServiceFareForLocation(
        serviceKey: t['category']?.toString() ?? 'motorcycle',
        distanceKm: route.km,
        durationMinutes: route.minutes,
        latitude: from.latitude,
        longitude: from.longitude,
        destinationLatitude: to.latitude,
        destinationLongitude: to.longitude,
        priceMode: 'fixed',
      );
      if (!mounted) return;
      final amount = _asNum(quote['minimum_allowed_fare']) ??
          _asNum(quote['recommended_fare']) ??
          _asNum(quote['amount']);
      setState(() {
        _quoting = false;
        if (amount == null || amount <= 0) {
          _quoteMessage = 'No pudimos calcular el precio. Intenta otra vez.';
        } else {
          _fare = amount;
          _currency = quote['currency']?.toString() ?? '';
        }
      });
      await _reload();
    } catch (_) {
      if (mounted) {
        setState(() {
          _quoting = false;
          _quoteMessage = 'No pudimos calcular el precio. Intenta otra vez.';
        });
      }
    }
  }

  Future<void> _requestExtra() async {
    final t = _template;
    final fare = _fare;
    if (_busy || t == null || fare == null) return;
    final from = _loc(t, 'pickup');
    final to = _loc(t, 'destination');
    if (from == null || to == null) return;
    final category = t['category']?.toString() ?? 'motorcycle';
    setState(() => _busy = true);
    try {
      for (var attempt = 0; attempt < 3; attempt++) {
        final status = await widget.service.extraTripStatus(amount: fare);
        if (status['enabled'] != true) {
          throw StateError('Los viajes adicionales no están habilitados.');
        }
        if (status['can_request_more'] != true) {
          throw StateError('Ya tienes el máximo de viajes a la vez.');
        }
        final shortfall = _asNum(status['shortfall']) ?? 0;
        if (shortfall > 0) {
          if (!mounted) return;
          final paid = await payExtraTripShortfall(
              context, widget.service, shortfall, _currency);
          if (!paid) return;
        }
        try {
          final storedKm = _asNum(t['route_distance_km']);
          final storedMin = _asNum(t['route_duration_minutes']);
          final route = (storedKm != null && storedKm > 0)
              ? (km: storedKm, minutes: (storedMin ?? 1).round().clamp(1, 1440))
              : await _route(from, to);
          await runWithWhatsAppVerification<Map<String, dynamic>>(context, () => widget.service.createRideRequest(
            category: category,
            pickupAddress: from.label,
            destinationAddress: to.label,
            proposedFare: fare,
            pricingMode: 'fixed',
            pickupLatitude: from.latitude,
            pickupLongitude: from.longitude,
            destinationLatitude: to.latitude,
            destinationLongitude: to.longitude,
            routeDistanceKm: route.km,
            routeDurationMinutes: route.minutes,
          ));
          if (!mounted) return;
          _snack('Tu taxista extra ya está en búsqueda.');
          await _reload();
          return;
        } catch (e) {
          final text = e.toString();
          // El precio cambió o el saldo ya no alcanza: se pide el QR por la diferencia.
          if (text.contains('EXTRA_PREPAY') && attempt < 2) continue;
          rethrow;
        }
      }
    } catch (e) {
      _snack(_friendly(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _friendly(Object e) {
    var text = e.toString();
    text = text
        .replaceAll('Exception: ', '')
        .replaceAll('Bad state: ', '')
        .replaceAll(RegExp(r'PostgrestException\(message: '), '');
    final cut = text.indexOf(', code:');
    if (cut > 0) text = text.substring(0, cut);
    return text.replaceAll(RegExp(r'\s*\[\[EXTRA_PREPAY:[^\]]*\]\]'), '');
  }

  Future<void> _cancel(Map<String, dynamic> trip) async {
    final tripId = trip['trip_id']?.toString();
    final requestId = trip['request_id']?.toString();
    if (_busy || requestId == null) return;
    setState(() => _busy = true);
    try {
      if (tripId != null && tripId.isNotEmpty) {
        final fee = await confirmTripCancellationFee(
          context,
          widget.service,
          tripId,
        );
        if (fee == null) return;
        await widget.service.cancelTrip(
          tripId,
          reason: 'Cancelado por el pasajero',
          confirmedFee: fee,
        );
      } else {
        final fee = await confirmRideRequestCancellationFee(
          context,
          widget.service,
          requestId,
        );
        if (fee == null) return;
        await widget.service.cancelRideRequest(
          requestId,
          reason: 'Cancelado por el pasajero',
          confirmedFee: fee,
        );
      }
      _snack(trip['extra_trip'] == true
          ? 'Viaje cancelado. Tu pago sigue en tu billetera para otro viaje.'
          : 'Viaje cancelado.');
      await _reload();
    } catch (e) {
      _snack(_friendly(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  static const _driverColors = <Color>[
    Color(0xFF1F3FAE),
    Color(0xFFE4572E),
    Color(0xFF7B3FE4),
  ];

  Widget _tripsMap() {
    final t = _template;
    if (t == null) return const SizedBox.shrink();
    final from = _loc(t, 'pickup');
    final to = _loc(t, 'destination');
    if (from == null || to == null) return const SizedBox.shrink();
    final a = LatLng(from.latitude, from.longitude);
    final b = LatLng(to.latitude, to.longitude);
    final markers = <Marker>[
      Marker(
        point: a,
        width: 40,
        height: 40,
        child: const Icon(Icons.my_location_rounded,
            color: Color(0xFF22A559), size: 30),
      ),
      Marker(
        point: b,
        width: 40,
        height: 40,
        child: const Icon(Icons.location_on_rounded,
            color: Color(0xFFEF4444), size: 34),
      ),
    ];
    final points = <LatLng>[a, b];
    for (var i = 0; i < _trips.length; i++) {
      final lat = _asNum(_trips[i]['driver_latitude']);
      final lng = _asNum(_trips[i]['driver_longitude']);
      if (lat == null || lng == null) continue;
      final p = LatLng(lat, lng);
      points.add(p);
      markers.add(Marker(
        point: p,
        width: 38,
        height: 38,
        child: Container(
          decoration: BoxDecoration(
            color: _driverColors[i % _driverColors.length],
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 2),
          ),
          child: const Icon(Icons.two_wheeler_rounded,
              color: Colors.white, size: 20),
        ),
      ));
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: SizedBox(
        height: 210,
        child: FlutterMap(
          options: MapOptions(
            initialCameraFit: CameraFit.coordinates(
              coordinates: points,
              padding: const EdgeInsets.all(40),
              maxZoom: 16,
            ),
            interactionOptions: const InteractionOptions(
              flags: InteractiveFlag.pinchZoom | InteractiveFlag.drag,
            ),
          ),
          children: [
            const ExpressBaseTileLayer(),
            const ExpressMapAttribution(),
            PolylineLayer(polylines: [
              Polyline(points: [a, b], strokeWidth: 4, color: const Color(0xFF22A559)),
            ]),
            MarkerLayer(markers: markers),
          ],
        ),
      ),
    );
  }

  Widget _driverCard(Map<String, dynamic> trip, int index) {
    final theme = Theme.of(context);
    final color = _driverColors[index % _driverColors.length];
    final status = trip['status']?.toString() ?? '';
    final prepaid = trip['extra_trip'] == true;
    final name = (trip['driver_name'] ?? '').toString();
    final vehicle = (trip['vehicle_summary'] ?? '').toString();
    final fare = _asNum(trip['fare']);
    final currency = (trip['currency'] ?? _currency).toString();
    final searching = status == 'searching' || status == 'offers_received';
    final title = searching
        ? 'Buscando conductor…'
        : switch (status) {
            'driver_waiting' => '${name.isEmpty ? 'Tu conductor' : name} ya llegó',
            'driver_assigned' ||
            'driver_arriving' =>
              '${name.isEmpty ? 'Tu conductor' : name} viene en camino',
            _ => name.isEmpty ? _statusLabel(status) : name,
          };
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: color.withValues(alpha: 0.45), width: 1.5),
      ),
      child: Row(children: [
        CircleAvatar(
          backgroundColor: color,
          child: const Icon(Icons.two_wheeler_rounded, color: Colors.white),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title,
                style: theme.textTheme.titleSmall
                    ?.copyWith(fontWeight: FontWeight.w900)),
            Text([
              _extraMotoServices[trip['category']] ?? '${trip['category']}',
              if (vehicle.isNotEmpty) vehicle,
              _statusLabel(status),
            ].join(' · '),
                style: theme.textTheme.bodySmall),
            const SizedBox(height: 4),
            Text(
              prepaid
                  ? '✓ Viaje pagado · no pagas nada'
                  : (fare == null
                      ? 'Se cobra al finalizar'
                      : 'Tienes que pagar: $currency ${fare.toStringAsFixed(2)}'),
              style: TextStyle(
                fontWeight: FontWeight.w800,
                color: prepaid ? const Color(0xFF14A05A) : theme.colorScheme.primary,
              ),
            ),
          ]),
        ),
        TextButton(
          onPressed: _busy ? null : () => _cancel(trip),
          child: const Text('Cancelar'),
        ),
      ]),
    );
  }

  String _statusLabel(String status) {
    switch (status) {
      case 'searching':
      case 'offers_received':
        return 'Buscando conductor';
      case 'driver_assigned':
      case 'driver_arriving':
        return 'Conductor en camino';
      case 'driver_waiting':
        return 'Conductor esperando';
      case 'passenger_on_way':
        return 'En camino al viaje';
      case 'in_progress':
        return 'En viaje';
      default:
        return status;
    }
  }

  @override
  Widget build(BuildContext context) {
    final enabled = _status['enabled'] == true;
    final canMore = _status['can_request_more'] == true;
    final max = (_status['max'] as num?)?.toInt() ?? 3;
    final balance = _asNum(_status['available_balance']) ?? 0;
    final shortfall = _asNum(_status['shortfall']) ?? 0;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Taxista extra')),
      body: !_loaded
          ? const ExpressSkeleton(ExpressSkeletonKind.form)
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (!enabled)
                  const Text(
                    'Pedir más de un mototaxi no está disponible por ahora.',
                  ),
                if (enabled) ...[
                  if (_trips.isEmpty)
                    const Text('No tienes viajes activos.')
                  else ...[
                    _tripsMap(),
                    const SizedBox(height: 12),
                    Text('Tus conductores (${_trips.length} de $max)',
                        style: theme.textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 8),
                    for (var i = 0; i < _trips.length; i++)
                      _driverCard(_trips[i], i),
                  ],
                  const SizedBox(height: 20),
                  Text('Solicitar un taxista extra',
                      style: theme.textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 4),
                  const Text(
                    'Se pide otro conductor para el mismo viaje: misma recogida, '
                    'mismo destino y mismo precio. Cada conductor ve tu ubicación '
                    'y tu ruta en su propio panel. El pago del taxista extra es '
                    'por QR antes de enviar la solicitud. Los cupones no se aplican. '
                    'Si cancelas, tu pago sigue en tu billetera.',
                  ),
                  const SizedBox(height: 12),
                  if (!canMore)
                    Text('Ya tienes el máximo de $max viajes a la vez.')
                  else if (_template == null)
                    const Text('No tienes un viaje activo para repetir.')
                  else ...[
                    Text('Servicio: ${_extraMotoServices[_template!['category']] ?? _template!['category']}'),
                    Text('Recogida: ${_template!['pickup_address'] ?? ''}'),
                    Text('Destino: ${_template!['destination_address'] ?? ''}'),
                    const SizedBox(height: 12),
                    if (_quoting) const LinearProgressIndicator(),
                    if (_quoteMessage != null) Text(_quoteMessage!),
                    if (_fare != null) ...[
                      Text(
                        'Precio fijo: $_currency ${_fare!.toStringAsFixed(2)}',
                        style: theme.textTheme.titleLarge
                            ?.copyWith(fontWeight: FontWeight.w900),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        shortfall > 0
                            ? 'Tu billetera tiene $_currency ${balance.toStringAsFixed(2)}. '
                                'Pagarás $_currency ${shortfall.toStringAsFixed(2)} por QR.'
                            : 'Tu billetera ya cubre este viaje ($_currency ${balance.toStringAsFixed(2)}).',
                      ),
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        onPressed: _busy ? null : _requestExtra,
                        icon: _busy
                            ? const SizedBox.square(
                                dimension: 16,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.qr_code_2_rounded),
                        label: Text(shortfall > 0
                            ? 'Pagar con QR y pedir'
                            : 'Solicitar taxista extra'),
                      ),
                    ],
                  ],
                ],
              ],
            ),
    );
  }
}
