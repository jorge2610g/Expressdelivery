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

  /// ¿El mapa nativo (vista + [margin] por lado) transformado tapa la vista?
  bool covers(Matrix4 matrix, Size view, [double margin = 48]) {
    final inverse = Matrix4.inverted(matrix);
    final halfX = view.width / 2 + margin;
    final halfY = view.height / 2 + margin;
    return [
      for (final x in [-view.width / 2, view.width / 2])
        for (final y in [-view.height / 2, view.height / 2])
          MatrixUtils.transformPoint(inverse, Offset(x, y)),
    ].every((q) => q.dx.abs() <= halfX + 0.01 && q.dy.abs() <= halfY + 0.01);
  }

  /// Lo que hace el widget con una cámara por cuadro: devuelve las
  /// transformaciones de cada cuadro.
  List<Matrix4?> run(List<MapCameraSample> cameras) {
    final history = MapCameraHistory();
    final out = <Matrix4?>[];
    for (var i = 0; i < cameras.length; i++) {
      final t = _ms(1000 + i * 16.667);
      history.record(t, cameras[i], view: _view);
      out.add(lagCompensation(history.shownAt(t)!, cameras[i], _view));
    }
    return out;
  }

  double pixelsToLongitude(double pixels, [double zoom = 16]) =>
      pixels * 360 / (256 * (1 << zoom.toInt()));

  test('un salto de encuadre no se compensa, ni en los cuadros siguientes', () {
    final from = _sample(-17.7833, -63.1821);
    for (final to in [
      _sample(-17.7833, -63.1821, 15.4), // alejar de golpe
      _sample(-17.7833, -63.1821, 16.6), // acercar de golpe
      _sample(-17.7833, -63.1821 + pixelsToLongitude(150)),
    ]) {
      expect(run([from, from, to, to, to, to]).skip(2), everyElement(isNull));
    }
  });

  test('tras un reposo, el salto tampoco interpola', () {
    final history = MapCameraHistory()
      ..record(_ms(0), _sample(0, 1), view: _view)
      ..record(_ms(2000), _sample(0, 1, 15), view: _view);
    expect(history.shownAt(_ms(2000))!.zoom, 15);
  });

  test('el arrastre, el lanzamiento y el pellizco continuos sí compensan', () {
    final drag = [
      for (var i = 0; i < 10; i++)
        _sample(-17.7833, -63.1821 + pixelsToLongitude(12.0 * i)),
    ];
    final fling = [
      for (var i = 0; i < 10; i++)
        _sample(-17.7833, -63.1821 + pixelsToLongitude(80.0 * i)),
    ];
    final pinch = [
      for (var i = 0; i < 10; i++) _sample(-17.7833, -63.1821, 16 - 0.08 * i),
    ];
    for (final cameras in [drag, fling, pinch]) {
      for (final matrix in run(cameras).skip(4)) {
        expect(matrix, isNotNull);
        expect(covers(coverView(matrix!, _view, 48), _view), isTrue);
      }
    }
    // Un arrastre normal cabe en el margen: se compensa entero.
    final full = run(drag).last!;
    expect(coverView(full, _view, 48).storage[12], closeTo(full.storage[12], 0.01));
  });

  test('pellizco rápido, alejar y soltar: la transformación es continua', () {
    // Niveles de zoom por cuadro: acelera alejando (hasta 10 niveles/s), frena
    // con inercia, se invierte y se suelta. El foco está lejos del centro.
    final rates = <double>[
      for (var i = 1; i <= 8; i++) -0.02 * i,
      for (var i = 0; i < 12; i++) -0.165,
      for (var i = 8; i >= 1; i--) -0.02 * i,
      for (var i = 1; i <= 8; i++) 0.018 * i,
      for (var i = 8; i >= 1; i--) 0.018 * i,
    ];
    // Cuadros que la pantalla se saltó (la cámara avanza lo de todos ellos).
    const dropped = {11: 2, 15: 3, 33: 2};
    final history = MapCameraHistory();
    var t = 1000.0;
    var zoom = 16.0;
    var east = 0.0;
    var camera = _sample(-17.7833, -63.1821, zoom);
    history.record(_ms(t), camera, view: _view);
    Matrix4? last;

    void draw({required bool moving}) {
      final raw = lagCompensation(history.shownAt(_ms(t))!, camera, _view);
      final matrix = coverView(raw ?? Matrix4.identity(), _view, 48);
      expect(covers(matrix, _view), isTrue, reason: 'fondo vacío en $t');
      if (moving) expect(raw, isNotNull, reason: 'identidad en $t');
      final before = last;
      if (before != null) {
        final a = before.storage;
        final b = matrix.storage;
        expect((b[0] - a[0]).abs(), lessThan(0.21), reason: 'escala en $t');
        expect((b[12] - a[12]).abs(), lessThan(40), reason: 'x en $t');
        expect((b[13] - a[13]).abs(), lessThan(40), reason: 'y en $t');
      }
      last = matrix;
    }

    for (var i = 0; i < rates.length; i++) {
      final frames = dropped[i] ?? 1;
      t += 16.667 * frames;
      zoom += rates[i] * frames;
      east += 6.0 * frames;
      camera = _sample(
        -17.7833,
        -63.1821 + pixelsToLongitude(east),
        zoom,
      );
      history.record(_ms(t), camera, view: _view);
      draw(moving: i > 3);
    }
    // Al soltar vuelve a la identidad poco a poco, sin fondo vacío.
    for (var i = 0; i < 5; i++) {
      t += 16.667;
      draw(moving: false);
    }
    expect(last!.storage[0], closeTo(1, 0.001));
    expect(last!.storage[12], closeTo(0, 0.001));
  });

  test('la red de seguridad nunca deja fondo vacío', () {
    for (final scale in [0.4, 0.8, 1.0, 1.4]) {
      for (final turn in [-30.0, -4.0, 0.0, 9.0, 45.0]) {
        for (final move in const [
          Offset.zero,
          Offset(30, -20),
          Offset(300, 0),
          Offset(-90, 700),
        ]) {
          final matrix = Matrix4.translationValues(move.dx, move.dy, 0)
            ..rotateZ(turn * 3.14159265 / 180)
            ..multiply(Matrix4.diagonal3Values(scale, scale, 1));
          expect(
            covers(coverView(matrix, _view, 48), _view),
            isTrue,
            reason: 'escala $scale giro $turn mover $move',
          );
        }
      }
    }
  });

  test('lo que ya cubre la vista no se recorta', () {
    final matrix = Matrix4.translationValues(20, -30, 0);
    final out = coverView(matrix, _view, 48);
    expect(out.storage[12], closeTo(20, 0.001));
    expect(out.storage[13], closeTo(-30, 0.001));
    expect(out.storage[0], closeTo(1, 0.001));
  });
}
