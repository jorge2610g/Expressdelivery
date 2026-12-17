import 'dart:async';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import 'connected_center.dart' show ServiceChatPage;
import 'core/runtime_channel.dart';
import 'core/supabase_client.dart';
import 'design/express_tokens.dart';
import 'map_provider.dart';
import 'restaurant_ui.dart';
import 'services/express_service.dart';

/// ¿Está encendido el mapa en vivo para este local? (interruptor por alcance)
Future<bool> fetchCourierLiveEnabled(String merchantId) async {
  try {
    final r = await supabase.rpc('marketplace_courier_live_enabled_v1', params: {
      'p_merchant_id': merchantId,
      'p_channel': ExpressRuntimeChannel.name,
    });
    return r == true;
  } catch (_) {
    return false;
  }
}

/// Minutos estimados con la distancia en línea recta, a ~22 km/h, para cuando no hay ruta.
@visibleForTesting
int courierEtaMinutes(double meters, {double? routeSeconds}) {
  final secs = routeSeconds ?? (meters / (22000 / 3600));
  final min = (secs / 60).ceil();
  return min < 1 ? 1 : min;
}

/// Texto «Llega en 5 min». Menos de un minuto: «Llega en 1 min».
@visibleForTesting
String courierEtaText(int minutes) => 'Llega en $minutes min';

/// Mapa en vivo del repartidor: se ve solo mientras el viaje está en curso y se cierra
/// solo cuando termina. Se actualiza cada 5 segundos.
class CourierLiveMapDialog extends StatefulWidget {
  const CourierLiveMapDialog({
    super.key,
    required this.merchantId,
    required this.rideRequestId,
    required this.fallbackName,
    this.onEnded,
  });
  final String merchantId;
  final String rideRequestId;
  final String fallbackName;
  final VoidCallback? onEnded;

  @override
  State<CourierLiveMapDialog> createState() => _CourierLiveMapDialogState();
}

class _CourierLiveMapDialogState extends State<CourierLiveMapDialog> {
  final MapController _map = MapController();
  Timer? _poll;
  Map<String, dynamic>? _data;
  bool _ended = false;
  bool _loading = true;
  String? _error;
  String? _fatal;
  bool _fitted = false;
  int? _etaMin;
  DateTime? _etaAt;

