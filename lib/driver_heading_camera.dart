import 'dart:math' as math;
import 'package:latlong2/latlong.dart';

import 'map_vehicle_heading.dart';

/// Lógica pura de la cámara «rumbo arriba» del conductor (como Waze o Google
/// Maps). El rumbo sale del GPS (`MapVehicleHeading`), nunca de la brújula.
///
/// En flutter_map la rotación del mapa es `-rumbo`: con rumbo 90° (este) el
/// mapa gira -90° y el este queda hacia arriba.
class DriverHeadingCamera {
  const DriverHeadingCamera._();

  /// Zoom de manejo durante un viaje o pedido activo.
  static const double drivingZoom = 16.5;

  /// Tiempo sin tocar el mapa para que la cámara vuelva a seguir al vehículo.
  static const Duration resumeAfter = Duration(seconds: 10);

  /// Fracción de la altura visible donde queda el vehículo (de arriba abajo).
  static const double vehicleFraction = .68;

  /// Por debajo de 5 km/h el rumbo del GPS no es fiable: no se gira solo.
  static const double minTurnSpeedMps = 5 / 3.6;

  /// Grados normalizados a 0..360.
  static double normalize(double degrees) => ((degrees % 360) + 360) % 360;

  /// ¿Va lento o parado? Sin velocidad conocida (web) no se considera lento.
  static bool isSlow(double? speedMps) =>
      speedMps != null && speedMps.isFinite && speedMps < minTurnSpeedMps;

  /// Rotación objetivo del mapa (sin acumular vueltas): `-rumbo` en 0..360.
  static double targetRotation(double courseDegrees) =>
      normalize(-courseDegrees);

  /// Siguiente rotación del mapa. Gira por el camino más corto (359° -> 1° no
  /// da la vuelta larga). Sin rumbo del GPS, o parado/lento, conserva la
  /// rotación actual.
  static double nextRotation({
    required double currentRotation,
    required double courseDegrees,
    required bool hasCourse,
    double? speedMps,
  }) {
    if (!hasCourse || isSlow(speedMps)) return currentRotation;
    return MapVehicleHeading.shortestTurn(
      currentRotation,
      targetRotation(courseDegrees),
    );
  }

  /// ¿Se sigue al conductor? No mientras el dedo movió el mapa hace menos de
  /// [resumeAfter].
  static bool shouldFollow({
    required DateTime? userMovedAt,
    required DateTime now,
    Duration resume = resumeAfter,
  }) => userMovedAt == null || now.difference(userMovedAt) >= resume;

  /// Coordenada Y en pantalla donde queda el vehículo: [fraction] de la altura
  /// visible (entre la cabecera y la tarjeta inferior).
  static double vehicleScreenY({
    required double viewportHeight,
    required double topInset,
    required double bottomOccludedHeight,
    double fraction = vehicleFraction,
  }) {
    final top = topInset.clamp(0.0, viewportHeight).toDouble();
    final bottom = (viewportHeight - bottomOccludedHeight)
        .clamp(top, viewportHeight)
        .toDouble();
    return top + (bottom - top) * fraction;
  }

  /// Metros por píxel (teselas de 256 px) a una latitud y un zoom.
  static double metersPerPixel(double latitude, double zoom) =>
      156543.03392 * math.cos(latitude * math.pi / 180) / math.pow(2, zoom);

  /// Centro del mapa para que el vehículo quede en `vehicleY` de la pantalla
  /// con el rumbo hacia arriba. El centro se corre hacia adelante (en la
  /// dirección del rumbo) tantos píxeles como el vehículo está bajo el centro.
  static LatLng forwardCenter({
    required LatLng vehicle,
    required double courseDegrees,
    required double viewportHeight,
    required double vehicleY,
    required double zoom,
  }) {
    final px = vehicleY - viewportHeight / 2;
    final meters = px * metersPerPixel(vehicle.latitude, zoom);
    if (meters.abs() < .5) return vehicle;
    return const Distance().offset(
      vehicle,
      meters.abs(),
      meters >= 0 ? normalize(courseDegrees) : normalize(courseDegrees + 180),
    );
  }
}
