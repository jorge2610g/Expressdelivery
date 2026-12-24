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
