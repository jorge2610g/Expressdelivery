import 'package:flutter_test/flutter_test.dart';
import 'package:expressdelivery/map_provider.dart';

void main() {
  test('Mapbox está reactivado y sin token público no hace pedidos', () {
    expect(ExpressMapProvider.mapboxEnabled, isTrue);
    expect(ExpressMapProvider.mapboxConfigured, isFalse);
    expect(ExpressMapProvider.canUseMapboxTiles, isFalse);
    expect(ExpressMapProvider.canUseMapboxDirections, isFalse);
  });

  test('Mapbox public token selects 512px Mapbox static tiles', () {
    final url = ExpressMapProvider.tileUrlForToken('pk.test-token');
    expect(url, contains('api.mapbox.com/styles/v1/mapbox/streets-v12'));
    expect(url, contains('/tiles/512/'));
    // {r} is replaced by flutter_map with @2x on high DPI displays.
    // This requests native retina Mapbox tiles (without simulated OSM tiles).
    expect(url, contains('/{y}{r}'));
    expect(url, contains('access_token=pk.test-token'));
    expect(
      ExpressMapProvider.fallbackTileUrlForToken('pk.test-token'),
      ExpressMapProvider.osmTileUrl,
    );
  });

  test('tile-error threshold avoids a provider swap on a brief hiccup', () {
    expect(ExpressMapProvider.mapboxTileFailureThreshold, greaterThan(3));
    expect(
      ExpressMapProvider.mapboxTileFailureWindow,
      const Duration(seconds: 30),
    );
  });

  test('offline tile cache key ignores rotating public access token', () {
    const base =
        'https://api.mapbox.com/styles/v1/mapbox/streets-v12/tiles/512/14/7210/8950';
    final first = ExpressMapProvider.offlineTileCacheKey(
      '$base?access_token=pk.first-token',
    );
    final second = ExpressMapProvider.offlineTileCacheKey(
      '$base?access_token=pk.second-token',
    );
    final differentTile = ExpressMapProvider.offlineTileCacheKey(
      'https://api.mapbox.com/styles/v1/mapbox/streets-v12/tiles/512/14/7211/8950'
      '?access_token=pk.first-token',
    );

    expect(first, second);
    expect(first, isNot(differentTile));
    expect(ExpressMapProvider.offlineTileCacheMaxBytes, 350000000);
    expect(ExpressMapProvider.offlineTileFreshAge, const Duration(hours: 12));
  });

  test(
    'sin token válido no se usa OpenStreetMap ni se filtra un token privado',
    () {
      final empty = ExpressMapProvider.tileUrlForToken('');
      final secret = ExpressMapProvider.tileUrlForToken('sk.server-secret');
      for (final url in [empty, secret]) {
        expect(url, startsWith('https://api.mapbox.com/'));
        expect(url, isNot(contains('openstreetmap')));
        expect(url, isNot(contains('sk.server-secret')));
      }
      expect(ExpressMapProvider.fallbackTileUrlForToken(''), isNull);
    },
  );

  test('quota state parses limits and computes highest usage ratio', () {
    final state = ExpressMapQuotaState.fromMap({
      'mode': 'auto',
      'use_mapbox': true,
      'warning': true,
      'directions_used': 81000,
      'directions_limit': 100000,
      'static_tiles_used': 180000,
      'static_tiles_limit': 200000,
      'warning_ratio': 0.8,
      'fallback_ratio': 0.9,
      'period_start': '2026-10-01',
      'period_end': '2026-10-31',
    });

    expect(state.loaded, isTrue);
    expect(state.useMapbox, isTrue);
    expect(state.directionsRatio, closeTo(.81, .0001));
    expect(state.staticTilesRatio, closeTo(.90, .0001));
    expect(state.highestRatio, closeTo(.90, .0001));
    expect(state.periodStart, isNotNull);
    expect(state.periodEnd, isNotNull);
  });

  test('safe fallback disables Mapbox until quota state is known', () {
    const state = ExpressMapQuotaState.safeFallback();
    expect(state.loaded, isFalse);
    expect(state.useMapbox, isFalse);
    expect(state.directionsLimit, 100000);
    expect(state.staticTilesLimit, 200000);
    expect(state.fallbackRatio, .90);
  });
}
