/// El mapa nativo de Mapbox muestra la cámara de hace unos milisegundos
/// respecto a lo que dibuja flutter_map (rutas y marcadores). Aquí se guarda
/// el historial de cámaras y se calcula la transformación que lleva el mapa
/// nativo de la cámara que muestra a la actual.
library;

import 'dart:math' as math;

import 'package:flutter/widgets.dart' show Matrix4, Offset, Size;

/// Retraso medido del mapa nativo en Android.
const nativeBasemapLag = Duration(milliseconds: 50);

/// Más de un cuadro sin cambios: la cámara estuvo quieta.
const _restGap = Duration(milliseconds: 20);
const _frame = Duration(milliseconds: 16);

/// Cámara de flutter_map en un instante.
class MapCameraSample {
  const MapCameraSample({
    required this.latitude,
    required this.longitude,
    required this.zoom,
    this.rotation = 0,
  });

  final double latitude;
  final double longitude;
  final double zoom;

  /// Grados, como `MapCamera.rotation`.
  final double rotation;
}

/// Giro más corto de [from] a [to], en grados.
double _turn(double from, double to) => (to - from + 180) % 360 - 180;

/// Cámaras recientes, con la marca de tiempo (vsync) de cada una.
class MapCameraHistory {
  final List<(Duration, MapCameraSample)> _samples = [];

  bool get isEmpty => _samples.isEmpty;

  void clear() => _samples.clear();

  void record(Duration t, MapCameraSample sample) {
    if (_samples.isNotEmpty) {
      final (lastT, last) = _samples.last;
      if (t <= lastT) {
        _samples.removeLast();
      } else if (t - lastT > _restGap) {
        // Tras un reposo no se interpola por todo el hueco.
        _samples.add((t - _frame, last));
      }
    }
    _samples.add((t, sample));
    // Basta con una muestra anterior al instante que aún se puede pedir.
    while (_samples.length > 1 && _samples[1].$1 <= t - nativeBasemapLag) {
      _samples.removeAt(0);
    }
  }

  /// Cámara que muestra el mapa nativo en el cuadro [t].
  MapCameraSample? shownAt(Duration t) {
    if (_samples.isEmpty) return null;
    final target = t - nativeBasemapLag;
    if (target <= _samples.first.$1) return _samples.first.$2;
    for (var i = 1; i < _samples.length; i++) {
      final (bt, b) = _samples[i];
      if (target > bt) continue;
      final (at, a) = _samples[i - 1];
      final f = (target - at).inMicroseconds / (bt - at).inMicroseconds;
      double mix(double x, double y) => x + (y - x) * f;
      return MapCameraSample(
        latitude: mix(a.latitude, b.latitude),
        longitude: mix(a.longitude, b.longitude),
        zoom: mix(a.zoom, b.zoom),
        rotation: a.rotation + _turn(a.rotation, b.rotation) * f,
      );
    }
    return _samples.last.$2;
  }

  /// El mapa nativo ya alcanzó a la última cámara.
  bool settled(Duration t) =>
      _samples.isEmpty || t - _samples.last.$1 >= nativeBasemapLag;
}

/// Mercator con teselas de 256 px, como flutter_map.
Offset _world(MapCameraSample camera, double zoom) {
  final size = 256 * math.pow(2, zoom).toDouble();
  final sin = math.sin(
    camera.latitude.clamp(-85.05112878, 85.05112878) * math.pi / 180,
  );
  return Offset(
    size * (camera.longitude + 180) / 360,
    size * (0.5 - math.log((1 + sin) / (1 - sin)) / (4 * math.pi)),
  );
}

/// Transformación, respecto al centro de la vista, que lleva lo dibujado con
/// [shown] a la cámara [current]. Es null si no hay nada que compensar o si es
/// un salto programado (compensarlo enseñaría fondo vacío).
Matrix4? lagCompensation(
  MapCameraSample shown,
  MapCameraSample current,
  Size view,
) {
  final turn = _turn(shown.rotation, current.rotation);
  if (shown.latitude == current.latitude &&
      shown.longitude == current.longitude &&
      shown.zoom == current.zoom &&
      turn == 0) {
    return null;
  }
  if ((current.zoom - shown.zoom).abs() > 1) return null;
  final delta = _world(shown, current.zoom) - _world(current, current.zoom);
  if (delta.distance > view.shortestSide) return null;
  final rot = current.rotation * math.pi / 180;
  final tx = delta.dx * math.cos(rot) - delta.dy * math.sin(rot);
  final ty = delta.dx * math.sin(rot) + delta.dy * math.cos(rot);
  final scale = math.pow(2, current.zoom - shown.zoom).toDouble();
  final c = scale * math.cos(turn * math.pi / 180);
  final s = scale * math.sin(turn * math.pi / 180);
  // Por columnas: giro y escala, y después la traslación.
  return Matrix4(c, s, 0, 0, -s, c, 0, 0, 0, 0, 1, 0, tx, ty, 0, 1);
}
