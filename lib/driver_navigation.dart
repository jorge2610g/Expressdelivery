import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:flutter_map/flutter_map.dart' show Marker;
import 'package:latlong2/latlong.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import 'driver_navigation_core.dart';
import 'map_provider.dart';
import 'map_vehicle_heading.dart';

import 'design/express_tokens.dart';
const _expressBlue = ExpressColors.blue;

typedef NavRoutesFetcher = Future<List<Map<String, dynamic>>?> Function(
    LatLng from, LatLng to);

/// Estado de la navegación giro a giro del conductor. Vive dentro del mapa del
/// conductor: no abre otra pantalla ni crea otro mapa.
class DriverNavController extends ChangeNotifier {
  DriverNavController({
    NavRoutesFetcher? fetch,
    Future<void> Function(String text)? speak,
    Future<void> Function()? stopSpeaking,
    DateTime Function()? now,
    bool keepAwake = true,
  })  : _fetch = fetch ?? _defaultFetch,
        _speak = speak ?? _defaultSpeak,
        _stopSpeaking = stopSpeaking ?? _defaultStop,
        _now = now ?? DateTime.now,
        _keepAwake = keepAwake;

  static Future<List<Map<String, dynamic>>?> _defaultFetch(
          LatLng from, LatLng to) =>
      ExpressMapProvider.navigationRoutesJson(from: from, to: to);

  static FlutterTts? _tts;
  static Future<void>? _ttsReady;

  // La voz se configura una sola vez (antes se reconfiguraba en cada aviso y
  // cada aviso esperaba ese trámite). En la web la velocidad 0.5 es la mitad
  // de la normal: por eso sonaba muy lenta.
  static Future<FlutterTts> _prepareTts() async {
    final tts = _tts ??= FlutterTts();
    _ttsReady ??= () async {
      await tts.setLanguage('es');
      await tts.setSpeechRate(kIsWeb ? 1.05 : 0.55);
      await tts.setPitch(1.0);
      await tts.setVolume(1.0);
      if (!kIsWeb) {
        // La voz de ruta baja la música/Bluetooth mientras habla y se la
        // devuelve al terminar; no la corta ni la deja apagada.
        if (defaultTargetPlatform == TargetPlatform.android) {
          await tts.setAudioAttributesForNavigation();
        } else if (defaultTargetPlatform == TargetPlatform.iOS) {
          await tts.setIosAudioCategory(
            IosTextToSpeechAudioCategory.playback,
            [
              IosTextToSpeechAudioCategoryOptions.duckOthers,
              IosTextToSpeechAudioCategoryOptions.interruptSpokenAudioAndMixWithOthers,
              IosTextToSpeechAudioCategoryOptions.allowBluetooth,
              IosTextToSpeechAudioCategoryOptions.allowBluetoothA2DP,
            ],
            IosTextToSpeechAudioMode.voicePrompt,
          );
        }
      }
    }();
    await _ttsReady;
    return tts;
  }

  static Future<void> _defaultSpeak(String text) async {
    try {
      final tts = await _prepareTts();
      // Un aviso nuevo corta el anterior: nada queda en cola y suena tarde.
      await tts.stop();
      await tts.speak(text, focus: !kIsWeb);
    } catch (_) {}
  }

  static Future<void> _defaultStop() async {
    try {
      await _tts?.stop();
    } catch (_) {}
  }

  final NavRoutesFetcher _fetch;
  final Future<void> Function(String text) _speak;
  final Future<void> Function() _stopSpeaking;
  final DateTime Function() _now;
  final bool _keepAwake;

  bool active = false;
  bool loading = false;
  bool rerouting = false;
  bool muted = false;
  bool overview = false;
  bool arrived = false;
  NavRoute? route;
  List<LatLng> altRoute = const <LatLng>[];
  NavProgress? progress;
  LatLng? destination;

  /// Identifica el viaje y el destino al que se navega (para reiniciar al
  /// cambiar de tramo: recoger → llevar).
  String? targetKey;

  final Set<String> _spoken = <String>{};
  DateTime _lastReroute = DateTime.fromMillisecondsSinceEpoch(0);
  int _offRouteHits = 0;
  int _stepFloor = 0;
  int _generation = 0;

  String? get summary {
    final p = progress;
    if (p == null) return null;
    final minutes = (p.secondsRemaining / 60).ceil().clamp(1, 999);
    return '$minutes min (${navFormatDistance(p.metersRemaining)})';
  }

  /// Pide la ruta y activa la navegación. Devuelve false si Mapbox no la dio.
  Future<bool> start(LatLng from, LatLng to, {String? key}) async {
    final generation = ++_generation;
    loading = true;
    notifyListeners();
    final ok = await _load(from, to);
    if (generation != _generation) return false;
    loading = false;
    if (!ok) {
      active = false;
      notifyListeners();
      return false;
    }
    active = true;
    arrived = false;
    overview = false;
    destination = to;
    targetKey = key;
    if (_keepAwake) unawaited(WakelockPlus.enable().catchError((_) {}));
    if (!muted && identical(_speak, _defaultSpeak)) {
      unawaited(_prepareTts().then<void>((_) {}).catchError((_) {}));
    }
    notifyListeners();
    onPosition(from);
    return true;
  }

  Future<bool> _load(LatLng from, LatLng to) async {
    final routes = await _fetch(from, to);
    if (routes == null || routes.isEmpty) return false;
    final main = NavRoute.fromMapbox(routes.first);
    if (main == null) return false;
    route = main;
    altRoute = routes.length > 1
        ? (NavRoute.fromMapbox(routes[1])?.points ?? const <LatLng>[])
        : const <LatLng>[];
    progress = null;
    _spoken.clear();
    _stepFloor = 0;
    _offRouteHits = 0;
    return true;
  }

