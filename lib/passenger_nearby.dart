import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import 'design/passenger_palette.dart';
import 'map_provider.dart';
import 'map_vehicle_marker.dart';

/// «Cerca de ti»: conductores reales alrededor del pasajero, en vivo.
/// Especificación: docs/maquetas/flujo-pasajero/ESPECIFICACION.md, 4.27.

/// Vehículos que se buscan, según los servicios activos de la zona.
enum NearbyVehicles { motos, autos, mixed }

enum NearbyStatus { searching, live, empty, noLocation }

/// Vehículo en el mapa. El servidor no entrega identificadores (privacidad), así
/// que [id] es local: se conserva emparejando por cercanía entre consultas.
class NearbyVehicle {
  final int id;
  final String type;
  final double heading;
  final LatLng target;
  final LatLng shown;

  const NearbyVehicle({
    required this.id,
    required this.type,
    required this.heading,
    required this.target,
    required this.shown,
  });

  NearbyVehicle copyWith({LatLng? shown}) => NearbyVehicle(
        id: id,
        type: type,
        heading: heading,
        target: target,
        shown: shown ?? this.shown,
      );
}

const Distance _distance = Distance();

/// Servicios de viaje activos → qué vehículos se nombran y se dibujan.
NearbyVehicles nearbyVehiclesFor(List<Map<String, dynamic>> services) {
  var motos = false;
  var others = false;
  for (final service in services) {
    if (service['coming_soon'] == true) continue;
    final type = service['vehicle_type']?.toString();
    if (type == 'any') {
      motos = true;
      others = true;
    } else if (type == 'motorcycle') {
      motos = true;
    } else {
      others = true;
    }
  }
  if (motos && others) return NearbyVehicles.mixed;
  return others ? NearbyVehicles.autos : NearbyVehicles.motos;
}

bool nearbyVehicleMatches(NearbyVehicles kinds, String type) =>
    switch (kinds) {
      NearbyVehicles.motos => type == 'motorcycle',
      NearbyVehicles.autos => type != 'motorcycle',
      NearbyVehicles.mixed => true,
    };

/// Empareja la consulta nueva con la anterior por cercanía (mismo tipo, hasta
/// [maxMeters]) para que el vehículo se deslice en vez de saltar.
List<NearbyVehicle> matchNearbyVehicles(
  List<NearbyVehicle> previous,
  List<Map<String, dynamic>> rows, {
  required int Function() nextId,
  double maxMeters = 300,
}) {
  final parsed = <({String type, double heading, LatLng point})>[];
  for (final row in rows) {
    final lat = (row['latitude'] as num?)?.toDouble();
    final lng = (row['longitude'] as num?)?.toDouble();
    if (lat == null || lng == null || !lat.isFinite || !lng.isFinite) continue;
    parsed.add((
      type: row['vehicle_type']?.toString() ?? 'car',
      heading: (row['heading_degrees'] as num?)?.toDouble() ?? 0,
      point: LatLng(lat, lng),
    ));
  }
  final pairs = <({int prev, int next, double meters})>[
    for (var p = 0; p < previous.length; p++)
      for (var n = 0; n < parsed.length; n++)
        if (previous[p].type == parsed[n].type)
          (
            prev: p,
            next: n,
            meters: _distance(previous[p].target, parsed[n].point),
          ),
  ]..sort((a, b) => a.meters.compareTo(b.meters));
  final usedPrev = <int>{};
  final match = <int, int>{};
  for (final pair in pairs) {
    if (pair.meters > maxMeters) break;
    if (match.containsKey(pair.next) || usedPrev.contains(pair.prev)) continue;
    match[pair.next] = pair.prev;
    usedPrev.add(pair.prev);
  }
  return [
    for (var n = 0; n < parsed.length; n++)
      NearbyVehicle(
        id: match[n] == null ? nextId() : previous[match[n]!].id,
        type: parsed[n].type,
        heading: parsed[n].heading,
        target: parsed[n].point,
        shown: match[n] == null ? parsed[n].point : previous[match[n]!].shown,
      ),
  ];
}

/// Respaldo si la ruta falla: distancia a 22 km/h, nunca menos de 1 minuto.
int nearbyFallbackMinutes(double meters) =>
    math.max(1, (meters / 1000 / 22 * 60).ceil());

