import 'dart:io';

import 'package:expressdelivery/map_camera_glide.dart';
import 'package:expressdelivery/map_camera_lag.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

const _view = Size(390, 780);
const _start = LatLng(-20.2208, -70.1431);
const _route = LatLng(-20.2260, -70.1500);
const _other = LatLng(-20.2400, -70.1350);

class _Map {
  MapCamera camera = MapCamera(
    crs: const Epsg3857(),
    center: _start,
    zoom: 16,
    rotation: 0,
    nonRotatedSize: _view,
  );
  final moves = <(LatLng, double)>[];

  void move(LatLng center, double zoom) {
    moves.add((center, zoom));
    camera = camera.withPosition(center: center, zoom: zoom);
  }

  MapCameraGlide glide(WidgetTester tester) =>
      MapCameraGlide(vsync: tester, camera: () => camera, move: move);
}

Future<void> _frames(WidgetTester tester, int count) async {
  for (var i = 0; i < count; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

/// Ningún cuadro puede parecer un salto para la compensación del mapa nativo.
void _expectSmooth(_Map map) {
  var last = const MapCameraSample(
    latitude: -20.2208,
    longitude: -70.1431,
    zoom: 16,
  );
  for (final (center, zoom) in map.moves) {
    final next = MapCameraSample(
      latitude: center.latitude,
      longitude: center.longitude,
      zoom: zoom,
    );
    expect(isCameraJump(last, next, _view), isFalse);
    last = next;
  }
}

void main() {
  testWidgets('un destino: un solo deslizamiento hasta él', (tester) async {
    final map = _Map();
    final glide = map.glide(tester);
    glide.moveTo(_route, 14.5);
    await _frames(tester, 40);
    expect(glide.movements, 1);
    expect(glide.isMoving, isFalse);
    expect(map.moves.length, greaterThan(15));
    expect(map.camera.center, _route);
    expect(map.camera.zoom, 14.5);
    _expectSmooth(map);
    glide.dispose();
  });

  testWidgets('un destino nuevo a mitad redirige sin salto', (tester) async {
    final map = _Map();
    final glide = map.glide(tester);
    glide.moveTo(_route, 14.5);
    await _frames(tester, 12);
    final midway = map.camera.zoom;
    expect(midway, inExclusiveRange(14.5, 16));
    glide.moveTo(_other, 15);
    await _frames(tester, 40);
    expect(map.camera.center, _other);
    expect(map.camera.zoom, 15);
    _expectSmooth(map);
    glide.dispose();
  });

  testWidgets('un cambio de 4 niveles tarda más y no parece un salto', (
    tester,
  ) async {
    final map = _Map();
    final glide = map.glide(tester);
    glide.moveTo(_start, 12);
    await _frames(tester, 50);
    expect(map.camera.zoom, 12);
    _expectSmooth(map);
    expect(mapGlideDurationFor(1), mapGlideDuration);
    expect(mapGlideDurationFor(-4), const Duration(milliseconds: 600));
    expect(mapGlideDurationFor(9), mapGlideMaxDuration);
    glide.dispose();
  });

  testWidgets('el mismo destino no mueve ni reinicia', (tester) async {
    final map = _Map();
    final glide = map.glide(tester);
    glide.moveTo(_start, 16.01);
    expect(glide.movements, 0);
    glide.moveTo(_route, 14.5);
    await _frames(tester, 5);
    glide.moveTo(_route, 14.51);
    await _frames(tester, 40);
    expect(glide.movements, 1);
    glide.moveTo(_route, 14.5);
    expect(glide.movements, 1);
    glide.dispose();
  });

  testWidgets('el gesto cancela y la cámara se queda donde está', (
    tester,
  ) async {
    final map = _Map();
    final glide = map.glide(tester);
    glide.moveTo(_route, 14.5);
    await _frames(tester, 8);
    glide.cancel();
    final count = map.moves.length;
    await _frames(tester, 30);
    expect(map.moves.length, count);
    expect(glide.isMoving, isFalse);
    glide.dispose();
  });

  testWidgets('sin animaciones va directo', (tester) async {
    final map = _Map();
    final glide = map.glide(tester);
    glide.moveTo(_route, 14.5, animate: false);
    expect(map.moves, [(_route, 14.5)]);
    glide.dispose();
  });

  testWidgets('confirmar destino, panel y tarifa: un solo movimiento', (
    tester,
  ) async {
    final map = _Map();
    final glide = map.glide(tester);
    var quoting = true;
    var panel = 14.2;
    final fit = RouteFitScheduler(
      waiting: () => quoting,
      apply: () => glide.moveTo(_route, panel),
    );
    fit.request(); // confirmar
    await _frames(tester, 1);
    panel = 14.3;
    fit.request(); // la tarjeta se mide
    await _frames(tester, 25);
    expect(glide.movements, 0, reason: 'la tarifa aún no llega');
    quoting = false;
    panel = 14.5;
    fit.request(); // llega la tarifa
    fit.request(); // la tarjeta cambia de alto
    await _frames(tester, 40);
    expect(glide.movements, 1);
    fit.request();
    await _frames(tester, 40);
    expect(glide.movements, 1, reason: 'ya estaba bien encuadrada');
    fit.cancel();
    glide.dispose();
  });

  testWidgets('si la tarifa tarda, se encuadra igual', (tester) async {
    var applied = 0;
    final fit = RouteFitScheduler(waiting: () => true, apply: () => applied++);
    fit.request();
    await tester.pump(const Duration(milliseconds: 100));
    expect(applied, 0);
    await tester.pump(RouteFitScheduler.maxWait);
    expect(applied, 1);
  });

  test('la ruta se conserva solo si los extremos casi no cambian', () {
    const drawn = (from: _start, to: _route);
    final near = const Distance().offset(_start, 10, 90);
    final far = const Distance().offset(_start, 40, 90);
    expect(sameRouteEnds(drawn, near, _route), isTrue);
    expect(sameRouteEnds(drawn, far, _route), isFalse);
    expect(sameRouteEnds(drawn, _start, _other), isFalse);
    expect(sameRouteEnds(null, _start, _route), isFalse);
  });

  test('el pasajero usa un solo movimiento para cada encuadre', () {
    final home = File('lib/video_style_home.dart').readAsStringSync();
    final passenger = home.substring(
      home.indexOf('class _PassengerMapHomeState'),
      home.indexOf('class DriverMapHome '),
    );
    expect(passenger, isNot(contains('mapController.fitCamera(')));
    expect(passenger, isNot(contains('milliseconds: 420), ()')));
    // Al publicar no se encuadra la ruta.
    expect(passenger, contains('destination == null || creating) return;'));
    expect(passenger, contains('_routeFit.cancel();'));
    // La ruta no se vacía antes de pedir la nueva.
    final fit = passenger.substring(
      passenger.indexOf('Future<void> _fitRoute() async {'),
      passenger.indexOf('ExpressMapProvider.drivingRoute('),
    );
    expect(fit, contains('sameRouteEnds(_roadRouteEnds, from, to)'));
    expect(
      fit.substring(fit.indexOf('final directMeters')),
      isNot(contains('roadRoute =')),
    );
  });
}
