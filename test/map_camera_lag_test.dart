import 'package:expressdelivery/map_camera_lag.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

const _view = Size(390, 780);

MapCameraSample _sample(
  double lat,
  double lng, [
  double zoom = 16,
  double rotation = 0,
]) => MapCameraSample(
  latitude: lat,
  longitude: lng,
  zoom: zoom,
  rotation: rotation,
);

MapCamera _camera(MapCameraSample s) => MapCamera(
  crs: const Epsg3857(),
  center: LatLng(s.latitude, s.longitude),
  zoom: s.zoom,
  rotation: s.rotation,
  nonRotatedSize: _view,
);

Duration _ms(num ms) => Duration(microseconds: (ms * 1000).round());

void main() {
  test('la transformación lleva el mapa mostrado a la cámara actual', () {
    final base = _sample(-17.7833, -63.1821);
    final pairs = {
      'arrastre': (base, _sample(-17.7839, -63.1812)),
      'zoom': (base, _sample(-17.7833, -63.1821, 16.6)),
      'rotación': (base, _sample(-17.7833, -63.1821, 16, 25)),
      'rotación por el camino corto': (
        _sample(-17.7833, -63.1821, 16, 355),
        _sample(-17.7833, -63.1821, 16, 8),
      ),
      'todo junto': (
        _sample(-17.7833, -63.1821, 15.4, 40),
        _sample(-17.7826, -63.1830, 15.9, 12),
      ),
    };
    const points = [
      LatLng(-17.7833, -63.1821),
      LatLng(-17.7810, -63.1800),
      LatLng(-17.7861, -63.1849),
    ];
    for (final MapEntry(key: name, value: (shown, current)) in pairs.entries) {
      final matrix = lagCompensation(shown, current, _view)!;
      final center = _view.center(Offset.zero);
      for (final p in points) {
        final drawn = _camera(shown).latLngToScreenOffset(p);
        final moved =
            MatrixUtils.transformPoint(matrix, drawn - center) + center;
        final wanted = _camera(current).latLngToScreenOffset(p);
        expect((moved - wanted).distance, lessThan(0.1), reason: name);
      }
    }
  });

  test('sin cambio o con un salto grande no se compensa', () {
    final base = _sample(-17.7833, -63.1821);
    expect(lagCompensation(base, base, _view), isNull);
    expect(lagCompensation(base, _sample(-17.70, -63.1821), _view), isNull);
    expect(
      lagCompensation(base, _sample(-17.7833, -63.1821, 17.5), _view),
      isNull,
    );
  });

  for (final hz in [60, 120]) {
    test('el historial devuelve la cámara de hace 50 ms a $hz Hz', () {
      final history = MapCameraHistory();
      final step = 1000 / hz;
      // La longitud crece 1 por milisegundo: se lee el retraso directamente.
      for (var i = 0; i < 30; i++) {
        final t = _ms(1000 + i * step);
        history.record(t, _sample(0, t.inMicroseconds / 1000));
        if (i * step >= 50) {
          expect(
            history.shownAt(t)!.longitude,
            closeTo(t.inMicroseconds / 1000 - 50, 0.01),
          );
        }
      }
    });
  }

  test('antes de la primera muestra y después de la última', () {
    final history = MapCameraHistory()
      ..record(_ms(100), _sample(0, 1))
      ..record(_ms(116), _sample(0, 2));
    expect(history.shownAt(_ms(120))!.longitude, 1);
    expect(history.shownAt(_ms(400))!.longitude, 2);
  });

  test('no interpola por un reposo largo', () {
    final history = MapCameraHistory()
      ..record(_ms(0), _sample(0, 1))
      ..record(_ms(2000), _sample(0, 2));
    // 50 ms antes de 2020 la cámara seguía quieta en la anterior.
    expect(history.shownAt(_ms(2020))!.longitude, 1);
    expect(history.shownAt(_ms(2050))!.longitude, 2);
  });

  test('se asienta 50 ms después del último cambio', () {
    final history = MapCameraHistory();
    expect(history.settled(_ms(0)), isTrue);
    history.record(_ms(100), _sample(0, 1));
    expect(history.settled(_ms(133)), isFalse);
    expect(history.settled(_ms(150)), isTrue);
    history.clear();
    expect(history.shownAt(_ms(150)), isNull);
  });
}
