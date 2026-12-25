import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final src =
      File('lib/mapbox_native_basemap_native.dart').readAsStringSync();

  test('el mapa nativo usa TextureView con TLHC_VD', () {
    // Sin textureView, Android 14+ usa SurfaceView y la app se cierra al elegir
    // el destino (el mapa cambia de tamaño y se quita en el mismo momento).
    expect(src, contains('AndroidPlatformViewHostingMode.TLHC_VD'));
    expect(src, contains('textureView: true'));
  });

  test('el mapa nativo se suelta al salir de la pantalla', () {
    final start = src.indexOf('void dispose()');
    final body = src.substring(start, src.indexOf('super.dispose()', start));
    expect(body, contains('_map = null;'));
    expect(body, contains('_repaint?.cancel();'));
  });

  test('compensa el retraso sin cambiar la forma del árbol', () {
    // Solo el árbol devuelto, sin los avisos del mapa.
    final build = src.substring(src.indexOf('return IgnorePointer('));
    expect(src, contains('lagCompensation(shown, _sample(widget), view)'));
    expect(build, contains('transform: _compensation(constraints.biggest)'));
    expect(build, contains('alignment: Alignment.center'));
    expect(build, contains('clipBehavior: Clip.hardEdge'));
    expect(src, contains('const double _overscan = 48;'));
    for (final side in ['left', 'top', 'right', 'bottom']) {
      expect(build, contains('$side: -_overscan'));
    }
    // Sin ramas: Transform siempre presente y un solo MapWidget.
    expect(RegExp(r'\bif \(').hasMatch(build), isFalse);
    expect(RegExp(r'\bMapWidget\(').allMatches(src).length, 1);
    expect(src, contains('?? Matrix4.identity()'));
  });

  test('ningún mapa de la app crea el nativo por su cuenta', () {
    final users = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        .where((f) => RegExp(r'\bMapWidget\(').hasMatch(f.readAsStringSync()))
        .map((f) => f.path)
        .toList();
    expect(users, ['lib/mapbox_native_basemap_native.dart']);
  });
}