/// Texto de la píldora.
String nearbyPillText(
  NearbyStatus status,
  NearbyVehicles kinds,
  int count,
  int minutes,
) {
  switch (status) {
    case NearbyStatus.noLocation:
      return 'Activa tu ubicación para ver quién está cerca';
    case NearbyStatus.searching:
      return 'Buscando conductores cerca…';
    case NearbyStatus.empty:
      return 'Ahora no hay conductores cerca';
    case NearbyStatus.live:
      final one = count == 1;
      final word = switch (kinds) {
        NearbyVehicles.motos => one ? 'moto' : 'motos',
        NearbyVehicles.autos => one ? 'auto' : 'autos',
        NearbyVehicles.mixed => one ? 'conductor' : 'conductores',
      };
      final nearest =
          kinds == NearbyVehicles.motos ? 'la más cercana' : 'el más cercano';
      return '$count $word cerca · ${one ? '' : '$nearest '}a $minutes min';
  }
}

typedef NearbyFetch = Future<List<Map<String, dynamic>>> Function(LatLng at);
typedef NearbyRouteMinutes = Future<int?> Function(LatLng from, LatLng to);

Future<int?> _mapboxMinutes(LatLng from, LatLng to) async {
  final route = await ExpressMapProvider.drivingRoute(from: from, to: to);
  final seconds = route.durationSeconds;
  if (route.provider == 'direct' || seconds == null) return null;
  return math.max(1, (seconds / 60).ceil());
}

