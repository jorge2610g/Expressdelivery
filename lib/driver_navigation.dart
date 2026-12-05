import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import 'driver_navigation_core.dart';
import 'map_provider.dart';
import 'map_vehicle_heading.dart';

const _expressBlue = Color(0xFF0B57D0);

IconData navManeuverIcon(String type, String modifier) {
  if (type == 'arrive') return Icons.flag_rounded;
  if (type == 'roundabout' || type == 'rotary' || type == 'roundabout turn') {
    return Icons.roundabout_right_rounded;
  }
  switch (modifier) {
    case 'left':
      return Icons.turn_left_rounded;
    case 'right':
      return Icons.turn_right_rounded;
    case 'sharp left':
      return Icons.turn_sharp_left_rounded;
    case 'sharp right':
      return Icons.turn_sharp_right_rounded;
    case 'slight left':
      return Icons.turn_slight_left_rounded;
    case 'slight right':
      return Icons.turn_slight_right_rounded;
    case 'uturn':
      return Icons.u_turn_left_rounded;
    default:
      return Icons.straight_rounded;
  }
}

/// Navegación giro a giro del conductor, dentro de la app. Se abre con el botón
/// «Navegar» del viaje cuando el interruptor del panel está encendido.
class DriverNavigationPage extends StatefulWidget {
  final LatLng destination;
  final String title;
  final String? subtitle;

  /// Para cerrar sola al llegar. Si es null, solo muestra «Llegaste».
  const DriverNavigationPage({
    super.key,
    required this.destination,
    required this.title,
    this.subtitle,
  });

  @override
  State<DriverNavigationPage> createState() => _DriverNavigationPageState();
}

class _DriverNavigationPageState extends State<DriverNavigationPage> {
  final MapController _map = MapController();
  final MapVehicleHeading _heading = MapVehicleHeading();
  final FlutterTts _tts = FlutterTts();
  final Set<String> _spoken = <String>{};

  StreamSubscription<Position>? _sub;
  NavRoute? _route;
  NavProgress? _progress;
  LatLng? _me;
  double _headingDegrees = 0;
  bool _loading = true;
  bool _rerouting = false;
  bool _muted = false;
  bool _follow = true;
  bool _arrived = false;
  String? _error;
  int _offRouteHits = 0;
  DateTime _lastReroute = DateTime.fromMillisecondsSinceEpoch(0);
  int _stepFloor = 0;

  @override
  void initState() {
    super.initState();
    unawaited(WakelockPlus.enable().catchError((_) {}));
    unawaited(_start());
  }

  @override
  void dispose() {
    _sub?.cancel();
    unawaited(_tts.stop());
    unawaited(WakelockPlus.disable().catchError((_) {}));
    super.dispose();
  }

