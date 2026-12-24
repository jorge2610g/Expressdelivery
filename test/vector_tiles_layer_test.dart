import 'dart:io';

import 'package:expressdelivery/express_vector_style.dart';
import 'package:expressdelivery/vector_tiles_layer_native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:vector_map_tiles/vector_map_tiles.dart';

void main() {
  test('el estilo oscuro usa la misma paleta que la web', () {
    const p = ExpressVectorPalette.dark;
    expect(p.land, '#202a36');
    expect(p.water, '#1e304e');
    expect(p.building, '#1a2430');
    expect(p.majorRoad, '#607284');
    expect(p.minorRoad, '#46556a');
    expect(p.majorCasing, '#182430');
    expect(p.minorCasing, '#182430');
    expect(p.boundary, '#34445a');
    expect(p.text, '#a9b8cb');
    expect(p.halo, '#202a36');

    final layers = expressVectorStyle(dark: true)['layers'] as List;
    final background = layers.firstWhere((l) => l['type'] == 'background');
    expect(background['paint']['background-color'], '#202a36');
  });

  test('los dos estilos se leen con el lector de temas', () {
    for (final dark in [false, true]) {
      final theme = expressVectorTheme(dark: dark);
      expect(theme, isNotNull, reason: 'dark=$dark');
      final source = expressVectorStyle(dark: dark)['layers'] as List;
      expect(theme!.layers.length, source.length);
      expect(theme.tileSources, {expressVectorSourceId});
    }
  });

  test('la tesela vectorial pide Mapbox Streets v8 con el token', () {
    final provider = ExpressMapboxVectorTileProvider(
      token: 'pk.test',
      client: MockClient((_) async => http.Response('', 200)),
    );
    final uri = provider.uriFor(TileIdentity(14, 3, 5));
    expect(uri.host, 'api.mapbox.com');
    expect(uri.path, '/v4/mapbox.mapbox-streets-v8/14/3/5.mvt');
    expect(uri.queryParameters['access_token'], 'pk.test');
    expect(provider.maximumZoom, 16);
    expect(provider.tileOffset, TileOffset.mapbox);
  });

  test('cada tesela se cuenta y los errores abren el cortacircuitos', () async {
    var requests = 0, successes = 0, failures = 0;
    var status = 200;
    final provider = ExpressMapboxVectorTileProvider(
      token: 'pk.test',
      client: MockClient((_) async => http.Response('abc', status)),
      onRequest: () => requests++,
      onSuccess: () => successes++,
      onFailure: () => failures++,
    );
    final bytes = await provider.provide(TileIdentity(10, 1, 1));
    expect(bytes.length, 3);
    expect([requests, successes, failures], [1, 1, 0]);

    for (final code in [401, 403, 429, 500]) {
      status = code;
      await expectLater(
        provider.provide(TileIdentity(10, 1, 1)),
        throwsA(isA<ProviderException>()),
      );
    }
    expect([requests, successes, failures], [5, 1, 4]);

    // 404 (sin datos en esa zona) no es falla de Mapbox.
    status = 404;
    await expectLater(
      provider.provide(TileIdentity(10, 1, 1)),
      throwsA(isA<ProviderException>()),
    );
    expect(failures, 4);

    // Sin red tampoco abre el cortacircuitos.
    final offline = ExpressMapboxVectorTileProvider(
      token: 'pk.test',
      client: MockClient((_) async => throw http.ClientException('sin red')),
      onFailure: () => failures++,
    );
    await expectLater(
      offline.provide(TileIdentity(10, 1, 1)),
      throwsA(isA<ProviderException>()),
    );
    expect(failures, 4);
  });

  test('el código de Android respeta el interruptor y cae a las teselas', () {
    final provider = File('lib/map_provider.dart').readAsStringSync();
    final layer = provider.substring(
      provider.indexOf('class ExpressBaseTileLayer'),
      provider.indexOf('class _ExpressNativeVectorScope '),
    );
    expect(layer, contains('ExpressMapProvider.basemapChanges'));
    expect(
      layer,
      contains('if (!ExpressMapProvider.androidVectorActive) return raster;'),
    );
    // La condición vive en un solo sitio (la comparte MapMotionFade).
    final start = provider.indexOf('static bool get androidVectorActive');
    final condition = provider.substring(
      start,
      provider.indexOf('static bool get nativeBasemapVisible'),
    );
    expect(condition, contains('vectorMapEnabled.value'));
    expect(condition, contains('!vectorMapFailed.value'));
    expect(condition, contains('useMapboxTiles.value'));
    expect(condition, contains('publicTokenForVectorMap.isNotEmpty'));
    expect(provider, contains('noteMapboxTileFailure'));
    // El inicio del conductor sigue usando la superposición solo en web.
    final home = File('lib/video_style_home.dart').readAsStringSync();
    expect(home, contains('final vectorOn = vectorBasemapSupported &&'));
  });

  test('la web no incluye vector_map_tiles', () {
    final export = File('lib/vector_tiles_layer.dart').readAsStringSync();
    expect(export, contains("'vector_tiles_layer_stub.dart'"));
    expect(export, contains('dart.library.io'));
    expect(expressNativeVectorSupported, isTrue);
    final stub = File('lib/vector_tiles_layer_stub.dart').readAsStringSync();
    expect(stub, isNot(contains('vector_map_tiles')));
  });
}
