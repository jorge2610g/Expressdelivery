import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:expressdelivery/vector_basemap_bearing.dart';

void main() {
  group('Rumbo del mapa de fondo de la web', () {
    test('sin giro el norte queda arriba', () {
      expect(vectorBasemapBearing(0), 0);
    });

    test('va en sentido contrario a la rotación de flutter_map, como Android',
        () {
      expect(vectorBasemapBearing(30), closeTo(330, 1e-9));
      expect(vectorBasemapBearing(-45), closeTo(45, 1e-9));
      expect(vectorBasemapBearing(90), closeTo(270, 1e-9));
      expect(vectorBasemapBearing(400), closeTo(320, 1e-9));
    });

    test('un valor inválido no gira el fondo', () {
      expect(vectorBasemapBearing(double.nan), 0);
      expect(vectorBasemapBearing(double.infinity), 0);
    });
  });

  group('El fondo de la web recibe el giro del mapa', () {
    test('la página pasa el rumbo a Mapbox al crear y al mover', () {
      final html = File('web/index.html').readAsStringSync();
      expect(html, contains('move: function (el, lat, lng, zoom, bearing)'));
      expect(html,
          contains('jumpTo({ center: [lng, lat], zoom: zoom, bearing: b })'));
      expect(html, contains('bearing: entry.cam[3]'));
    });

    test('las capas vectoriales de la web pasan camera.rotation', () {
      final provider = File('lib/map_provider.dart').readAsStringSync();
      final layer = provider.substring(
          provider.indexOf('class _ExpressVectorLayerState'));
      expect(layer.substring(0, layer.indexOf('class _RasterTileLayer')),
          contains('rotation: camera.rotation'));

      final home = File('lib/video_style_home.dart').readAsStringSync();
      expect(home, contains('rotation: camera.rotation);'));

      final web = File('lib/vector_basemap_web.dart').readAsStringSync();
      expect(web, contains('vectorBasemapBearing(rotation)'));
      expect(web, contains('vectorBasemapBearing(widget.rotation)'));
    });
  });
}
