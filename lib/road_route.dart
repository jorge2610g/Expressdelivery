import 'dart:async';
import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

/// Ruta por calles de un mapa de pasajero. Si falla o vuelve vacía, se pide
/// sola otra vez con espera creciente; mientras no llega no hay nada que
/// dibujar (nunca una recta).
class RoadRoute {
  RoadRoute({required this.load, required this.onChanged});

  final Future<List<LatLng>> Function(LatLng from, LatLng to) load;

  /// Llegó una ruta nueva.
  final void Function() onChanged;

  static const retryDelays = [
    Duration(seconds: 5),
    Duration(seconds: 15),
    Duration(seconds: 45),
    Duration(seconds: 60),
  ];

  List<LatLng> _points = const [];
  String? _pointsStage;
  ({String stage, LatLng from, LatLng to})? _wanted;
  LatLng? _askedFrom;
  Timer? _retry;
  int _failures = 0;
  bool _loading = false;
  bool _disposed = false;

  /// La última ruta buena de esa etapa, o vacío.
  List<LatLng> pointsFor(String stage) =>
      _pointsStage == stage ? _points : const [];

  /// Se puede llamar en cada dibujo: solo pide al cambiar de etapa o al
  /// alejarse más de 80 m del último punto de partida pedido.
  void request(String stage, LatLng from, LatLng to) {
    if (_disposed) return;
    final changed = _wanted?.stage != stage;
    _wanted = (stage: stage, from: from, to: to);
    if (changed) {
      _stopRetry();
      _failures = 0;
    }
    if (_loading || _retry != null) return;
    if (!changed &&
        _askedFrom != null &&
        const Distance().as(LengthUnit.Meter, _askedFrom!, from) < 80) {
      return;
    }
    unawaited(_load());
  }

  /// Ya no hay ruta que mostrar.
  void cancel() {
    _stopRetry();
    _wanted = null;
    _askedFrom = null;
  }

  void dispose() {
    _disposed = true;
    cancel();
  }

  void _stopRetry() {
    _retry?.cancel();
    _retry = null;
  }

  Future<void> _load() async {
    final asked = _wanted!;
    _loading = true;
    _askedFrom = asked.from;
    var points = const <LatLng>[];
    try {
      await null; // Nunca avisar en medio de un dibujo.
      points = await load(asked.from, asked.to);
    } catch (_) {}
    _loading = false;
    if (_disposed || _wanted == null) return;
    // Cambió la etapa mientras cargaba: se pide la nueva.
    if (_wanted!.stage != asked.stage) return _load();
    if (points.length < 2) {
      final wait =
          retryDelays[math.min(_failures++, retryDelays.length - 1)];
      _retry = Timer(wait, () {
        _retry = null;
        unawaited(_load());
      });
      return;
    }
    _failures = 0;
    _points = points;
    _pointsStage = asked.stage;
    onChanged();
  }
}