/// Consulta a los conductores mientras alguna pantalla con el mapa está a la
/// vista ([attach]/[detach]) y la app está en primer plano.
class NearbyDriversController extends ChangeNotifier
    with WidgetsBindingObserver {
  NearbyDriversController({
    required this.fetch,
    this.routeMinutes = _mapboxMinutes,
    this.interval = const Duration(seconds: 5),
  }) {
    WidgetsBinding.instance.addObserver(this);
  }

  final NearbyFetch fetch;
  final NearbyRouteMinutes routeMinutes;
  final Duration interval;

  /// Una consulta fallida conserva la última lista solo este tiempo.
  static const Duration staleGrace = Duration(seconds: 25);
  static const Duration _frame = Duration(milliseconds: 100);

  LatLng? _position;
  bool _locationDenied = false;
  NearbyVehicles _kinds = NearbyVehicles.motos;
  NearbyStatus _status = NearbyStatus.searching;
  List<NearbyVehicle> _vehicles = const [];
  int _minutes = 1;
  int _ids = 0;
  int _views = 0;
  bool _foreground = true;
  bool _fetching = false;
  bool _again = false;
  bool _disposed = false;
  DateTime? _lastOk;
  LatLng? _askedAt;
  Timer? _poll;
  Timer? _glide;
  int _glideLeft = 0;

  int? _etaDriver;
  LatLng? _etaDriverAt;
  LatLng? _etaMeAt;
  bool _etaBusy = false;

  LatLng? get position => _position;
  NearbyStatus get status => _position == null && _locationDenied
      ? NearbyStatus.noLocation
      : _status;
  List<NearbyVehicle> get vehicles => _vehicles;
  int get minutes => _minutes;
  NearbyVehicles get kinds => _kinds;
  String get pill => nearbyPillText(status, _kinds, _vehicles.length, _minutes);
  bool get _active => _views > 0 && _foreground && !_disposed;

  void attach() {
    _views++;
    if (_views == 1) _resume();
  }

  void detach() {
    _views = math.max(0, _views - 1);
    if (_views == 0) _pause();
  }

  void setKinds(NearbyVehicles value) {
    if (value == _kinds) return;
    _kinds = value;
    _vehicles = const [];
    _status = NearbyStatus.searching;
    _askedAt = null;
    _notifySoon();
    if (_active) unawaited(refresh());
  }

  /// Posición real del pasajero; [denied] = sin permiso o sin GPS.
  void updatePosition(LatLng? value, {bool denied = false}) {
    if (value == null) {
      if (_locationDenied == denied) return;
      _locationDenied = denied;
      _notifySoon();
      return;
    }
    _locationDenied = false;
    if (_position == value) return;
    _position = value;
    _notifySoon();
    if (!_active) return;
    if (_askedAt == null || _distance(_askedAt!, value) >= 30) {
      unawaited(refresh());
    } else {
      unawaited(_updateMinutes());
    }
  }

  void _notifySoon() {
    if (_disposed) return;
    // Puede llamarse durante un build del padre: se avisa después del cuadro.
    scheduleMicrotask(() {
      if (!_disposed) notifyListeners();
    });
  }

  void _resume() {
    _poll?.cancel();
    if (!_active) return;
    _poll = Timer.periodic(interval, (_) => unawaited(refresh()));
    unawaited(refresh());
  }

  void _pause() {
    _poll?.cancel();
    _poll = null;
    _glide?.cancel();
    _glide = null;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final foreground = state == AppLifecycleState.resumed;
    if (foreground == _foreground) return;
    _foreground = foreground;
    foreground ? _resume() : _pause();
  }

  Future<void> refresh() async {
    final at = _position;
    if (at == null || !_active) return;
    if (_fetching) {
      _again = true;
      return;
    }
    _fetching = true;
    final kinds = _kinds;
    _askedAt = at;
    try {
      final rows = (await fetch(at).timeout(const Duration(seconds: 12)))
          .where((row) => nearbyVehicleMatches(
              kinds, row['vehicle_type']?.toString() ?? 'car'))
          .toList();
      if (_disposed || kinds != _kinds) return;
      _lastOk = DateTime.now();
      _vehicles =
          matchNearbyVehicles(_vehicles, rows, nextId: () => ++_ids);
      _status =
          _vehicles.isEmpty ? NearbyStatus.empty : NearbyStatus.live;
      _startGlide();
      notifyListeners();
      unawaited(_updateMinutes());
    } catch (_) {
      if (_disposed) return;
      final last = _lastOk;
      if (last == null || DateTime.now().difference(last) > staleGrace) {
        _vehicles = const [];
        _status = NearbyStatus.searching;
        notifyListeners();
      }
    } finally {
      _fetching = false;
      if (_again) {
        _again = false;
        if (_active) unawaited(refresh());
      }
    }
  }

  /// Desliza cada vehículo hasta su posición nueva durante el intervalo.
  void _startGlide() {
    _glideLeft = interval.inMilliseconds ~/ _frame.inMilliseconds;
    if (_glide != null || !_active) return;
    _glide = Timer.periodic(_frame, (timer) {
      var moving = false;
      final steps = math.max(1, _glideLeft--);
      _vehicles = [
        for (final v in _vehicles)
          if (_glideLeft <= 0 || _distance(v.shown, v.target) < 1)
            v.shown == v.target ? v : v.copyWith(shown: v.target)
          else
            () {
              moving = true;
              return v.copyWith(
                shown: LatLng(
                  v.shown.latitude +
                      (v.target.latitude - v.shown.latitude) / steps,
                  v.shown.longitude +
                      (v.target.longitude - v.shown.longitude) / steps,
                ),
              );
            }(),
      ];
      if (!moving) {
        timer.cancel();
        _glide = null;
      }
      notifyListeners();
    });
  }

  /// Minutos del más cercano: ruta real; se recalcula solo si cambia el más
  /// cercano o alguno de los dos se movió más de 200 m.
  Future<void> _updateMinutes() async {
    final me = _position;
    if (me == null || _vehicles.isEmpty) return;
    var nearest = _vehicles.first;
    for (final v in _vehicles) {
      if (_distance(v.target, me) < _distance(nearest.target, me)) nearest = v;
    }
    final same = nearest.id == _etaDriver &&
        _distance(nearest.target, _etaDriverAt!) <= 200 &&
        _distance(me, _etaMeAt!) <= 200;
    if (same || _etaBusy) return;
    _etaBusy = true;
    _etaDriver = nearest.id;
    _etaDriverAt = nearest.target;
    _etaMeAt = me;
    final fallback = nearbyFallbackMinutes(_distance(nearest.target, me));
    if (_minutes != fallback) {
      _minutes = fallback;
      notifyListeners();
    }
    try {
      final minutes = await routeMinutes(nearest.target, me)
          .timeout(const Duration(seconds: 8));
      if (!_disposed && minutes != null && minutes != _minutes) {
        _minutes = minutes;
        notifyListeners();
      }
    } catch (_) {
      // Queda el cálculo por distancia.
    } finally {
      _etaBusy = false;
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _pause();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}

/// Mantiene viva la consulta solo mientras esta pantalla es la de encima.
class NearbyWatch extends StatefulWidget {
  final NearbyDriversController controller;
  final bool active;
  final Widget child;
  const NearbyWatch({
    super.key,
    required this.controller,
    this.active = true,
    required this.child,
  });

  @override
  State<NearbyWatch> createState() => _NearbyWatchState();
}

class _NearbyWatchState extends State<NearbyWatch> {
  NearbyDriversController? _attached;

  void _sync(bool wanted) {
    final next = wanted ? widget.controller : null;
    if (identical(next, _attached)) return;
    _attached?.detach();
    _attached = next;
    next?.attach();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync(widget.active && (ModalRoute.isCurrentOf(context) ?? true) &&
        Visibility.of(context));
  }

  @override
  void didUpdateWidget(NearbyWatch old) {
    super.didUpdateWidget(old);
    _sync(widget.active && (ModalRoute.isCurrentOf(context) ?? true) &&
        Visibility.of(context));
  }

  @override
  void dispose() {
    _attached?.detach();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Marcadores de los conductores y tu punto azul, para cualquier FlutterMap.
class NearbyMarkersLayer extends StatelessWidget {
  final NearbyDriversController controller;
  final bool showMe;
  const NearbyMarkersLayer({
    super.key,
    required this.controller,
    this.showMe = true,
  });

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) => MarkerLayer(
        markers: [
          for (final v in controller.vehicles)
            mapVehicleMarker(
              key: ValueKey('nearby-${v.id}'),
              point: v.shown,
              kind: mapVehicleKind(vehicleType: v.type),
              headingDegrees: v.heading,
            ),
          if (showMe && controller.position != null)
            mapMeDotMarker(point: controller.position!),
        ],
      ),
    );
  }
}

/// Píldora blanca con la cantidad y los minutos.
class NearbyPill extends StatelessWidget {
  final NearbyDriversController controller;
  const NearbyPill({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final icon = switch (controller.status) {
          NearbyStatus.noLocation => Icons.location_off_rounded,
          NearbyStatus.searching => Icons.radar_rounded,
          NearbyStatus.empty => Icons.schedule_rounded,
          NearbyStatus.live => controller.kinds == NearbyVehicles.autos
              ? Icons.directions_car_rounded
              : Icons.two_wheeler_rounded,
        };
        return Semantics(
          liveRegion: true,
          child: Container(
            constraints: const BoxConstraints(minHeight: 36),
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 5),
            decoration: BoxDecoration(
              color: PassengerPalette.surface(context),
              borderRadius: BorderRadius.circular(18),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x29111827),
                  blurRadius: 8,
                  offset: Offset(0, 2),
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 18, color: PassengerPalette.accent(context)),
                const SizedBox(width: 7),
                Flexible(
                  child: Text(
                    controller.pill,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: PassengerPalette.text(context),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Tarjeta «Cerca de ti» del inicio. El usuario no puede mover este mapa: sigue
/// solo a su ubicación. Un toque abre «Fija tu destino».
class NearbyCard extends StatefulWidget {
  final NearbyDriversController controller;
  final bool active;
  final VoidCallback onOpen;
  final VoidCallback onAskLocation;
  final LatLng fallbackCenter;

  const NearbyCard({
    super.key,
    required this.controller,
    this.active = true,
    required this.onOpen,
    required this.onAskLocation,
    required this.fallbackCenter,
  });

  @override
  State<NearbyCard> createState() => _NearbyCardState();
}

class _NearbyCardState extends State<NearbyCard> {
  final _map = MapController();
  bool _ready = false;
  LatLng? _center;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_follow);
  }

  @override
  void didUpdateWidget(NearbyCard old) {
    super.didUpdateWidget(old);
    if (!identical(old.controller, widget.controller)) {
      old.controller.removeListener(_follow);
      widget.controller.addListener(_follow);
    }
  }

  void _follow() {
    final at = widget.controller.position;
    if (!_ready || at == null || at == _center) return;
    _center = at;
    _map.move(at, _map.camera.zoom);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_follow);
    _map.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return NearbyWatch(
      controller: widget.controller,
      active: widget.active,
      child: ListenableBuilder(
        listenable: widget.controller,
        builder: (context, map) {
          final status = widget.controller.status;
          return Semantics(
            button: true,
            label: 'Cerca de ti: ${widget.controller.pill}. '
                'Abrir el mapa para fijar tu destino',
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: SizedBox(
                key: const ValueKey('nearby-card'),
                height: 178,
                child: Stack(
                  children: [
                    Positioned.fill(child: map!),
                    if (status == NearbyStatus.searching)
                      const Positioned.fill(child: Center(child: _Pulse())),
                    if (status == NearbyStatus.live ||
                        status == NearbyStatus.empty)
                      const Positioned(right: 10, top: 10, child: _LiveBadge()),
                    Positioned(
                      left: 10,
                      right: 10,
                      bottom: 10,
                      child: Align(
                        alignment: Alignment.bottomLeft,
                        child: ExcludeSemantics(
                          child: NearbyPill(controller: widget.controller),
                        ),
                      ),
                    ),
                    Positioned.fill(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: status == NearbyStatus.noLocation
                            ? widget.onAskLocation
                            : widget.onOpen,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
        child: PassengerCardMap(
          controller: _map,
          center: widget.controller.position ?? widget.fallbackCenter,
          onReady: () {
            _ready = true;
            _follow();
          },
          markers: NearbyMarkersLayer(controller: widget.controller),
        ),
      ),
    );
  }
}

/// El mapa quieto de las tarjetas del inicio.
class PassengerCardMap extends StatelessWidget {
  final MapController? controller;
  final LatLng center;
  final VoidCallback? onReady;
  final Widget markers;
  const PassengerCardMap({
    super.key,
    this.controller,
    required this.center,
    this.onReady,
    required this.markers,
  });

  @override
  Widget build(BuildContext context) {
    final dark = PassengerPalette.isDark(context);
    return IgnorePointer(
      child: FlutterMap(
        mapController: controller,
        options: MapOptions(
          initialCenter: center,
          initialZoom: 14.4,
          backgroundColor: ExpressMapProvider.mapBackground(dark),
          interactionOptions:
              const InteractionOptions(flags: InteractiveFlag.none),
          onMapReady: onReady,
        ),
        children: [
          ExpressBaseTileLayer(tileBuilder: dark ? darkModeTileBuilder : null),
          markers,
        ],
      ),
    );
  }
}

class _LiveBadge extends StatefulWidget {
  const _LiveBadge();

  @override
  State<_LiveBadge> createState() => _LiveBadgeState();
}

class _LiveBadgeState extends State<_LiveBadge>
    with SingleTickerProviderStateMixin {
  late final AnimationController _blink = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 800),
    lowerBound: .25,
    value: 1,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _blink.value = 1;
    } else if (!_blink.isAnimating) {
      _blink.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _blink.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 24,
      padding: const EdgeInsets.symmetric(horizontal: 9),
      decoration: BoxDecoration(
        color: PassengerPalette.surface(context),
        borderRadius: BorderRadius.circular(12),
        boxShadow: const [
          BoxShadow(
              color: Color(0x29111827), blurRadius: 5, offset: Offset(0, 1)),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          FadeTransition(
            opacity: _blink,
            child: Container(
              width: 8,
              height: 8,
              decoration: const BoxDecoration(
                color: PassengerPalette.green,
                shape: BoxShape.circle,
              ),
            ),
          ),
          const SizedBox(width: 6),
          Text(
            'En vivo',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: PassengerPalette.text(context),
            ),
          ),
        ],
      ),
    );
  }
}

class _Pulse extends StatefulWidget {
  const _Pulse();

  @override
  State<_Pulse> createState() => _PulseState();
}

class _PulseState extends State<_Pulse> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        builder: (context, _) => Transform.scale(
          scale: .4 + 2.2 * _c.value,
          child: Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: PassengerPalette.blue
                  .withValues(alpha: .35 * .55 * (1 - _c.value)),
            ),
          ),
        ),
      );
}