  Future<void> _start() async {
    try {
      try {
        await _tts.setLanguage('es');
        await _tts.setSpeechRate(0.5);
      } catch (_) {}
      final permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        await Geolocator.requestPermission();
      }
      final first = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
      ).timeout(const Duration(seconds: 12));
      _me = LatLng(first.latitude, first.longitude);
      final ok = await _loadRoute(_me!);
      if (!ok) return;
      _sub = Geolocator.getPositionStream(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 5,
        ),
      ).listen(_onPosition, onError: (_) {});
      _onPosition(first);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'No pudimos obtener tu ubicación. Activa el GPS e inténtalo de nuevo.';
      });
    }
  }

  Future<bool> _loadRoute(LatLng from) async {
    final json = await ExpressMapProvider.navigationRouteJson(
      from: from,
      to: widget.destination,
    );
    final route = json == null ? null : NavRoute.fromMapbox(json);
    if (!mounted) return false;
    if (route == null) {
      setState(() {
        _loading = false;
        _rerouting = false;
        _error = 'La navegación no está disponible ahora. Usa Waze o inténtalo en un momento.';
      });
      return false;
    }
    _spoken.clear();
    _stepFloor = 0;
    setState(() {
      _route = route;
      _loading = false;
      _rerouting = false;
      _error = null;
    });
    return true;
  }

  void _onPosition(Position p) {
    final route = _route;
    if (route == null || !mounted) return;
    final point = LatLng(p.latitude, p.longitude);
    _headingDegrees = _heading.update(
      point,
      reportedDegrees: kIsWeb ? null : p.heading,
      speedMps: kIsWeb ? null : p.speed,
    );
    final progress = navProgress(route, point, fromStep: _stepFloor);
    if (progress == null) return;
    // Un paso ya superado no se vuelve a usar (evita saltos atrás en cruces).
    if (progress.offRouteMeters < 40) _stepFloor = progress.stepIndex;

    final voice = _muted || progress.offRouteMeters >= 40
        ? null
        : nextVoice(route, progress, _spoken);
    if (voice != null) unawaited(_tts.speak(voice).catchError((_) {}));

    if (progress.offRouteMeters >= 40) {
      _offRouteHits++;
    } else {
      _offRouteHits = 0;
    }
    final arrived = progress.arrived;
    setState(() {
      _me = point;
      _progress = progress;
      if (arrived && !_arrived) {
        _arrived = true;
        if (!_muted) unawaited(_tts.speak('Llegaste a tu destino').catchError((_) {}));
      }
    });
    if (_follow) {
      _map.move(point, 17.2);
    }
    if (_offRouteHits >= 3 &&
        !_rerouting &&
        !_arrived &&
        DateTime.now().difference(_lastReroute) > const Duration(seconds: 10)) {
      _lastReroute = DateTime.now();
      _offRouteHits = 0;
      setState(() => _rerouting = true);
      if (!_muted) unawaited(_tts.speak('Recalculando ruta').catchError((_) {}));
      unawaited(_loadRoute(point));
    }
  }

  void _toggleMute() {
    setState(() => _muted = !_muted);
    if (_muted) unawaited(_tts.stop());
  }

  void _recenter() {
    setState(() => _follow = true);
    final me = _me;
    if (me != null) _map.move(me, 17.2);
  }

  @override
  Widget build(BuildContext context) {
    final route = _route;
    final progress = _progress;
    final me = _me;
    final topInset = MediaQuery.paddingOf(context).top;
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    return Scaffold(
      body: Stack(
        children: [
          FlutterMap(
            mapController: _map,
            options: MapOptions(
              initialCenter: me ?? widget.destination,
              initialZoom: 17.2,
              onPositionChanged: (camera, hasGesture) {
                if (hasGesture && _follow && mounted) {
                  setState(() => _follow = false);
                }
              },
            ),
            children: [
              const ExpressBaseTileLayer(),
              const ExpressMapAttribution(),
              if (route != null)
                PolylineLayer(
                  polylines: [
                    Polyline(
                      points: route.points,
                      strokeWidth: 12,
                      color: Colors.white,
                    ),
                    Polyline(
                      points: route.points,
                      strokeWidth: 8,
                      color: _expressBlue,
                    ),
                  ],
                ),
              MarkerLayer(
                markers: [
                  Marker(
                    point: widget.destination,
                    width: 44,
                    height: 44,
                    child: const _DestinationPin(),
                  ),
                  if (me != null)
                    Marker(
                      point: me,
                      width: 56,
                      height: 56,
                      child: _NavArrow(degrees: _headingDegrees),
                    ),
                ],
              ),
            ],
          ),
          if (_loading)
            const Center(child: CircularProgressIndicator(color: _expressBlue)),
          if (_error != null) _ErrorCard(message: _error!, top: topInset + 16),
          if (route != null && progress != null)
            Positioned(
              left: 10,
              right: 10,
              top: topInset + 8,
              child: _arrived
                  ? const _Banner(
                      icon: Icons.flag_rounded,
                      title: 'Llegaste',
                      detail: 'Estás en el destino',
                      color: Color(0xFF12805C),
                    )
                  : _Banner(
                      icon: () {
                        final m = navBannerManeuver(route, progress.stepIndex);
                        return navManeuverIcon(m.type, m.modifier);
                      }(),
                      title: navBannerTitle(route, progress.stepIndex),
                      detail: navFormatDistance(progress.metersToManeuver),
                      color: Colors.black,
                    ),
            ),
          if (_rerouting)
            Positioned(
              left: 24,
              right: 24,
              top: topInset + 96,
              child: const _Toast('Recalculando ruta…'),
            ),
          Positioned(
            right: 12,
            bottom: 112 + bottomInset,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _RoundButton(
                  icon: _muted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
                  onTap: _toggleMute,
                  tooltip: _muted ? 'Activar voz' : 'Silenciar voz',
                ),
                const SizedBox(height: 10),
                if (!_follow)
                  _RoundButton(
                    icon: Icons.my_location_rounded,
                    onTap: _recenter,
                    tooltip: 'Centrar',
                  ),
              ],
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Container(
              padding: EdgeInsets.fromLTRB(16, 12, 16, 12 + bottomInset),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
                boxShadow: const [BoxShadow(blurRadius: 14, color: Colors.black26)],
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          widget.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          progress == null
                              ? (widget.subtitle ?? 'Calculando…')
                              : '${(progress.secondsRemaining / 60).ceil().clamp(1, 999)} min '
                                  '(${navFormatDistance(progress.metersRemaining)})',
                          style: const TextStyle(fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFFD62839),
                      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
                    ),
                    onPressed: () => Navigator.of(context).maybePop(),
                    child: const Text('Salir', style: TextStyle(fontWeight: FontWeight.w800)),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Banner extends StatelessWidget {
  final IconData icon;
  final String title;
  final String detail;
  final Color color;

  const _Banner({
    required this.icon,
    required this.title,
    required this.detail,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color,
      elevation: 6,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Icon(icon, color: Colors.white, size: 44),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    detail,
                    style: const TextStyle(color: Colors.white, fontSize: 16),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Toast extends StatelessWidget {
  final String text;
  const _Toast(this.text);

  @override
  Widget build(BuildContext context) => Material(
        color: const Color(0xFFB45309),
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Text(
            text,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
          ),
        ),
      );
}

class _ErrorCard extends StatelessWidget {
  final String message;
  final double top;
  const _ErrorCard({required this.message, required this.top});

  @override
  Widget build(BuildContext context) => Positioned(
        left: 16,
        right: 16,
        top: top,
        child: Material(
          color: Colors.black,
          borderRadius: BorderRadius.circular(14),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Text(
              message,
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
            ),
          ),
        ),
      );
}

class _RoundButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  final String tooltip;
  const _RoundButton({required this.icon, required this.onTap, required this.tooltip});

  @override
  Widget build(BuildContext context) => Material(
        color: Theme.of(context).colorScheme.surface,
        elevation: 4,
        shape: const CircleBorder(),
        child: IconButton(
          tooltip: tooltip,
          icon: Icon(icon, color: _expressBlue),
          onPressed: onTap,
        ),
      );
}

class _DestinationPin extends StatelessWidget {
  const _DestinationPin();

  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(
          color: _expressBlue,
          borderRadius: BorderRadius.circular(13),
          border: Border.all(color: Colors.white, width: 3),
          boxShadow: const [BoxShadow(blurRadius: 6, color: Colors.black38)],
        ),
        child: const Icon(Icons.flag_rounded, color: Colors.white, size: 24),
      );
}

class _NavArrow extends StatelessWidget {
  final double degrees;
  const _NavArrow({required this.degrees});

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: Center(
          child: AnimatedRotation(
            turns: degrees / 360,
            duration: const Duration(milliseconds: 250),
            child: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: _expressBlue,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 3),
                boxShadow: const [BoxShadow(blurRadius: 6, color: Colors.black45)],
              ),
              child: const Icon(Icons.navigation_rounded, color: Colors.white, size: 24),
            ),
          ),
        ),
      );
}
