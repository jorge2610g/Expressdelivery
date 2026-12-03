import 'dart:async';

import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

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

/// Botón flotante del inicio: aparece solo si el interruptor está encendido y
/// el pasajero ya tiene un viaje o una solicitud activa.
class ExtraMotoEntryButton extends StatefulWidget {
  final ExpressService service;
  final PickedLocation? Function() pickup;
  final Future<String?> Function() countryCode;
  final Future<({LatLng center, double radiusKm})?> Function() searchZone;
  final VoidCallback onChanged;
  const ExtraMotoEntryButton({
    super.key,
    required this.service,
    required this.pickup,
    required this.countryCode,
    required this.searchZone,
    required this.onChanged,
  });

  @override
  State<ExtraMotoEntryButton> createState() => _ExtraMotoEntryButtonState();
}

class _ExtraMotoEntryButtonState extends State<ExtraMotoEntryButton> {
  Timer? _timer;
  Map<String, dynamic>? _status;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
    _timer = Timer.periodic(
      const Duration(seconds: 20),
      (_) => unawaited(_load()),
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final status = await widget.service.extraTripStatus();
      if (mounted) setState(() => _status = status);
    } catch (_) {
      // Sin respuesta no se muestra el botón: la función sigue apagada para el pasajero.
    }
  }

  Future<void> _open() async {
    final zone = await widget.searchZone();
    final country = await widget.countryCode();
    if (!mounted) return;
    await Navigator.push<void>(
      context,
      MaterialPageRoute<void>(
        builder: (_) => ExtraMotoTripsPage(
          service: widget.service,
          pickup: widget.pickup(),
          countryCode: country,
          zoneCenter: zone?.center,
          zoneRadiusKm: zone?.radiusKm,
        ),
      ),
    );
    if (!mounted) return;
    await _load();
    widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final status = _status;
    if (status == null || status['enabled'] != true) {
      return const SizedBox.shrink();
    }
    final active = (status['active_count'] as num?)?.toInt() ?? 0;
    final canMore = status['can_request_more'] == true;
    if (active < 1) return const SizedBox.shrink();
    return Material(
      elevation: 6,
      color: Theme.of(context).colorScheme.primary,
      borderRadius: BorderRadius.circular(22),
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: _open,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(
              canMore ? Icons.add_circle_outline : Icons.list_alt_rounded,
              size: 18,
              color: Theme.of(context).colorScheme.onPrimary,
            ),
            const SizedBox(width: 6),
            Text(
              canMore ? 'Otro mototaxi' : 'Mis viajes ($active)',
              style: TextStyle(
                color: Theme.of(context).colorScheme.onPrimary,
                fontWeight: FontWeight.w800,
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
  String _category = 'motorcycle';
  PickedLocation? _destination;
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
    } catch (_) {
      if (mounted) setState(() => _loaded = true);
    }
  }

  void _snack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _pickDestination() async {
    final from = widget.pickup;
    final result = await Navigator.push<PickedLocation>(
      context,
      MaterialPageRoute<PickedLocation>(
        builder: (_) => LocationPickerPage(
          title: '¿A dónde va el otro mototaxi?',
          countryCode: widget.countryCode,
          zoneCenter: widget.zoneCenter,
          zoneRadiusKm: widget.zoneRadiusKm,
          initialLabel: _destination?.label,
          initialLatitude: _destination?.latitude,
          initialLongitude: _destination?.longitude,
          forbiddenLatitude: from?.latitude,
          forbiddenLongitude: from?.longitude,
          forbiddenMessage:
              'No puedes usar la misma ubicación como origen y destino.',
        ),
      ),
    );
    if (result == null || !mounted) return;
    setState(() => _destination = result);
    await _requote();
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
    final from = widget.pickup;
    final to = _destination;
    if (from == null || to == null) return;
    setState(() {
      _quoting = true;
      _fare = null;
      _quoteMessage = null;
    });
    try {
      final route = await _route(from, to);
      final quote = await widget.service.quoteServiceFareForLocation(
        serviceKey: _category,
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
    final from = widget.pickup;
    final to = _destination;
    final fare = _fare;
    if (_busy || from == null || to == null || fare == null) return;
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
          final paid = status['simulated_payment'] == true
              ? await _simulateQr(shortfall)
              : await _payWithQr(shortfall);
          if (!paid) return;
        }
        try {
          final route = await _route(from, to);
          await widget.service.createRideRequest(
            category: _category,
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
          );
          if (!mounted) return;
          setState(() {
            _destination = null;
            _fare = null;
          });
          _snack('Tu mototaxi adicional ya está en búsqueda.');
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

  /// Cuentas de Prueba: no se mueve dinero real; el pago se simula con un botón.
  Future<bool> _simulateQr(double amount) async {
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Pago del viaje adicional (Prueba)'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 150,
            height: 150,
            color: Colors.white,
            alignment: Alignment.center,
            child: const Icon(Icons.qr_code_2_rounded, size: 120, color: Colors.black87),
          ),
          const SizedBox(height: 10),
          Text('$_currency ${amount.toStringAsFixed(2)}',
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
    );
    if (ok != true) return false;
    await widget.service.simulateExtraTripPrepay(amount);
    return true;
  }

  Future<bool> _payWithQr(double amount) async {
    final checkout = await widget.service.createExtraTripPrepayGateway(amount);
    if (!mounted) return false;
    var approved = false;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => DriverWalletGatewayDialog(
        service: widget.service,
        checkout: checkout,
        onApproved: () {
          approved = true;
        },
      ),
    );
    return approved;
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
      appBar: AppBar(title: const Text('Varios mototaxis')),
      body: !_loaded
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (!enabled)
                  const Text(
                    'Pedir más de un mototaxi no está disponible por ahora.',
                  ),
                if (enabled) ...[
                  Text('Tus viajes activos (${_trips.length} de $max)',
                      style: theme.textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 8),
                  if (_trips.isEmpty)
                    const Text('No tienes viajes activos.'),
                  for (final trip in _trips)
                    Card(
                      child: ListTile(
                        title: Text(
                          '${_extraMotoServices[trip['category']] ?? trip['category']}'
                          ' · ${_statusLabel(trip['status']?.toString() ?? '')}',
                        ),
                        subtitle: Text([
                          if ((trip['destination_address'] ?? '')
                              .toString()
                              .isNotEmpty)
                            'Destino: ${trip['destination_address']}',
                          if ((trip['driver_name'] ?? '').toString().isNotEmpty)
                            'Conductor: ${trip['driver_name']}'
                                '${(trip['vehicle_summary'] ?? '').toString().isNotEmpty ? ' · ${trip['vehicle_summary']}' : ''}',
                          if (trip['extra_trip'] == true)
                            'Viaje adicional pagado por QR',
                        ].join('\n')),
                        isThreeLine: true,
                        trailing: TextButton(
                          onPressed: _busy ? null : () => _cancel(trip),
                          child: const Text('Cancelar'),
                        ),
                      ),
                    ),
                  const SizedBox(height: 20),
                  Text('Pedir otro mototaxi',
                      style: theme.textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 4),
                  const Text(
                    'El segundo y el tercer viaje se pagan por QR antes de '
                    'enviar la solicitud. Los cupones no se aplican a viajes '
                    'adicionales. Si cancelas, tu pago sigue en tu billetera '
                    'para usarlo en otro viaje.',
                  ),
                  const SizedBox(height: 12),
                  if (!canMore)
                    Text('Ya tienes el máximo de $max viajes a la vez.')
                  else ...[
                    Wrap(spacing: 8, children: [
                      for (final entry in _extraMotoServices.entries)
                        ChoiceChip(
                          label: Text(entry.value),
                          selected: _category == entry.key,
                          onSelected: _busy
                              ? null
                              : (_) {
                                  setState(() => _category = entry.key);
                                  unawaited(_requote());
                                },
                        ),
                    ]),
                    const SizedBox(height: 12),
                    if (widget.pickup == null)
                      const Text(
                        'Activa tu ubicación en el inicio para pedir otro mototaxi.',
                      )
                    else ...[
                      Text('Recogida: ${widget.pickup!.label}'),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed: _busy ? null : _pickDestination,
                        icon: const Icon(Icons.place_outlined),
                        label: Text(_destination?.label ?? 'Elegir destino'),
                      ),
                    ],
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
                            : 'Pedir mototaxi'),
                      ),
                    ],
                  ],
                ],
              ],
            ),
    );
  }
}
