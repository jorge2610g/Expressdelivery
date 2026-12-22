import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import 'design/passenger_palette.dart';
import 'map_provider.dart';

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
  /// Null mientras se calcula; vacía si no se pudo.
  List<LatLng>? _road;
  int _request = 0;
  final MapController _map = MapController();
  bool _ready = false;

  bool get _hasRoad => (_road?.length ?? 0) >= 2;

  List<LatLng> get _points => [
    widget.store,
    if (_hasRoad) ..._road!,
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
      _road = null;
      WidgetsBinding.instance.addPostFrameCallback((_) => _fit());
      _load();
    }
  }

  Future<void> _load() async {
    final request = ++_request;
    var road = const <LatLng>[];
    try {
      road = await widget.loadRoute(widget.store, widget.home);
    } catch (_) {}
    if (!mounted || request != _request) return;
    setState(() => _road = road);
    _fit();
  }

  @override
  Widget build(BuildContext context) {
    final road = _road;
    final hasRoad = _hasRoad;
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
            if (road != null)
              PolylineLayer(
                polylines: [
                  if (hasRoad)
                    Polyline(
                      points: points,
                      color: PassengerPalette.blue,
                      strokeWidth: 4,
                      borderColor: Colors.white,
                      borderStrokeWidth: 1.5,
                      strokeCap: StrokeCap.round,
                      strokeJoin: StrokeJoin.round,
                    )
                  else
                    // Sin ruta: puntos, para no fingir un camino.
                    Polyline(
                      points: points,
                      color: PassengerPalette.blue,
                      strokeWidth: 3,
                      pattern: const StrokePattern.dotted(spacingFactor: 2.5),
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
