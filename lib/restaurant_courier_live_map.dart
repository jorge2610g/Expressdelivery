import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import 'core/runtime_channel.dart';
import 'core/supabase_client.dart';
import 'design/express_tokens.dart';
import 'friendly_app_error.dart';
import 'map_provider.dart';
import 'restaurant_ui.dart';
import 'services/express_service.dart';
import 'live_rows.dart';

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
int courierEtaMinutes(double meters, {double? routeSeconds}) {
  final secs = routeSeconds ?? (meters / (22000 / 3600));
  final min = (secs / 60).ceil();
  return min < 1 ? 1 : min;
}

/// Texto «Llega en 5 min». Menos de un minuto: «Llega en 1 min».
@visibleForTesting
String courierEtaText(int minutes) => 'Llega en $minutes min';

/// Mensajes rápidos del local al repartidor.
const courierQuickReplies = ['¿Dónde estás?', 'Ya está listo', 'Espera 5 min'];

/// «Moto», «Auto» según el tipo de vehículo guardado.
@visibleForTesting
String courierVehicleLabel(Object? type) {
  switch ('$type') {
    case 'motorcycle':
      return 'Moto';
    case 'car':
      return 'Auto';
    default:
      return 'Vehículo';
  }
}

/// Primer nombre para el encabezado («Carlos · va hacia el local»).
@visibleForTesting
String courierFirstName(String full) {
  final t = full.trim();
  return t.isEmpty ? 'Repartidor' : t.split(RegExp(r'\s+')).first;
}

