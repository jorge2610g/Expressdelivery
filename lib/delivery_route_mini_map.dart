import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import 'design/passenger_palette.dart';
import 'map_provider.dart';
import 'road_route.dart';

/// Ruta por calles entre dos puntos; vacía si no se pudo calcular.
typedef DeliveryRouteLoader =
    Future<List<LatLng>> Function(LatLng from, LatLng to);

/// Mapa pequeño del pago: local, casa y la ruta real por calles, siempre
/// centrada y completa. No se mueve con el dedo.
class DeliveryRouteMiniMap extends StatefulWidget {
  const DeliveryRouteMiniMap({
    super.key,
    required this.store,
    required this.home,
    required this.loadRoute,
  });

  final LatLng store;
  final LatLng home;
  final DeliveryRouteLoader loadRoute;

  static const double height = 150;

  /// Diámetro de los íconos: chicos, para no tapar la ruta.
  static const double pin = 26;

  @override
  State<DeliveryRouteMiniMap> createState() => _DeliveryRouteMiniMapState();
}

class _DeliveryRouteMiniMapState extends State<DeliveryRouteMiniMap> {
  late final RoadRoute _route = RoadRoute(
    load: (from, to) => widget.loadRoute(from, to),
    onChanged: () {
      if (!mounted) return;
      setState(() {});
      _fit();
    },
  );

  String get _stage => '${widget.store}>${widget.home}';
  List<LatLng> get _road => _route.pointsFor(_stage);
  final MapController _map = MapController();
  bool _ready = false;

  bool get _hasRoad => _road.length >= 2;

  List<LatLng> get _points => [
    widget.store,
    ..._road,
    widget.home,
  ];

  CameraFit get _cameraFit => CameraFit.coordinates(
    coordinates: _points,
    // Medio ícono, su borde y aire.
    padding: const EdgeInsets.all(DeliveryRouteMiniMap.pin / 2 + 12),
    maxZoom: 16.5,
  );

  /// Reencuadra sin recrear el mapa, para no volver a cargarlo.
  void _fit() {
    if (!mounted || !_ready) return;
    if (widget.store == widget.home) {
      _map.move(widget.store, 16);
    } else {
      _map.fitCamera(_cameraFit);
    }
  }

  @override
  void dispose() {
    _route.dispose();
    _map.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant DeliveryRouteMiniMap old) {
    super.didUpdateWidget(old);
    if (old.store != widget.store || old.home != widget.home) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _fit());
      _load();
    }
  }

  void _load() {
    if (widget.store == widget.home) {
      _route.cancel();
    } else {
      _route.request(_stage, widget.store, widget.home);
    }
  }

  @override
  Widget build(BuildContext context) {
    final points = _points;
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: SizedBox(
        height: DeliveryRouteMiniMap.height,
        child: FlutterMap(
          mapController: _map,
          options: MapOptions(
            initialCenter: widget.store,
            initialZoom: 16,
            initialCameraFit: widget.store == widget.home ? null : _cameraFit,
            onMapReady: () {
              _ready = true;
              _fit();
            },
            interactionOptions: const InteractionOptions(
              flags: InteractiveFlag.none,
            ),
          ),
          children: [
            const ExpressBaseTileLayer(),
            // Sin ruta por calles no se dibuja ninguna línea.
            if (_hasRoad)
              PolylineLayer(
                polylines: [
                  Polyline(
                    points: points,
                    color: PassengerPalette.blue,
                    strokeWidth: 4,
                    borderColor: Colors.white,
                    borderStrokeWidth: 1.5,
                    strokeCap: StrokeCap.round,
                    strokeJoin: StrokeJoin.round,
                  ),
                ],
              ),
            MarkerLayer(
              markers: [
                _pin(
                  widget.store,
                  Icons.storefront_rounded,
                  PassengerPalette.blue,
                  'Local',
                ),
                _pin(
                  widget.home,
                  Icons.home_rounded,
                  PassengerPalette.green,
                  'Entrega',
                ),
              ],
            ),
            const ExpressMapAttribution(compact: true),
          ],
        ),
      ),
    );
  }

  Marker _pin(LatLng point, IconData icon, Color color, String label) => Marker(
    point: point,
    width: DeliveryRouteMiniMap.pin,
    height: DeliveryRouteMiniMap.pin,
    child: Semantics(
      container: true,
      label: label,
      child: Container(
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 2),
          boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 4)],
        ),
        child: Icon(icon, color: Colors.white, size: 14),
      ),
    ),
  );
}