  void stop() {
    _generation++;
    if (!active && route == null) return;
    active = false;
    loading = false;
    rerouting = false;
    overview = false;
    arrived = false;
    route = null;
    altRoute = const <LatLng>[];
    progress = null;
    destination = null;
    targetKey = null;
    unawaited(_stopSpeaking());
    if (_keepAwake) unawaited(WakelockPlus.disable().catchError((_) {}));
    notifyListeners();
  }

  /// Llega cada posición nueva del conductor.
  void onPosition(LatLng point) {
    final r = route;
    if (!active || r == null) return;
    final p = navProgress(r, point, fromStep: _stepFloor);
    if (p == null) return;
    if (p.offRouteMeters < 40) _stepFloor = p.stepIndex;
    progress = p;

    final off = p.offRouteMeters >= 40;
    if (!muted && !off) {
      final text = nextVoice(r, p, _spoken);
      if (text != null) unawaited(_speak(text));
    }
    _offRouteHits = off ? _offRouteHits + 1 : 0;

    if (p.arrived && !arrived) {
      arrived = true;
      if (!muted) unawaited(_speak('Llegaste a tu destino'));
    }

    if (_offRouteHits >= 3 &&
        !rerouting &&
        !arrived &&
        destination != null &&
        _now().difference(_lastReroute) > const Duration(seconds: 10)) {
      _lastReroute = _now();
      _offRouteHits = 0;
      unawaited(_reroute(point));
    }
    notifyListeners();
  }

  Future<void> _reroute(LatLng from) async {
    final to = destination;
    if (to == null) return;
    final generation = _generation;
    rerouting = true;
    notifyListeners();
    if (!muted) unawaited(_speak('Recalculando ruta'));
    final ok = await _load(from, to);
    if (generation != _generation) return;
    rerouting = false;
    if (ok) onPosition(from);
    notifyListeners();
  }

  void toggleOverview() => setOverview(!overview);

  void setOverview(bool value) {
    if (overview == value) return;
    // La vista de toda la ruta se queda hasta que el conductor la vuelva a tocar.
    overview = value;
    notifyListeners();
  }

  void toggleMute() {
    muted = !muted;
    if (muted) unawaited(_stopSpeaking());
    notifyListeners();
  }

  @override
  void dispose() {
    if (active && _keepAwake) unawaited(WakelockPlus.disable().catchError((_) {}));
    super.dispose();
  }
}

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

/// Franja de giro, aviso de recálculo y error, encima del mapa del conductor.
class DriverNavOverlay extends StatelessWidget {
  final DriverNavController controller;
  const DriverNavOverlay({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final route = controller.route;
        final progress = controller.progress;
        if (!controller.active || route == null || progress == null) {
          return const SizedBox.shrink();
        }
        final arrived = controller.arrived;
        final maneuver = navBannerManeuver(route, progress.stepIndex);
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Material(
              color: arrived ? ExpressColors.text : Colors.black,
              elevation: 6,
              borderRadius: BorderRadius.circular(14),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                child: Row(
                  children: [
                    Icon(
                      arrived
                          ? Icons.flag_rounded
                          : navManeuverIcon(maneuver.type, maneuver.modifier),
                      color: Colors.white,
                      size: 44,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            arrived ? 'Llegaste' : navBannerTitle(route, progress.stepIndex),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 22,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            arrived
                                ? 'Estás en el destino'
                                : navFormatDistance(progress.metersToManeuver),
                            style: const TextStyle(color: Colors.white, fontSize: 16),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (controller.rerouting) ...[
              const SizedBox(height: 8),
              Material(
                color: ExpressColors.text,
                borderRadius: BorderRadius.circular(10),
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  child: Text(
                    'Recalculando ruta…',
                    style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

/// «Navegar» flotante, translúcido, sobre la tarjeta del viaje.
class DriverNavFloatingButton extends StatelessWidget {
  final VoidCallback onTap;
  final bool busy;
  const DriverNavFloatingButton({super.key, required this.onTap, this.busy = false});

  @override
  Widget build(BuildContext context) => Material(
        color: _expressBlue.withValues(alpha: .84),
        elevation: 4,
        shape: const StadiumBorder(side: BorderSide(color: Colors.white70, width: 1.5)),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: busy ? null : onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (busy)
                  const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                else
                  const Icon(Icons.near_me_rounded, color: Colors.white, size: 18),
                const SizedBox(width: 8),
                const Text(
                  'Navegar',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
}

/// Flecha azul del conductor mientras navega: gira hacia donde avanza.
/// Gira siempre por el camino más corto (nunca da la vuelta larga al pasar de 359° a 1°).
Marker driverNavArrowMarker({required LatLng point, required double degrees}) {
  return Marker(
    point: point,
    width: 56,
    height: 56,
    child: IgnorePointer(child: Center(child: DriverNavArrow(degrees: degrees))),
  );
}

class DriverNavArrow extends StatefulWidget {
  const DriverNavArrow({super.key, required this.degrees});

  final double degrees;

  @override
  State<DriverNavArrow> createState() => _DriverNavArrowState();
}

class _DriverNavArrowState extends State<DriverNavArrow> {
  late double _unwrapped = widget.degrees;

  @override
  void didUpdateWidget(DriverNavArrow old) {
    super.didUpdateWidget(old);
    _unwrapped = MapVehicleHeading.shortestTurn(_unwrapped, widget.degrees);
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedRotation(
      turns: _unwrapped / 360,
      duration: const Duration(milliseconds: 250),
      child: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: ExpressColors.blue,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 3),
          boxShadow: const [BoxShadow(blurRadius: 6, color: Colors.black45)],
        ),
        child: const Icon(Icons.navigation_rounded, color: Colors.white, size: 24),
      ),
    );
  }
}