/// Mapa en vivo del repartidor: ruta, tiempo estimado, ficha del repartidor y chat en la
/// misma ventana. Se ve solo mientras el viaje está en curso y se cierra solo al terminar.
/// Se actualiza cada 5 segundos. No muestra el teléfono del repartidor.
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
  static const _green = Color(0xFF2E9E5B);
  static const _orange = Color(0xFFD9822B);
  final MapController _map = MapController();
  final TextEditingController _text = TextEditingController();
  Timer? _poll;
  Map<String, dynamic>? _data;
  bool _ended = false;
  bool _loading = true;
  bool _sending = false;
  String? _error;
  String? _fatal;
  bool _fitted = false;
  int? _etaMin;
  DateTime? _etaAt;
  List<LatLng> _toStore = const [];
  List<LatLng> _toCustomer = const [];
  bool _toStoreStraight = false;
  bool _toCustomerStraight = false;
  Stream<List<Map<String, dynamic>>>? _msgStream;
  String? _msgStreamTrip;

  @override
  void initState() {
    super.initState();
    _load();
    _poll = Timer.periodic(const Duration(seconds: 5), (_) => _load());
  }

  @override
  void dispose() {
    _poll?.cancel();
    _text.dispose();
    super.dispose();
  }

  LatLng? _pt(Object? lat, Object? lng) {
    final a = num.tryParse('$lat')?.toDouble();
    final b = num.tryParse('$lng')?.toDouble();
    if (a == null || b == null || (a == 0 && b == 0)) return null;
    return LatLng(a, b);
  }

  Future<void> _load() async {
    if (_ended || _fatal != null) return;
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
      unawaited(_updateRoute(d));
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
    final pts = <LatLng>[];
    for (final p in [
      _pt(d['driver_latitude'], d['driver_longitude']),
      _pt(d['store_latitude'], d['store_longitude']),
      _pt(d['destination_latitude'], d['destination_longitude']),
    ]) {
      if (p != null) pts.add(p);
    }
    if (_fitted || pts.length < 2) return;
    _fitted = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      try {
        _map.fitCamera(CameraFit.coordinates(
            coordinates: pts, padding: const EdgeInsets.all(56), maxZoom: 16));
      } catch (_) {}
    });
  }

  /// Ruta por calles (Mapbox) con su duración; sin Mapbox, línea recta y sin duración.
  Future<({List<LatLng> points, double? seconds, bool straight})> _route(
      LatLng a, LatLng b) async {
    if (ExpressMapProvider.canUseMapboxDirections) {
      try {
        final r = await ExpressMapProvider.drivingRoute(from: a, to: b);
        if (r.points.length > 1) {
          return (points: r.points, seconds: r.durationSeconds, straight: false);
        }
      } catch (_) {}
    }
    return (points: [a, b], seconds: null, straight: true);
  }

  /// Ruta y tiempo estimado hasta el próximo punto (local o cliente), cada 30 s.
  Future<void> _updateRoute(Map<String, dynamic> d) async {
    final driver = _pt(d['driver_latitude'], d['driver_longitude']);
    final store = _pt(d['store_latitude'], d['store_longitude']);
    final dest = _pt(d['destination_latitude'], d['destination_longitude']);
    final toCustomer = d['trip_status'] == 'in_progress';
    final target = toCustomer ? dest : store;
    if (driver == null || target == null) return;
    final now = DateTime.now();
    if (_etaAt != null && now.difference(_etaAt!).inSeconds < 30) return;
    _etaAt = now;
    final straight = const Distance().as(LengthUnit.Meter, driver, target);
    final first = await _route(driver, target);
    var second = const <LatLng>[];
    var secondStraight = false;
    if (!toCustomer && store != null && dest != null) {
      final r = await _route(store, dest);
      second = r.points;
      secondStraight = r.straight;
    }
    if (!mounted) return;
    setState(() {
      _etaMin = courierEtaMinutes(straight, routeSeconds: first.seconds);
      _toStore = toCustomer ? const [] : first.points;
      _toCustomer = toCustomer ? first.points : second;
      _toStoreStraight = first.straight;
      _toCustomerStraight = toCustomer ? first.straight : secondStraight;
    });
  }

  Future<void> _send(String body) async {
    final text = body.trim();
    final tripId = _data?['trip_id']?.toString();
    if (text.isEmpty || tripId == null || _sending) return;
    setState(() => _sending = true);
    try {
      await ExpressService().sendMessage(tripId: tripId, body: text);
      _text.clear();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(friendlyActionError('No se pudo enviar', e))));
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  String _status(Map<String, dynamic> d) {
    switch (d['trip_status']?.toString()) {
      case 'driver_waiting':
        return 'llegó al local';
      case 'in_progress':
        return 'va en camino al cliente';
      default:
        return 'va hacia el local';
    }
  }

  String _fullName(Map<String, dynamic> d) {
    final n = d['driver_name']?.toString() ?? '';
    return n.trim().isEmpty ? widget.fallbackName : n.trim();
  }

  Widget _dot(IconData icon, Color color, {bool halo = false}) => Container(
        width: halo ? 40 : 30,
        height: halo ? 40 : 30,
        alignment: Alignment.center,
        decoration: BoxDecoration(
            shape: BoxShape.circle, color: color.withValues(alpha: halo ? .22 : 1)),
        child: halo
            ? Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(shape: BoxShape.circle, color: color),
                child: Icon(icon, size: 16, color: Colors.white))
            : Icon(icon, size: 17, color: Colors.white),
      );

  Widget _mapArea(Map<String, dynamic> d) {
    final driver = _pt(d['driver_latitude'], d['driver_longitude']);
    final store = _pt(d['store_latitude'], d['store_longitude']);
    final dest = _pt(d['destination_latitude'], d['destination_longitude']);
    final center = driver ?? store ?? dest ?? const LatLng(-20.2307, -70.1357);
    final toCustomer = d['trip_status'] == 'in_progress';
    return Stack(children: [
      Positioned.fill(
        child: FlutterMap(
          mapController: _map,
          options: MapOptions(initialCenter: center, initialZoom: 15),
          children: [
            const ExpressBaseTileLayer(),
            PolylineLayer(polylines: [
              // Línea recta (sin ruta por calles): trazo discontinuo para no aparentar calles.
              if (_toCustomer.length > 1 && !toCustomer)
                Polyline(
                    points: _toCustomer,
                    strokeWidth: 6,
                    pattern: _toCustomerStraight
                        ? StrokePattern.dashed(segments: const [10, 8])
                        : const StrokePattern.solid(),
                    color: ExpressColors.blue.withValues(alpha: .35)),
              if (toCustomer && _toCustomer.length > 1)
                Polyline(
                    points: _toCustomer,
                    strokeWidth: 6,
                    pattern: _toCustomerStraight
                        ? StrokePattern.dashed(segments: const [10, 8])
                        : const StrokePattern.solid(),
                    color: ExpressColors.blue),
              if (_toStore.length > 1)
                Polyline(
                    points: _toStore,
                    strokeWidth: 6,
                    pattern: _toStoreStraight
                        ? StrokePattern.dashed(segments: const [10, 8])
                        : const StrokePattern.solid(),
                    color: ExpressColors.blue),
            ]),
            MarkerLayer(markers: [
              if (store != null)
                Marker(
                    point: store,
                    width: 34,
                    height: 34,
                    child: _dot(Icons.restaurant_rounded, _orange)),
              if (dest != null)
                Marker(
                    point: dest,
                    width: 34,
                    height: 34,
                    child: _dot(Icons.home_rounded, _green)),
              if (driver != null)
                Marker(
                    point: driver,
                    width: 44,
                    height: 44,
                    child: _dot(Icons.two_wheeler_rounded, ExpressColors.blue, halo: true)),
            ]),
          ],
        ),
      ),
      Positioned(
        left: 12,
        top: 12,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 8)]),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(_etaMin == null ? '…' : '$_etaMin min',
                style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 20)),
            Text(toCustomer ? 'hasta el cliente' : 'hasta el local',
                style: const TextStyle(fontSize: 12, color: ExpressColors.textMuted)),
          ]),
        ),
      ),
      Positioned(
        right: 12,
        top: 12,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration:
              BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(99)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Container(
                width: 8,
                height: 8,
                decoration: const BoxDecoration(shape: BoxShape.circle, color: _green)),
            const SizedBox(width: 6),
            const Text('En vivo',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12, color: _green)),
          ]),
        ),
      ),
    ]);
  }

  Widget _chat(Map<String, dynamic> d) {
    final tripId = d['trip_id']?.toString();
    if (tripId == null) return const SizedBox.shrink();
    if (d['can_chat'] != true) {
      return const Padding(
        padding: EdgeInsets.only(top: 10),
        child: Text('El chat lo usa la cuenta que hizo la solicitud.',
            style: TextStyle(fontSize: 12, color: ExpressColors.textMuted)),
      );
    }
    final userId = ExpressService().userId;
    // El stream se crea una sola vez por viaje: el sondeo redibuja cada 5 s y no debe
    // volver a suscribirse (la lista parpadearía).
    if (_msgStreamTrip != tripId) {
      _msgStreamTrip = tripId;
      _msgStream = supabase
          .from('service_messages')
          .stream(primaryKey: ['id'])
          .eq('trip_id', tripId)
          .order('created_at', ascending: true)
          .map(uniqueLiveRows);
    }
    final stream = _msgStream!;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const SizedBox(height: 10),
      Wrap(spacing: 6, runSpacing: 6, children: [
        for (final q in courierQuickReplies)
          ActionChip(
              label: Text(q, style: const TextStyle(fontSize: 12)),
              onPressed: _sending ? null : () => _send(q)),
      ]),
      const SizedBox(height: 8),
      Container(
        height: 104,
        width: double.infinity,
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
            color: ExpressColors.raised, borderRadius: BorderRadius.circular(12)),
        child: StreamBuilder<List<Map<String, dynamic>>>(
          stream: stream,
          builder: (context, snap) {
            final rows = snap.data ?? const [];
            if (rows.isEmpty) {
              return const Text('Todavía no hay mensajes.',
                  style: TextStyle(fontSize: 12, color: ExpressColors.textMuted));
            }
            return ListView(
              reverse: true,
              children: [
                for (final m in rows.reversed)
                  Align(
                    alignment: m['sender_id'] == userId
                        ? Alignment.centerRight
                        : Alignment.centerLeft,
                    child: Container(
                      margin: const EdgeInsets.symmetric(vertical: 3),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                          color: m['sender_id'] == userId
                              ? ExpressColors.blue
                              : Colors.white,
                          borderRadius: BorderRadius.circular(12)),
                      child: Text('${m['body'] ?? ''}',
                          style: TextStyle(
                              fontSize: 13,
                              color: m['sender_id'] == userId ? Colors.white : null)),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
      const SizedBox(height: 8),
      Row(children: [
        Expanded(
          child: TextField(
            controller: _text,
            maxLength: 2000,
            decoration: const InputDecoration(
                hintText: 'Escribe al repartidor…',
                counterText: '',
                isDense: true,
                border: OutlineInputBorder()),
            onSubmitted: _send,
          ),
        ),
        const SizedBox(width: 8),
        FilledButton(
            onPressed: _sending ? null : () => _send(_text.text),
            child: const Text('Enviar')),
      ]),
    ]);
  }

  Widget _driverRow(Map<String, dynamic> d) {
    final name = _fullName(d);
    final rating = num.tryParse('${d['driver_rating']}');
    final sub = [
      courierVehicleLabel(d['vehicle_type']),
      if (rating != null && rating > 0) '★ ${rating.toStringAsFixed(1)}',
    ].join(' · ');
    return Row(children: [
      CircleAvatar(
          radius: 20,
          backgroundColor: ExpressColors.blue,
          child: Text(name.substring(0, 1).toUpperCase(),
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800))),
      const SizedBox(width: 10),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          Text(sub, style: const TextStyle(color: ExpressColors.textMuted, fontSize: 13)),
        ]),
      ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final d = _data;
    final ended = _ended;
    final title = ended
        ? 'El viaje terminó'
        : (d == null ? 'Mapa en vivo' : '${courierFirstName(_fullName(d))} · ${_status(d)}');
    Widget body;
    if (_loading) {
      body = const SizedBox(height: 260, child: Center(child: CircularProgressIndicator()));
    } else if (_fatal != null) {
      body = SizedBox(
          height: 160,
          child: Center(
              child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(_fatal!, textAlign: TextAlign.center))));
    } else if (ended || d == null) {
      body = const SizedBox(
          height: 160,
          child: Center(
              child: Text('Esta vista en tiempo real ya terminó.',
                  textAlign: TextAlign.center)));
    } else {
      body = Column(mainAxisSize: MainAxisSize.min, children: [
        SizedBox(height: 260, width: double.infinity, child: _mapArea(d)),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _driverRow(d),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(_error!,
                    style: const TextStyle(fontSize: 12, color: ExpressColors.textMuted)),
              ),
            _chat(d),
          ]),
        ),
      ]);
    }
    return Dialog(
      constraints: const BoxConstraints(minWidth: 280, maxWidth: 480),
      insetPadding: const EdgeInsets.all(16),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(RUi.radius)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480, maxHeight: 760),
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
              child: Row(children: [
                Expanded(
                  child: Text(title,
                      style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17)),
                ),
                IconButton(
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: const Icon(Icons.close)),
              ]),
            ),
            body,
          ]),
        ),
      ),
    );
  }
}
