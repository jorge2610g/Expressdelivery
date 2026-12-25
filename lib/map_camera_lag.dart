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

/// Hasta este hueco la cámara seguía en movimiento y lo que hubo fueron
/// cuadros perdidos: el umbral de salto crece con el tiempo transcurrido.
const _droppedFramesGap = Duration(milliseconds: 100);
const _displayFrameMicros = 16667;

/// Cambios entre dos cuadros seguidos que solo hace un salto programado
/// (encuadrar o centrar de golpe), no un dedo ni una animación:
/// 0,2 niveles de zoom son 12 niveles por segundo (un doble toque o un pellizco
/// rápido llegan a unos 0,17); un cuarto del lado corto son unos 6000 px/s en
/// un teléfono de 390 px; 15° de giro son 900° por segundo.
const jumpZoom = 0.2;
const jumpViewFraction = 0.25;
const jumpTurn = 15.0;

/// [frames] son los cuadros de pantalla que separan ambas cámaras.
bool isCameraJump(
  MapCameraSample from,
  MapCameraSample to,
  Size? view, {
  double frames = 1,
}) {
  if ((to.zoom - from.zoom).abs() > jumpZoom * frames) return true;
  if (_turn(from.rotation, to.rotation).abs() > jumpTurn * frames) return true;
  if (view == null || view.isEmpty) return false;
  return (_world(from, to.zoom) - _world(to, to.zoom)).distance >
      view.shortestSide * jumpViewFraction * frames;
}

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

  /// Con un salto el historial empieza de nuevo en [sample]: compensarlo
  /// enseñaría el mapa encogido o ampliado.
  void record(Duration t, MapCameraSample sample, {Size? view}) {
    var frames = 1.0;
    if (_samples.isNotEmpty && t <= _samples.last.$1) _samples.removeLast();
    if (_samples.isNotEmpty) {
      final (lastT, last) = _samples.last;
      final gap = t - lastT;
      if (gap <= _droppedFramesGap) {
        frames = math.max(1, gap.inMicroseconds / _displayFrameMicros);
      }
      // Tras un reposo no se interpola por todo el hueco.
      if (gap > _restGap) _samples.add((t - _frame, last));
    }
    if (_samples.isNotEmpty &&
        isCameraJump(_samples.last.$2, sample, view, frames: frames)) {
      _samples.clear();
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
/// [shown] a la cámara [current]. Es null si no hay nada que compensar o si la
/// diferencia es demasiado grande (compensarla enseñaría fondo vacío).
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

/// Red de seguridad: recorta [matrix] lo justo para que el mapa nativo, que
/// sobresale [margin] por cada lado de [view], cubra siempre toda la vista.
/// Recortar en vez de quitar la transformación evita un tirón en lanzamientos
/// y al alejar con dos dedos.
Matrix4 coverView(Matrix4 matrix, Size view, double margin) {
  if (view.isEmpty) return matrix;
  final m = matrix.storage;
  final turn = math.atan2(m[1], m[0]);
  final cos = math.cos(turn);
  final sin = math.sin(turn);
  final halfX = view.width / 2 + margin;
  final halfY = view.height / 2 + margin;
  // Lo que ocupa la vista en los ejes del mapa nativo girado.
  final needX = (cos.abs() * view.width + sin.abs() * view.height) / 2;
  final needY = (sin.abs() * view.width + cos.abs() * view.height) / 2;
  final scale = math.max(
    math.sqrt(m[0] * m[0] + m[1] * m[1]),
    math.max(needX / halfX, needY / halfY),
  );
  final spareX = math.max(0.0, scale * halfX - needX);
  final spareY = math.max(0.0, scale * halfY - needY);
  final x = (m[12] * cos + m[13] * sin).clamp(-spareX, spareX);
  final y = (-m[12] * sin + m[13] * cos).clamp(-spareY, spareY);
  final c = scale * cos;
  final s = scale * sin;
  return Matrix4(c, s, 0, 0, -s, c, 0, 0, 0, 0, 1, 0, x * cos - y * sin,
      x * sin + y * cos, 0, 1);
}
