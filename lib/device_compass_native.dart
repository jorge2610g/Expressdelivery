import 'dart:async';

import 'package:flutter_compass/flutter_compass.dart';

/// Rumbo del teléfono en grados (0 = norte) para Android, desde la brújula del
/// aparato. Si no hay sensor el flujo queda vacío y el punto azul se ve sin
/// franja. Ignora cambios menores de 3° para no redibujar sin necesidad.
Stream<double> deviceCompassHeading() async* {
  final events = FlutterCompass.events;
  if (events == null) return;
  double? last;
  await for (final event in events) {
    final heading = event.heading;
    if (heading == null || !heading.isFinite) continue;
    final value = (heading % 360 + 360) % 360;
    if (last != null) {
      var diff = (value - last).abs();
      if (diff > 180) diff = 360 - diff;
      if (diff < 3) continue;
    }
    last = value;
    yield value;
  }
}
