/// Movimiento de la cámara del pasajero: un solo deslizamiento suave por
/// acción, encuadres agrupados y la ruta que se conserva si no cambió.
library;

import 'dart:async';
import 'dart:ui' show Offset;

import 'package:flutter/animation.dart' show Curves;
import 'package:flutter/scheduler.dart';
import 'package:flutter_map/flutter_map.dart' show MapCamera;
import 'package:latlong2/latlong.dart';

typedef MapCameraPose = ({LatLng center, double zoom});

/// Duración del deslizamiento. Con curva senoidal, un cambio de 2 niveles de
/// zoom avanza como mucho 0,14 niveles por cuadro a 60 Hz: por debajo de lo
/// que map_camera_lag.dart considera un salto, así que se compensa.
const mapGlideDuration = Duration(milliseconds: 420);

/// Un cambio de zoom de casi 3 niveles o más tarda algo más (hasta
/// [mapGlideMaxDuration]) para no avanzar más de 0,2 niveles por cuadro.
const mapGlideMillisPerZoom = 150;
const mapGlideMaxDuration = Duration(milliseconds: 750);

Duration mapGlideDurationFor(double zoomChange) => Duration(
  milliseconds: (zoomChange.abs() * mapGlideMillisPerZoom).round().clamp(
    mapGlideDuration.inMilliseconds,
    mapGlideMaxDuration.inMilliseconds,
  ),
);

/// Menos de esto (píxeles lógicos y niveles de zoom) es la misma cámara.
const mapGlideSamePixels = 6.0;
const mapGlideSameZoom = 0.02;

/// Centro que deja [point] desplazado [offset] del centro de la vista, igual
/// que `MapController.move` con `offset`.
LatLng mapCenterWithOffset(
  MapCamera camera,
  LatLng point,
  double zoom,
  Offset offset,
) {
  if (offset == Offset.zero) return point;
  final projected = camera.projectAtZoom(point, zoom);
  return camera.unprojectAtZoom(
    camera.rotatePoint(projected, projected - offset),
    zoom,
  );
}

/// Desliza la cámara hasta un destino. Un destino nuevo a mitad de camino se
/// toma desde la posición actual, sin salto.
class MapCameraGlide {
  MapCameraGlide({
    required TickerProvider vsync,
    required MapCamera Function() camera,
    required void Function(LatLng center, double zoom) move,
  }) : _camera = camera,
       _move = move {
    _ticker = vsync.createTicker(_tick);
  }

  final MapCamera Function() _camera;
  final void Function(LatLng center, double zoom) _move;
  late final Ticker _ticker;
  MapCameraPose? _from;
  MapCameraPose? _target;
  bool _redirected = false;
  Duration _duration = mapGlideDuration;

  /// Movimientos pedidos que de verdad movieron la cámara.
  int movements = 0;

  MapCameraPose? get target => _target;
  bool get isMoving => _target != null;

  /// [tolerance] son los píxeles por debajo de los cuales no se mueve nada.
  void moveTo(
    LatLng center,
    double zoom, {
    bool animate = true,
    double tolerance = mapGlideSamePixels,
  }) {
    final camera = _camera();
    final aim = _target ?? (center: camera.center, zoom: camera.zoom);
    final pixels =
        (camera.projectAtZoom(center, zoom) -
                camera.projectAtZoom(aim.center, zoom))
            .distance;
    if (pixels < tolerance && (zoom - aim.zoom).abs() < mapGlideSameZoom) {
      return;
    }
    movements++;
    final redirected = isMoving;
    cancel();
    if (!animate) {
      _move(center, zoom);
      return;
    }
    _redirected = redirected;
    _duration = mapGlideDurationFor(zoom - camera.zoom);
    _from = (center: camera.center, zoom: camera.zoom);
    _target = (center: center, zoom: zoom);
    unawaited(_ticker.start().orCancel.catchError((Object _) {}));
  }

  void _tick(Duration elapsed) {
    final from = _from;
    final to = _target;
    if (from == null || to == null) return;
    final t =
        (elapsed.inMicroseconds / _duration.inMicroseconds).clamp(
          0.0,
          1.0,
        );
    // Si ya venía moviéndose no se frena para volver a arrancar.
    final k = (_redirected ? Curves.easeOutSine : Curves.easeInOutSine)
        .transform(t);
    if (t >= 1) cancel();
    double mix(double a, double b) => a + (b - a) * k;
    _move(
      t >= 1
          ? to.center
          : LatLng(
              mix(from.center.latitude, to.center.latitude),
              mix(from.center.longitude, to.center.longitude),
            ),
      t >= 1 ? to.zoom : mix(from.zoom, to.zoom),
    );
  }

  /// La cámara se queda donde está (el dedo manda).
  void cancel() {
    if (_ticker.isActive) _ticker.stop();
    _from = null;
    _target = null;
  }

  void dispose() {
    cancel();
    _ticker.dispose();
  }
}

/// Une los pedidos de encuadre de la ruta que llegan seguidos (ruta, panel y
/// tarifa) en uno solo.
class RouteFitScheduler {
  RouteFitScheduler({required this.waiting, required this.apply});

  /// La tarifa aún no llega: la tarjeta todavía va a cambiar de alto.
  final bool Function() waiting;
  final void Function() apply;

  static const debounce = Duration(milliseconds: 90);

  /// Tope de espera por la tarifa antes de encuadrar con lo que haya.
  static const maxWait = Duration(milliseconds: 900);

  Timer? _timer;

  void request() {
    _timer?.cancel();
    _timer = Timer(debounce, () {
      if (waiting()) {
        _timer = Timer(maxWait, apply);
      } else {
        apply();
      }
    });
  }

  void cancel() => _timer?.cancel();
}

/// Extremos a menos de esto son el mismo viaje: la ruta dibujada sirve.
const sameRouteMeters = 15.0;

bool sameRouteEnds(
  ({LatLng from, LatLng to})? drawn,
  LatLng from,
  LatLng to,
) {
  if (drawn == null) return false;
  const distance = Distance();
  return distance.as(LengthUnit.Meter, drawn.from, from) < sameRouteMeters &&
      distance.as(LengthUnit.Meter, drawn.to, to) < sameRouteMeters;
}