  @override
  void initState() {
    super.initState();
    _load();
    _poll = Timer.periodic(const Duration(seconds: 5), (_) => _load());
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  LatLng? _pt(Object? lat, Object? lng) {
    final a = num.tryParse('$lat')?.toDouble();
    final b = num.tryParse('$lng')?.toDouble();
    if (a == null || b == null || (a == 0 && b == 0)) return null;
    return LatLng(a, b);
  }

  Future<void> _load() async {
    if (_ended) return;
    try {
      final raw = await supabase.rpc('marketplace_courier_live_v1', params: {
        'p_merchant_id': widget.merchantId,
        'p_ride_request_id': widget.rideRequestId,
        'p_channel': ExpressRuntimeChannel.name,
      });
      if (!mounted) return;
      final d = Map<String, dynamic>.from(raw as Map);
      if (d['feature_enabled'] == false) {
        _poll?.cancel();
        setState(() {
          _loading = false;
          _fatal = 'El mapa en vivo no está disponible en este momento.';
        });
        return;
      }
      if (d['active'] != true) {
        _ended = true;
        _poll?.cancel();
        setState(() {
          _data = d;
          _loading = false;
        });
        widget.onEnded?.call();
        Timer(const Duration(seconds: 3), () {
          if (mounted) Navigator.of(context).maybePop();
        });
        return;
      }
      setState(() {
        _data = d;
        _loading = false;
        _error = null;
      });
      unawaited(_updateEta(d));
      _fitCamera(d);
    } catch (e) {
      if (!mounted) return;
      if (e.toString().contains('No autorizado')) {
        _poll?.cancel();
        setState(() {
          _loading = false;
          _fatal = 'No tienes permiso para ver este mapa.';
        });
        return;
      }
      setState(() {
        _loading = false;
        _error = 'No se pudo actualizar el mapa. Reintentando…';
      });
    }
  }

  void _fitCamera(Map<String, dynamic> d) {
    final pts = <LatLng>[
      if (_pt(d['driver_latitude'], d['driver_longitude']) != null)
        _pt(d['driver_latitude'], d['driver_longitude'])!,
      if (_pt(d['store_latitude'], d['store_longitude']) != null)
        _pt(d['store_latitude'], d['store_longitude'])!,
      if (_pt(d['destination_latitude'], d['destination_longitude']) != null)
        _pt(d['destination_latitude'], d['destination_longitude'])!,
    ];
    if (_fitted || pts.length < 2) return;
    _fitted = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      try {
        _map.fitCamera(CameraFit.coordinates(
            coordinates: pts, padding: const EdgeInsets.all(48), maxZoom: 16));
      } catch (_) {}
    });
  }

  /// Tiempo estimado hasta el próximo punto (local o cliente), recalculado cada 30 s.
  Future<void> _updateEta(Map<String, dynamic> d) async {
    final driver = _pt(d['driver_latitude'], d['driver_longitude']);
    final goesToCustomer = d['trip_status'] == 'in_progress';
    final target = goesToCustomer
        ? _pt(d['destination_latitude'], d['destination_longitude'])
        : _pt(d['store_latitude'], d['store_longitude']);
    if (driver == null || target == null) return;
    final now = DateTime.now();
    if (_etaAt != null && now.difference(_etaAt!).inSeconds < 30) return;
    _etaAt = now;
    final straight = const Distance().as(LengthUnit.Meter, driver, target);
    double? routeSeconds;
    if (ExpressMapProvider.canUseMapboxDirections) {
      try {
        final r = await ExpressMapProvider.drivingRoute(from: driver, to: target);
        routeSeconds = r.durationSeconds;
      } catch (_) {}
    }
    if (!mounted) return;
    setState(() => _etaMin = courierEtaMinutes(straight, routeSeconds: routeSeconds));
  }

  String _title(Map<String, dynamic> d) {
    final n = d['driver_name']?.toString();
    final who = (n == null || n.isEmpty) ? widget.fallbackName : n;
    switch (d['trip_status']?.toString()) {
      case 'driver_waiting':
        return '$who llegó al local';
      case 'in_progress':
        return '$who va en camino al cliente';
      default:
        return '$who va hacia el local';
    }
  }

  void _openChat(Map<String, dynamic> d) {
    final tripId = d['trip_id']?.toString();
    if (tripId == null) return;
    Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => ServiceChatPage(
            service: ExpressService(),
            title: 'Chat con ${d['driver_name'] ?? widget.fallbackName}',
            tripId: tripId)));
  }

  @override
  Widget build(BuildContext context) {
    final d = _data;
    final ended = _ended;
    final driver = d == null ? null : _pt(d['driver_latitude'], d['driver_longitude']);
    final store = d == null ? null : _pt(d['store_latitude'], d['store_longitude']);
    final dest =
        d == null ? null : _pt(d['destination_latitude'], d['destination_longitude']);
    final center = driver ?? store ?? dest ?? const LatLng(-20.2307, -70.1357);
    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(RUi.radius)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520, maxHeight: 640),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 8, 8),
            child: Row(children: [
              Expanded(
                child: Text(
                    ended
                        ? 'El viaje terminó'
                        : (d == null ? 'Mapa en vivo' : _title(d)),
                    style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
              ),
              IconButton(
                  onPressed: () => Navigator.of(context).maybePop(),
                  icon: const Icon(Icons.close)),
            ]),
          ),
          Flexible(
            child: SizedBox(
              height: 340,
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _fatal != null
                      ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(_fatal!, textAlign: TextAlign.center)))
                  : ended
                      ? const Center(
                          child: Text('Esta vista en tiempo real ya terminó.',
                              textAlign: TextAlign.center))
                      : FlutterMap(
                          mapController: _map,
                          options: MapOptions(initialCenter: center, initialZoom: 15),
                          children: [
                            const ExpressBaseTileLayer(),
                            MarkerLayer(markers: [
                              if (store != null)
                                Marker(
                                    point: store,
                                    width: 44,
                                    height: 44,
                                    child: const Icon(Icons.storefront_rounded,
                                        size: 34, color: ExpressColors.blue)),
                              if (dest != null)
                                Marker(
                                    point: dest,
                                    width: 44,
                                    height: 52,
                                    alignment: Alignment.topCenter,
                                    child: const Icon(Icons.location_pin,
                                        size: 44, color: ExpressColors.coral)),
                              if (driver != null)
                                Marker(
                                    point: driver,
                                    width: 44,
                                    height: 44,
                                    child: const Icon(Icons.two_wheeler_rounded,
                                        size: 36, color: Color(0xFF2E9E5B))),
                            ]),
                          ],
                        ),
            ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(_error!,
                  style: const TextStyle(fontSize: 12, color: ExpressColors.textMuted)),
            ),
          if (!ended && d != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
              child: Row(children: [
                Expanded(
                  child: Text(_etaMin == null ? 'Calculando llegada…' : courierEtaText(_etaMin!),
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                ),
                if (d['trip_id'] != null && d['can_chat'] == true)
                  FilledButton.icon(
                      onPressed: () => _openChat(d),
                      icon: const Icon(Icons.chat_bubble_outline, size: 18),
                      label: const Text('Chat')),
              ]),
            ),
        ]),
      ),
    );
  }
}
