import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:http/http.dart' as http;
import 'package:http/retry.dart';
import 'package:latlong2/latlong.dart';
import 'map_tile_cache.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import 'core/runtime_channel.dart';
import 'core/supabase_client.dart';
import 'map_tile_handover.dart';
import 'express_night_map.dart';
import 'mapbox_native_basemap.dart';
import 'vector_basemap.dart';
import 'vector_tiles_layer.dart';

class ExpressMapRoute {
  final List<LatLng> points;
  final double? distanceMeters;
  final double? durationSeconds;
  final String provider;

  const ExpressMapRoute({
    required this.points,
    required this.provider,
    this.distanceMeters,
    this.durationSeconds,
  });
}

class ExpressMapQuotaState {
  final String mode;
  final bool useMapbox;
  final bool warning;
  final int directionsUsed;
  final int directionsLimit;
  final int staticTilesUsed;
  final int staticTilesLimit;
  final double warningRatio;
  final double fallbackRatio;
  final DateTime? periodStart;
  final DateTime? periodEnd;
  final bool loaded;

  const ExpressMapQuotaState({
    required this.mode,
    required this.useMapbox,
    required this.warning,
    required this.directionsUsed,
    required this.directionsLimit,
    required this.staticTilesUsed,
    required this.staticTilesLimit,
    required this.warningRatio,
    required this.fallbackRatio,
    required this.loaded,
    this.periodStart,
    this.periodEnd,
  });

  const ExpressMapQuotaState.safeFallback()
      : mode = 'auto',
        useMapbox = false,
        warning = false,
        directionsUsed = 0,
        directionsLimit = 100000,
        staticTilesUsed = 0,
        staticTilesLimit = 200000,
        warningRatio = .80,
        fallbackRatio = .90,
        periodStart = null,
        periodEnd = null,
        loaded = false;

  double get directionsRatio =>
      directionsLimit <= 0 ? 1 : directionsUsed / directionsLimit;

  double get staticTilesRatio =>
      staticTilesLimit <= 0 ? 1 : staticTilesUsed / staticTilesLimit;

  double get highestRatio =>
      directionsRatio > staticTilesRatio ? directionsRatio : staticTilesRatio;

  factory ExpressMapQuotaState.fromMap(Map<String, dynamic> row) {
    int asInt(Object? value, int fallback) {
      if (value is int) return value;
      if (value is num) return value.toInt();
      return int.tryParse(value?.toString() ?? '') ?? fallback;
    }

    double asDouble(Object? value, double fallback) {
      if (value is num) return value.toDouble();
      return double.tryParse(value?.toString() ?? '') ?? fallback;
    }

    DateTime? asDate(Object? value) =>
        DateTime.tryParse(value?.toString() ?? '');

    return ExpressMapQuotaState(
      mode: row['mode']?.toString() ?? 'auto',
      useMapbox: row['use_mapbox'] == true,
      warning: row['warning'] == true,
      directionsUsed: asInt(row['directions_used'], 0),
      directionsLimit: asInt(row['directions_limit'], 100000),
      staticTilesUsed: asInt(row['static_tiles_used'], 0),
      staticTilesLimit: asInt(row['static_tiles_limit'], 200000),
      warningRatio: asDouble(row['warning_ratio'], .80),
      fallbackRatio: asDouble(row['fallback_ratio'], .90),
      periodStart: asDate(row['period_start']),
      periodEnd: asDate(row['period_end']),
      loaded: true,
    );
  }
}

class ExpressMapProvider {
  ExpressMapProvider._();

  // Mapbox reactivado por orden del propietario (2026-12-05). Esta bandera sigue
  // siendo el corte general de tiles, rutas y búsqueda si hace falta apagarlo.
  static const bool mapboxEnabled = true;

  // OpenStreetMap, Photon, Nominatim y OSRM apagados por orden del propietario
  // (2026-12-05): solo Mapbox. Poner en true reactiva el respaldo anterior.
  static bool osmEnabled = false;

  static const String _mapboxToken =
      String.fromEnvironment('MAPBOX_PUBLIC_TOKEN');
  static const String _quotaCacheKey = 'express_mapbox_quota_state_v1';
  static final Map<String, Future<String?>> _addressLookupCache = {};

  // Keep enough of the recently viewed map on-device to survive a temporary
  // loss of connectivity. flutter_map's native cache honours HTTP metadata;
  // the 12h override matches the Mapbox device-cache window used by this app.
  static const int offlineTileCacheMaxBytes = 350000000;
  static const Duration offlineTileFreshAge = Duration(hours: 12);

  static const String osmTileUrl =
      'https://tile.openstreetmap.org/{z}/{x}/{y}.png';

  static bool get mapboxConfigured =>
      mapboxEnabled && _mapboxToken.trim().startsWith('pk.');

  /// Token público (pk.) para el mapa vectorial web; vacío si no hay.
  static String get publicTokenForVectorMap =>
      mapboxConfigured ? _mapboxToken.trim() : '';

  /// Resolves the same map point once per app session so picker, driver queue,
  /// floating offer and trip history all display the same human-readable name.
  static Future<String?> reverseGeocodeLocationLabelCached({
    required LatLng point,
    String? countryCode,
  }) async {
    final key = '${point.latitude.toStringAsFixed(5)},'
        '${point.longitude.toStringAsFixed(5)},'
        '${countryCode?.trim().toUpperCase() ?? ''}';
    final cached = _addressLookupCache[key];
    if (cached != null) return cached;

    final request = reverseGeocodeLocationLabel(
      point: point,
      countryCode: countryCode,
    ).then((value) {
      final label = value?.trim();
      return label == null || label.isEmpty ? null : label;
    }).catchError((Object _) => null);
    _addressLookupCache[key] = request;
    final result = await request;
    if (result == null) {
      _addressLookupCache.remove(key);
    } else {
      _addressLookupCache[key] = Future<String?>.value(result);
      if (_addressLookupCache.length > 400) {
        _addressLookupCache.remove(_addressLookupCache.keys.first);
      }
    }
    return result;
  }

  static Future<List<({String label, double latitude, double longitude})>>
  searchAddress({
    required String query,
    required String countryCode,
    required LatLng proximity,
    String city = '',
  }) async {
    final cleanQuery = query.trim();
    if (cleanQuery.length < 3 || countryCode.trim().length != 2) {
      return const [];
    }
    if (mapboxConfigured) {
      // Search Box tiene los lugares reales (universidades, hospitales, plazas)
      // de ciudades como Trinidad; el geocodificador clásico solo devolvía el
      // nombre de la ciudad o lugares que no existen. Se busca en unos 40 km
      // alrededor del local, sin pegarle la ciudad al texto.
      final boxResults = await _searchBoxAddress(
        query: cleanQuery,
        countryCode: countryCode,
        proximity: proximity,
      );
      if (boxResults.isNotEmpty) return boxResults;
      final mapboxQuery = [
        cleanQuery,
        city.trim(),
      ].where((part) => part.isNotEmpty).join(', ');
      final uri =
          Uri.parse(
            'https://api.mapbox.com/geocoding/v5/mapbox.places/'
            '${Uri.encodeComponent(mapboxQuery)}.json',
          ).replace(
        queryParameters: {
          'access_token': _mapboxToken.trim(),
          'autocomplete': 'true',
          'country': countryCode.toLowerCase(),
          'language': 'es',
          'limit': '5',
          'proximity': '${proximity.longitude},${proximity.latitude}',
          'types': 'address,poi,place,locality,neighborhood',
        },
      );
      try {
        final response = await routeHttpClient
            .get(uri)
            .timeout(const Duration(seconds: 6));
        if (response.statusCode == 200) {
          final decoded = jsonDecode(response.body);
          final features = decoded is Map ? decoded['features'] : null;
          if (features is List) {
            final results = features
                .whereType<Map>()
                .map((feature) {
                  final center = feature['center'];
                  final coordinates = center is List && center.length >= 2
                      ? center
                      : null;
                  final label = feature['place_name']?.toString().trim() ?? '';
                  final longitude = coordinates == null
                      ? null
                      : double.tryParse(coordinates[0].toString());
                  final latitude = coordinates == null
                      ? null
                      : double.tryParse(coordinates[1].toString());
                  if (label.isEmpty || latitude == null || longitude == null) {
                    return null;
                  }
                  return (
                    label: label,
                    latitude: latitude,
                    longitude: longitude,
                  );
                })
                .whereType<
                  ({String label, double latitude, double longitude})
                >()
                .toList();
            if (results.isNotEmpty) return results;
          }
        }
      } catch (_) {
        // Fall back to OpenStreetMap geocoding below.
      }
    }
    if (!osmEnabled) return const [];
    return _searchAddressWithPhoton(
      query: cleanQuery,
      city: city,
      countryCode: countryCode,
      proximity: proximity,
    );
  }

  static Future<List<({String label, double latitude, double longitude})>>
  _searchBoxAddress({
    required String query,
    required String countryCode,
    required LatLng proximity,
  }) async {
    const area = 0.4;
    final uri = Uri.https('api.mapbox.com', '/search/searchbox/v1/forward', {
      'q': query,
      'access_token': _mapboxToken.trim(),
      'country': countryCode.toLowerCase(),
      'language': 'es',
      'limit': '5',
      'proximity': '${proximity.longitude},${proximity.latitude}',
      'bbox': [
        proximity.longitude - area,
        proximity.latitude - area,
        proximity.longitude + area,
        proximity.latitude + area,
      ].join(','),
      'types': 'poi,address,place,locality,neighborhood',
    });
    try {
      final response =
          await routeHttpClient.get(uri).timeout(const Duration(seconds: 6));
      if (response.statusCode != 200) return const [];
      return parseSearchBoxResults(jsonDecode(response.body));
    } catch (_) {
      return const [];
    }
  }

  /// Convierte la respuesta de Mapbox Search Box en etiquetas legibles:
  /// «Nombre, dirección, ciudad».
  static List<({String label, double latitude, double longitude})>
  parseSearchBoxResults(Object? decoded) {
    final features = decoded is Map ? decoded['features'] : null;
    if (features is! List) return const [];
    final out = <({String label, double latitude, double longitude})>[];
    final seen = <String>{};
    for (final feature in features.whereType<Map>()) {
      final properties = feature['properties'];
      final geometry = feature['geometry'];
      final coordinates = geometry is Map ? geometry['coordinates'] : null;
      if (properties is! Map || coordinates is! List || coordinates.length < 2) {
        continue;
      }
      final longitude = double.tryParse(coordinates[0].toString());
      final latitude = double.tryParse(coordinates[1].toString());
      final name = properties['name']?.toString().trim() ?? '';
      final rest = (properties['full_address'] ??
                  properties['place_formatted'])
              ?.toString()
              .trim() ??
          '';
      if (latitude == null || longitude == null) continue;
      final label = name.isEmpty
          ? rest
          : (rest.isEmpty || rest.startsWith(name) ? (rest.isEmpty ? name : rest) : '$name, $rest');
      if (label.isEmpty || !seen.add(label)) continue;
      out.add((label: label, latitude: latitude, longitude: longitude));
    }
    return out;
  }

  static Future<List<({String label, double latitude, double longitude})>>
  _searchAddressWithPhoton({
    required String query,
    required String city,
    required String countryCode,
    required LatLng proximity,
  }) async {
    final countryName = switch (countryCode.toUpperCase()) {
      'CL' => 'Chile',
      'BO' => 'Bolivia',
      _ => countryCode.toUpperCase(),
    };
    // Si el número exacto no existe en el mapa, se busca también la calle sola y se le
    // devuelve a la etiqueta el número que escribió el usuario.
    final numbered = RegExp(r'^(.*?[A-Za-zÁÉÍÓÚÜÑáéíóúüñ].*?)[\s,#]+(\d{1,6})\s*$')
        .firstMatch(query.trim());
    final streetOnly = numbered?.group(1)?.trim();
    final houseNumber = numbered?.group(2);
    final queries = <({String text, String? number})>[
      if (city.trim().isNotEmpty) (text: '${query.trim()}, ${city.trim()}', number: null),
      (text: query.trim(), number: null),
      if (streetOnly != null && streetOnly.length >= 3) ...[
        if (city.trim().isNotEmpty)
          (text: '$streetOnly, ${city.trim()}', number: houseNumber),
        (text: streetOnly, number: houseNumber),
      ],
    ];
    // Primero se busca alrededor del punto de referencia (el local), unos 30 km; solo si no hay
    // nada ahí se busca en todo el país. Así la calle de la ciudad del local sale primero y no
    // una homónima de otra ciudad.
    const areaDegrees = 0.3;
    for (final bounded in const [true, false]) {
    for (final entry in queries) {
      final candidate = entry.text;
      // Sin «lang»: Photon solo admite unos pocos idiomas y responde error con «es».
      final uri = Uri.https('photon.komoot.io', '/api/', {
        'q': '$candidate, $countryName',
        'limit': bounded ? '8' : '5',
        'lat': proximity.latitude.toString(),
        'lon': proximity.longitude.toString(),
        if (bounded)
          'bbox': [
            proximity.longitude - areaDegrees,
            proximity.latitude - areaDegrees,
            proximity.longitude + areaDegrees,
            proximity.latitude + areaDegrees,
          ].join(','),
      });
      try {
        final response = await routeHttpClient
            .get(uri, headers: const {'Accept-Language': 'es'})
            .timeout(const Duration(seconds: 5));
        if (response.statusCode != 200) continue;
        final decoded = jsonDecode(response.body);
        final features = decoded is Map ? decoded['features'] : null;
        if (features is! List) continue;
        final results = features
            .whereType<Map>()
            .map((feature) {
              final properties = feature['properties'];
              final geometry = feature['geometry'];
              final coordinates = geometry is Map
                  ? geometry['coordinates']
                  : null;
              if (properties is! Map ||
                  coordinates is! List ||
                  coordinates.length < 2) {
                return null;
              }
              final resultCountry = properties['countrycode']
                  ?.toString()
                  .toUpperCase();
              if (resultCountry != null &&
                  resultCountry != countryCode.toUpperCase()) {
                return null;
              }
              String clean(String key) => properties[key]?.toString().trim() ?? '';
              // El número que escribió el usuario se agrega a la calle cuando el mapa no lo
              // tiene (en OpenStreetMap casi no hay números de casa en la región).
              final typedNumber = houseNumber;
              final addNumber = typedNumber != null &&
                  clean('housenumber').isEmpty &&
                  (clean('street').isNotEmpty ||
                      properties['osm_key']?.toString() == 'highway');
              final streetPart = clean('street').isNotEmpty ? clean('street') : clean('name');
              final parts = <String>{
                for (final key in [
                  'name',
                  'housenumber',
                  'street',
                  'city',
                  'state',
                  'country',
                ])
                  if (clean(key).isNotEmpty)
                    addNumber && clean(key) == streetPart
                        ? '${clean(key)} $typedNumber'
                        : clean(key),
              };
              final longitude = double.tryParse(coordinates[0].toString());
              final latitude = double.tryParse(coordinates[1].toString());
              if (parts.isEmpty || latitude == null || longitude == null) {
                return null;
              }
              return (
                label: parts.join(', '),
                latitude: latitude,
                longitude: longitude,
              );
            })
            .whereType<({String label, double latitude, double longitude})>()
            .toList();
        // Una misma calle llega en varios tramos: se muestra una sola vez.
        final seen = <String>{};
        results.removeWhere((r) => !seen.add(r.label));
        if (results.isNotEmpty) {
          const distance = Distance();
          double meters(({String label, double latitude, double longitude}) r) =>
              distance(proximity, LatLng(r.latitude, r.longitude));
          results.sort((a, b) => meters(a).compareTo(meters(b)));
          return results.take(5).toList();
        }
      } catch (_) {
        // Try the less specific query before reporting no matches.
      }
    }
    }
    return const [];
  }

  static Future<String?> reverseGeocodeCountryCode({
    required LatLng point,
  }) async {
    if (mapboxConfigured) {
      try {
        final response = await routeHttpClient
            .get(Uri.https('api.mapbox.com', '/search/geocode/v6/reverse', {
              'longitude': point.longitude.toString(),
              'latitude': point.latitude.toString(),
              'types': 'country',
              'access_token': _mapboxToken,
            }))
            .timeout(const Duration(seconds: 7));
        if (response.statusCode == 200) {
          final decoded = jsonDecode(response.body);
          final features = decoded is Map ? decoded['features'] : null;
          if (features is List && features.isNotEmpty && features.first is Map) {
            final props = (features.first as Map)['properties'];
            final context = props is Map ? props['context'] : null;
            final country = context is Map ? context['country'] : null;
            final code = country is Map
                ? country['country_code']?.toString().trim().toUpperCase()
                : null;
            if (code != null && code.length == 2) return code;
          }
        }
      } catch (_) {}
    }
    if (!osmEnabled) return null;
    final uri = Uri.https('photon.komoot.io', '/reverse', {
      'lat': point.latitude.toString(),
      'lon': point.longitude.toString(),
      'lang': 'es',
    });
    try {
      final response = await routeHttpClient
          .get(uri, headers: const {'Accept-Language': 'es'})
          .timeout(const Duration(seconds: 7));
      if (response.statusCode != 200) return null;
      final decoded = jsonDecode(response.body);
      final features = decoded is Map ? decoded['features'] : null;
      if (features is! List || features.isEmpty || features.first is! Map) {
        return null;
      }
      final properties = (features.first as Map)['properties'];
      if (properties is! Map) return null;
      final code = properties['countrycode']?.toString().trim().toUpperCase();
      return code != null && code.length == 2 ? code : null;
    } catch (_) {
      return null;
    }
  }

  static Future<String?> reverseGeocode({
    required LatLng point,
    required String countryCode,
  }) async {
    final normalizedCountry = countryCode.trim();
    if (normalizedCountry.length != 2) return null;
    return reverseGeocodeLocationLabel(
      point: point,
      countryCode: normalizedCountry,
    );
  }

  /// Resuelve una etiqueta legible del punto, aunque todavía no pertenezca a
  /// una zona. El código de país permite limitar la búsqueda cuando existe.
  static Future<String?> reverseGeocodeLocationLabel({
    required LatLng point,
    String? countryCode,
  }) async {
    final normalizedCountry = countryCode?.trim().toUpperCase();
    if (normalizedCountry != null && normalizedCountry.length != 2) {
      return null;
    }
    if (mapboxConfigured) {
      final coordinate = '${point.longitude},${point.latitude}';
      final query = <String, String>{
        'access_token': _mapboxToken.trim(),
        'language': 'es',
        'limit': '1',
        'types': 'address,poi,place,locality,neighborhood,region,country',
      };
      if (normalizedCountry != null) {
        query['country'] = normalizedCountry.toLowerCase();
      }
      final uri = Uri.https(
        'api.mapbox.com',
        '/geocoding/v5/mapbox.places/$coordinate.json',
        query,
      );
      try {
        final response = await routeHttpClient
            .get(uri)
            .timeout(const Duration(seconds: 6));
        if (response.statusCode == 200) {
          final decoded = jsonDecode(response.body);
          final features = decoded is Map ? decoded['features'] : null;
          if (features is List &&
              features.isNotEmpty &&
              features.first is Map) {
            final label = (features.first as Map)['place_name']
                ?.toString()
                .trim();
            if (label != null && label.isNotEmpty) return label;
          }
        }
      } catch (_) {
        // Fall back to OpenStreetMap reverse geocoding below.
      }
    }

    if (!osmEnabled) return null;
    final photonFuture = _photonReverseLabel(
      point,
      countryCode: normalizedCountry,
    );
    // Nominatim entra solo si Photon no responde en 1 s. Gana el primero que
    // devuelva una dirección válida; así no se espera el tope completo de Photon.
    final completer = Completer<String?>();
    var pending = 2;
    void settle(String? value) {
      if (value != null && !completer.isCompleted) completer.complete(value);
      pending--;
      if (pending == 0 && !completer.isCompleted) completer.complete(null);
    }

    photonFuture.then(settle);
    Future<void>.delayed(const Duration(seconds: 1), () {
      if (completer.isCompleted) return;
      _nominatimReverseGeocode(point, countryCode: normalizedCountry)
          .then(settle);
    });
    return completer.future;
  }

  static Future<String?> _photonReverseLabel(
    LatLng point, {
    String? countryCode,
  }) async {
    final uri = Uri.https('photon.komoot.io', '/reverse', {
      'lat': point.latitude.toString(),
      'lon': point.longitude.toString(),
      'lang': 'es',
      'limit': '5',
    });
    try {
      final response = await routeHttpClient.get(
        uri,
        headers: const {
          'Accept': 'application/json',
          'Accept-Language': 'es',
          // Browsers forbid custom User-Agent headers. They send their own
          // Origin/Referer; native clients identify the Express application.
          if (!kIsWeb) 'User-Agent': 'ExpressDelivery/1.6 (https://expressviajes.online)',
        },
      ).timeout(const Duration(seconds: 3));
      if (response.statusCode != 200) return null;
      final decoded = jsonDecode(response.body);
      final features = decoded is Map ? decoded['features'] : null;
      return expressAddressLabelFromPhotonFeatures(
        features,
        countryCode: countryCode,
      );
    } catch (_) {
      return null;
    }
  }

  static Future<void> _nominatimRequestQueue = Future<void>.value();
  static DateTime? _lastNominatimReverseRequestAt;

  static Future<String?> _nominatimReverseGeocode(
    LatLng point, {
    String? countryCode,
  }) async {
    final completer = Completer<void>();
    final previous = _nominatimRequestQueue;
    _nominatimRequestQueue = completer.future;
    await previous;
    try {
      final last = _lastNominatimReverseRequestAt;
      if (last != null) {
        final remaining = const Duration(milliseconds: 1100) -
            DateTime.now().difference(last);
        if (remaining > Duration.zero) await Future<void>.delayed(remaining);
      }
      _lastNominatimReverseRequestAt = DateTime.now();

      final uri = Uri.https('nominatim.openstreetmap.org', '/reverse', {
        'lat': point.latitude.toString(),
        'lon': point.longitude.toString(),
        'format': 'jsonv2',
        'zoom': '18',
        'addressdetails': '1',
      });
      final response = await routeHttpClient.get(
        uri,
        headers: const {
          'Accept': 'application/json',
          'Accept-Language': 'es',
          // The browser supplies its own Origin/Referer; native requests
          // can set the Express User-Agent required by the public geocoder.
          if (!kIsWeb) 'User-Agent': 'ExpressViajes/1.6.4 (https://expressviajes.online)',
        },
      ).timeout(const Duration(seconds: 4));
      if (response.statusCode != 200) return null;
      final decoded = jsonDecode(response.body);
      return expressAddressLabelFromNominatimPayload(
        decoded,
        countryCode: countryCode,
      );
    } catch (_) {
      return null;
    } finally {
      completer.complete();
    }
  }

  static final ValueNotifier<ExpressMapQuotaState> quota =
      ValueNotifier<ExpressMapQuotaState>(
    const ExpressMapQuotaState.safeFallback(),
  );

  static final ValueNotifier<bool> useMapboxTiles =
      ValueNotifier<bool>(false);

  /// Atribución que sigue a las teselas en pantalla, no al valor objetivo.
  static final ValueNotifier<bool> attributionUsesMapbox =
      ValueNotifier<bool>(false);

  static final Map<String, _CachedRoute> _routeCache =
      <String, _CachedRoute>{};

  /// Borra rutas en memoria al cambiar de cuenta. La caché de teselas no
  /// contiene datos personales y se conserva.
  static void clearRouteMemory() {
    _routeCache.clear();
    _routeInFlight.clear();
  }

  // Peticiones de ruta en vuelo por clave: un doble toque o dos pantallas que
  // piden la misma ruta comparten una sola solicitud de red.
  static final Map<String, Future<ExpressMapRoute>> _routeInFlight =
      <String, Future<ExpressMapRoute>>{};

  /// Cliente HTTP de rutas. Solo las pruebas lo sustituyen.
  @visibleForTesting
  static http.Client routeHttpClient = http.Client();

  static DateTime? _directionsCircuitOpenUntil;
  static DateTime? _tilesCircuitOpenUntil;
  static Timer? _directionsCircuitTimer;
  static Timer? _tilesCircuitTimer;
  static int _consecutiveTileFailures = 0;
  static DateTime? _tileFailureWindowStart;

  // Parallel tile requests can fail in a single short network hiccup.
  // Three failures used to replace the ENTIRE map layer immediately.
  static const int mapboxTileFailureThreshold = 8;
  static const Duration mapboxTileFailureWindow =
      Duration(seconds: 30);


  static int _pendingDirectionsUnits = 0;
  static int _pendingStaticTileUnits = 0;
  static bool _usageFlushInFlight = false;
  static Timer? _usageFlushTimer;

  static bool get _directionsCircuitOpen {
    final until = _directionsCircuitOpenUntil;
    if (until == null) return false;
    if (DateTime.now().isBefore(until)) return true;
    _directionsCircuitOpenUntil = null;
    return false;
  }

  static bool get _tilesCircuitOpen {
    final until = _tilesCircuitOpenUntil;
    if (until == null) return false;
    if (DateTime.now().isBefore(until)) return true;
    _tilesCircuitOpenUntil = null;
    return false;
  }

  static bool get canUseMapboxDirections =>
      mapboxConfigured && quota.value.useMapbox && !_directionsCircuitOpen;

  static bool get canUseMapboxTiles =>
      mapboxConfigured && quota.value.useMapbox && !_tilesCircuitOpen;

  static String get primaryTileUrl =>
      tileUrlForToken(_mapboxToken);

  static String? get fallbackTileUrl =>
      mapboxConfigured && osmEnabled ? osmTileUrl : null;

  static String tileUrlForToken(String token) {
    final value = token.trim();
    final valid = value.startsWith('pk.');
    // Sin token válido solo se cae a OpenStreetMap si el respaldo está activo;
    // nunca se mete en la URL un token que no sea público (pk.).
    if (!valid && osmEnabled) return osmTileUrl;
    return 'https://api.mapbox.com/styles/v1/mapbox/streets-v12/tiles/512/{z}/{x}/{y}{r}'
        '?access_token=${Uri.encodeQueryComponent(valid ? value : '')}';
  }

  static String? fallbackTileUrlForToken(String token) =>
      token.trim().startsWith('pk.') ? osmTileUrl : null;

  static String offlineTileCacheKey(String url) {
    try {
      final uri = Uri.parse(url);
      final query = Map<String, String>.from(uri.queryParameters)
        ..remove('access_token');
      final sanitized = uri.replace(
        query: query.isEmpty ? '' : Uri(queryParameters: query).query,
      );
      return BuiltInMapCachingProvider.uuidTileKeyGenerator(
        sanitized.toString(),
      );
    } catch (_) {
      return BuiltInMapCachingProvider.uuidTileKeyGenerator(url);
    }
  }

  // Envuelve la caché de flutter_map: si no responde, los mosaicos se piden a
  // la red en lugar de quedarse en blanco sin aviso.
  static final MapCachingProvider offlineTileCache = ExpressSafeTileCache(
    open: () async => BuiltInMapCachingProvider.getOrCreateInstance(
      maxCacheSize: offlineTileCacheMaxBytes,
      overrideFreshAge: offlineTileFreshAge,
      tileKeyGenerator: offlineTileCacheKey,
    ),
  );

  static void _syncEffectiveTileProvider() {
    final next = canUseMapboxTiles;
    if (useMapboxTiles.value != next) {
      useMapboxTiles.value = next;
    }
  }

  static Future<void> _cacheQuotaState(Map<String, dynamic> row) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _quotaCacheKey,
        jsonEncode(<String, dynamic>{
          'saved_at': DateTime.now().toUtc().toIso8601String(),
          'state': row,
        }),
      );
    } catch (_) {}
  }

  static Future<Map<String, dynamic>?> _readCachedQuotaState() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_quotaCacheKey);
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final savedAt =
          DateTime.tryParse(decoded['saved_at']?.toString() ?? '')?.toUtc();
      final state = decoded['state'];
      if (savedAt == null ||
          state is! Map ||
          DateTime.now().toUtc().difference(savedAt) >
              const Duration(hours: 24)) {
        return null;
      }

      final row = Map<String, dynamic>.from(state);
      final periodEnd =
          DateTime.tryParse(row['period_end']?.toString() ?? '')?.toUtc();
      if (periodEnd != null &&
          DateTime.now().toUtc().isAfter(
                periodEnd.add(const Duration(days: 1)),
              )) {
        return null;
      }
      return row;
    } catch (_) {
      return null;
    }
  }

  static void _applyQuotaState(
    Map<String, dynamic> row, {
    bool persist = true,
  }) {
    quota.value = ExpressMapQuotaState.fromMap(row);
    _syncEffectiveTileProvider();
    if (persist) {
      unawaited(_cacheQuotaState(row));
    }
  }

  static const String _vectorFlagKey = 'express_vector_map_enabled_v1';

  /// Interruptor del panel para el mapa vectorial (web y Android). Se lee del
  /// valor guardado en el equipo para que el mapa no cambie de estilo a
  /// mitad de carga, y se actualiza con el valor del servidor.
  static final ValueNotifier<bool> vectorMapEnabled =
      ValueNotifier<bool>(false);

  /// Verdadero si el mapa vectorial no cargó (error o demasiado lento): todas
  /// las capas caen al raster en vez de quedar en blanco.
  static final ValueNotifier<bool> vectorMapFailed = ValueNotifier<bool>(false);

  static Timer? _vectorRetryTimer;

  /// La caída al raster no es definitiva: se reintenta el vectorial a los 2
  /// minutos o en cuanto cambie el interruptor del panel.
  static void noteVectorMapFailed() {
    if (!vectorMapFailed.value) vectorMapFailed.value = true;
    _vectorRetryTimer?.cancel();
    _vectorRetryTimer = Timer(const Duration(minutes: 2), resetVectorMapFailed);
  }

  static void resetVectorMapFailed() {
    _vectorRetryTimer?.cancel();
    _vectorRetryTimer = null;
    if (vectorMapFailed.value) vectorMapFailed.value = false;
  }

  /// Cambia cuando puede cambiar qué mapa base se ve en Android.
  static final Listenable basemapChanges = Listenable.merge([
    vectorMapEnabled,
    useMapboxTiles,
    vectorMapFailed,
  ]);

  /// En Android: se dibuja el vectorial. Si la cuota o el cortacircuitos de
  /// Mapbox quitan Mapbox, se vuelve a las teselas de siempre.
  static bool get androidVectorActive =>
      vectorMapEnabled.value &&
      !vectorMapFailed.value &&
      useMapboxTiles.value &&
      publicTokenForVectorMap.isNotEmpty;

  /// El mapa base visible es el del SDK nativo de Mapbox.
  static bool get nativeBasemapVisible =>
      expressNativeVectorSupported &&
      expressMapboxNativeSupported &&
      androidVectorActive;

  /// Color de fondo del estilo vigente (claro, oscuro raster u oscuro vectorial).
  static Color mapBackground(bool dark, {bool night = false}) {
    if (night) return expressNightLand;
    if (!dark) return const Color(0xFFF2EFE9);
    final vector = vectorMapEnabled.value &&
        !vectorMapFailed.value &&
        publicTokenForVectorMap.isNotEmpty;
    return vector ? const Color(0xFF17233A) : const Color(0xFF14161A);
  }

  /// Lee el último valor guardado del interruptor vectorial. Se llama antes de
  /// `runApp` para que el primer mapa ya nazca con el estilo correcto y no se
  /// monte primero el raster y luego se cambie (cuadrícula al abrir).
  static Future<void> primeVectorMapFlag() async {
    if (!(vectorBasemapSupported || expressNativeVectorSupported) ||
        publicTokenForVectorMap.isEmpty) {
      return;
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(_vectorFlagKey) == true && !vectorMapEnabled.value) {
        vectorMapEnabled.value = true;
      }
    } catch (_) {}
  }

  static Future<void> refreshVectorMapFlag() async {
    if (!(vectorBasemapSupported || expressNativeVectorSupported) ||
        publicTokenForVectorMap.isEmpty) {
      return;
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(_vectorFlagKey) == true && !vectorMapEnabled.value) {
        vectorMapEnabled.value = true;
      }
      final config = await supabase.rpc('app_runtime_config');
      final settings = config is Map ? config['settings'] : null;
      final on = settings is Map &&
          settings['driver_vector_map_test_enabled'] == true;
      await prefs.setBool(_vectorFlagKey, on);
      if (vectorMapEnabled.value != on) {
        resetVectorMapFailed();
        vectorMapEnabled.value = on;
      }
    } catch (_) {}
  }

  static Future<void> initializeQuotaGuard() async {
    unawaited(refreshVectorMapFlag());
    await refreshQuotaState();
  }

  static Future<void> refreshQuotaState() async {
    if (!mapboxConfigured || supabase.auth.currentUser == null) {
      quota.value = const ExpressMapQuotaState.safeFallback();
      _syncEffectiveTileProvider();
      return;
    }

    // Restore a recent decision before waiting for a backend round-trip.
    // Otherwise every app open starts on OSM, then destroys those tiles
    // and paints a blank Mapbox layer when the quota RPC finishes.
    final cached = await _readCachedQuotaState();
    if (cached != null && !quota.value.loaded) {
      _applyQuotaState(cached, persist: false);
    }

    try {
      final raw = await supabase.rpc(
        'mapbox_quota_state',
        params: {'p_channel': ExpressRuntimeChannel.name},
      );
      if (raw is Map) {
        _applyQuotaState(Map<String, dynamic>.from(raw));
        return;
      }
    } catch (_) {
      // Offline/backend unavailable: reuse only a recent quota decision.
    }

    // On a temporary network failure keep the already valid map provider.
    // Switching to OSM just because a quota refresh failed caused flicker.
    if (quota.value.loaded) return;
    if (cached != null) {
      _applyQuotaState(cached, persist: false);
      return;
    }

    quota.value = const ExpressMapQuotaState.safeFallback();
    _syncEffectiveTileProvider();
  }

  static void _openDirectionsCircuit(Duration duration) {
    _directionsCircuitOpenUntil = DateTime.now().add(duration);
    _directionsCircuitTimer?.cancel();
    _directionsCircuitTimer = Timer(duration, () {
      _directionsCircuitOpenUntil = null;
    });
  }

  static void _openTilesCircuit(Duration duration) {
    _tilesCircuitOpenUntil = DateTime.now().add(duration);
    _tilesCircuitTimer?.cancel();
    _syncEffectiveTileProvider();
    _tilesCircuitTimer = Timer(duration, () {
      _tilesCircuitOpenUntil = null;
      _consecutiveTileFailures = 0;
      _tileFailureWindowStart = null;
      _syncEffectiveTileProvider();
    });
  }

  static void noteMapboxTileFailure() {
    final now = DateTime.now();
    if (_tileFailureWindowStart == null ||
        now.difference(_tileFailureWindowStart!) > mapboxTileFailureWindow) {
      _tileFailureWindowStart = now;
      _consecutiveTileFailures = 0;
    }
    ++_consecutiveTileFailures;
    if (_consecutiveTileFailures >= mapboxTileFailureThreshold) {
      _consecutiveTileFailures = 0;
      _tileFailureWindowStart = null;
      _openTilesCircuit(const Duration(minutes: 2));
    }
  }

  static void noteMapboxTileSuccess() {
    _consecutiveTileFailures = 0;
    _tileFailureWindowStart = null;
  }

  static void noteMapboxDirectionRequest() {
    if (!canUseMapboxDirections) return;
    _pendingDirectionsUnits += 1;
    _scheduleUsageFlush();
  }

  static void noteMapboxStaticTileRequest() {
    if (!canUseMapboxTiles) return;
    _pendingStaticTileUnits += 1;
    _scheduleUsageFlush();
  }

  static void _scheduleUsageFlush() {
    if (_pendingDirectionsUnits >= 5 || _pendingStaticTileUnits >= 32) {
      unawaited(flushPendingUsage());
      return;
    }

    _usageFlushTimer ??= Timer(const Duration(seconds: 15), () {
      _usageFlushTimer = null;
      unawaited(flushPendingUsage());
    });
  }

  static Future<void> flushPendingUsage() async {
    if (_usageFlushInFlight || supabase.auth.currentUser == null) return;
    if (_pendingDirectionsUnits <= 0 && _pendingStaticTileUnits <= 0) return;

    _usageFlushInFlight = true;
    _usageFlushTimer?.cancel();
    _usageFlushTimer = null;

    final directions = _pendingDirectionsUnits.clamp(0, 20).toInt();
    final tiles = _pendingStaticTileUnits.clamp(0, 250).toInt();
    _pendingDirectionsUnits -= directions;
    _pendingStaticTileUnits -= tiles;

    try {
      final raw = await supabase.rpc(
        'record_mapbox_usage',
        params: {
          'p_channel': ExpressRuntimeChannel.name,
          'p_directions_units': directions,
          'p_static_tiles_units': tiles,
        },
      );
      if (raw is Map) {
        _applyQuotaState(Map<String, dynamic>.from(raw));
      }
    } catch (_) {
      // Restoring the batch is conservative. A lost response after a committed
      // RPC can over-count on retry, which only makes fallback happen earlier.
      _pendingDirectionsUnits += directions;
      _pendingStaticTileUnits += tiles;
    } finally {
      _usageFlushInFlight = false;
    }

    if (_pendingDirectionsUnits > 0 || _pendingStaticTileUnits > 0) {
      _scheduleUsageFlush();
    }
  }

  static String _routeCacheKey(LatLng from, LatLng to) {
    String f(double value) => value.toStringAsFixed(5);
    return '${f(from.latitude)},${f(from.longitude)}>'
        '${f(to.latitude)},${f(to.longitude)}';
  }

  static Future<ExpressMapRoute> drivingRoute({
    required LatLng from,
    required LatLng to,
  }) {
    final key = _routeCacheKey(from, to);
    final cached = _routeCache[key];
    if (cached != null &&
        DateTime.now().difference(cached.createdAt) <
            const Duration(minutes: 3)) {
      return Future<ExpressMapRoute>.value(cached.route);
    }

    final pending = _routeInFlight[key];
    if (pending != null) return pending;

    final request = _fetchDrivingRoute(key: key, from: from, to: to);
    _routeInFlight[key] = request;
    request.whenComplete(() {
      _routeInFlight.remove(key);
    }).ignore();
    return request;
  }

  static Future<ExpressMapRoute> _fetchDrivingRoute({
    required String key,
    required LatLng from,
    required LatLng to,
  }) async {
    ExpressMapRoute? route;
    if (canUseMapboxDirections) {
      route = await _mapboxRoute(from: from, to: to);
    }
    if (osmEnabled) route ??= await _osrmRoute(from: from, to: to);
    if (route == null) {
      // Línea recta solo para dibujar un trazo de respaldo. No se cachea: si se
      // guardara, ocultaría una ruta real que el servidor devuelva después.
      return ExpressMapRoute(
        points: <LatLng>[from, to],
        provider: 'direct',
      );
    }

    if (_routeCache.length > 96) {
      _routeCache.remove(_routeCache.keys.first);
    }
    _routeCache[key] = _CachedRoute(route, DateTime.now());
    return route;
  }

  /// Rutas con pasos, textos de giro y voz en español para la navegación del
  /// conductor (la principal primero y, si existe, una alternativa). Devuelve
  /// null si Mapbox no está disponible (sin cuota, sin conexión o apagado).
  static Future<List<Map<String, dynamic>>?> navigationRoutesJson({
    required LatLng from,
    required LatLng to,
  }) async {
    if (!canUseMapboxDirections) return null;
    noteMapboxDirectionRequest();
    try {
      final coordinates =
          '${from.longitude},${from.latitude};${to.longitude},${to.latitude}';
      final uri = Uri.parse(
        'https://api.mapbox.com/directions/v5/mapbox/driving-traffic/'
        '$coordinates',
      ).replace(
        queryParameters: <String, String>{
          'overview': 'full',
          'geometries': 'geojson',
          'steps': 'true',
          'alternatives': 'true',
          'banner_instructions': 'true',
          'voice_instructions': 'true',
          'language': 'es',
          'access_token': _mapboxToken.trim(),
        },
      );
      final response =
          await routeHttpClient.get(uri).timeout(const Duration(seconds: 6));
      if (response.statusCode == 429) {
        _openDirectionsCircuit(const Duration(minutes: 2));
        return null;
      }
      if (response.statusCode >= 500) {
        _openDirectionsCircuit(const Duration(seconds: 45));
        return null;
      }
      if (response.statusCode == 401 || response.statusCode == 403) {
        _openDirectionsCircuit(const Duration(minutes: 10));
        return null;
      }
      if (response.statusCode != 200) return null;
      final decoded = jsonDecode(response.body);
      if (decoded is! Map || decoded['routes'] is! List) return null;
      final routes = (decoded['routes'] as List)
          .whereType<Map>()
          .map((r) => Map<String, dynamic>.from(r))
          .toList();
      return routes.isEmpty ? null : routes;
    } on TimeoutException {
      return null;
    } catch (_) {
      return null;
    }
  }

  static Future<ExpressMapRoute?> _mapboxRoute({
    required LatLng from,
    required LatLng to,
  }) async {
    noteMapboxDirectionRequest();

    try {
      final coordinates =
          '${from.longitude},${from.latitude};${to.longitude},${to.latitude}';
      final uri = Uri.parse(
        'https://api.mapbox.com/directions/v5/mapbox/driving-traffic/'
        '$coordinates',
      ).replace(
        queryParameters: <String, String>{
          'overview': 'full',
          'geometries': 'geojson',
          'steps': 'false',
          'access_token': _mapboxToken.trim(),
        },
      );

      final response =
          await routeHttpClient.get(uri).timeout(const Duration(seconds: 4));
      if (response.statusCode == 429) {
        _openDirectionsCircuit(const Duration(minutes: 2));
        return null;
      }
      if (response.statusCode >= 500) {
        _openDirectionsCircuit(const Duration(seconds: 45));
        return null;
      }
      if (response.statusCode == 401 || response.statusCode == 403) {
        _openDirectionsCircuit(const Duration(minutes: 10));
        return null;
      }
      if (response.statusCode != 200) return null;

      final decoded = jsonDecode(response.body);
      if (decoded is! Map || decoded['routes'] is! List) return null;
      final routes = decoded['routes'] as List;
      if (routes.isEmpty || routes.first is! Map) return null;
      final first = Map<String, dynamic>.from(routes.first as Map);
      final geometry = first['geometry'];
      if (geometry is! Map || geometry['coordinates'] is! List) return null;

      final points = _decodeGeoJsonCoordinates(geometry['coordinates'] as List);
      if (points.length < 2) return null;

      return ExpressMapRoute(
        points: points,
        distanceMeters: (first['distance'] as num?)?.toDouble(),
        durationSeconds: (first['duration'] as num?)?.toDouble(),
        provider: 'mapbox',
      );
    } on TimeoutException {
      _openDirectionsCircuit(const Duration(seconds: 45));
      return null;
    } catch (_) {
      _openDirectionsCircuit(const Duration(seconds: 30));
      return null;
    }
  }

  static Future<ExpressMapRoute?> _osrmRoute({
    required LatLng from,
    required LatLng to,
  }) async {
    try {
      final uri = Uri.parse(
        'https://router.project-osrm.org/route/v1/driving/'
        '${from.longitude},${from.latitude};'
        '${to.longitude},${to.latitude}'
        '?overview=full&geometries=geojson',
      );
      final response =
          await routeHttpClient.get(uri).timeout(const Duration(seconds: 4));
      if (response.statusCode != 200) return null;

      final decoded = jsonDecode(response.body);
      if (decoded is! Map || decoded['routes'] is! List) return null;
      final routes = decoded['routes'] as List;
      if (routes.isEmpty || routes.first is! Map) return null;
      final first = Map<String, dynamic>.from(routes.first as Map);
      final geometry = first['geometry'];
      if (geometry is! Map || geometry['coordinates'] is! List) return null;

      final points = _decodeGeoJsonCoordinates(geometry['coordinates'] as List);
      if (points.length < 2) return null;

      return ExpressMapRoute(
        points: points,
        distanceMeters: (first['distance'] as num?)?.toDouble(),
        durationSeconds: (first['duration'] as num?)?.toDouble(),
        provider: 'osrm',
      );
    } catch (_) {
      return null;
    }
  }

  static List<LatLng> _decodeGeoJsonCoordinates(List rawCoordinates) {
    final points = <LatLng>[];
    for (final raw in rawCoordinates) {
      if (raw is! List || raw.length < 2) continue;
      final lng = (raw[0] as num?)?.toDouble();
      final lat = (raw[1] as num?)?.toDouble();
      if (lat == null || lng == null) continue;
      if (!lat.isFinite ||
          !lng.isFinite ||
          lat < -90 ||
          lat > 90 ||
          lng < -180 ||
          lng > 180) {
        continue;
      }
      points.add(LatLng(lat, lng));
    }
    return points;
  }
}

String? expressAddressLabelFromPhotonFeatures(
  Object? rawFeatures, {
  String? countryCode,
}) {
  if (rawFeatures is! List) return null;
  final expectedCountry = countryCode?.trim().toUpperCase();
  String? bestLabel;
  var bestScore = -1;

  for (final feature in rawFeatures.whereType<Map>()) {
    final properties = feature['properties'];
    if (properties is! Map) continue;
    final resultCountry = properties['countrycode']?.toString().toUpperCase();
    if (expectedCountry != null &&
        expectedCountry.length == 2 &&
        resultCountry != null &&
        resultCountry != expectedCountry) {
      continue;
    }

    String? cleanPart(Object? raw) {
      final value = raw?.toString().trim();
      return value == null ||
              value.isEmpty ||
              isExpressPlaceholderAddress(value)
          ? null
          : value;
    }

    final name = cleanPart(properties['name']);
    final houseNumber = cleanPart(properties['housenumber']);
    final street = cleanPart(properties['street'] ?? properties['road']);
    final addressLine = [houseNumber, street]
        .whereType<String>()
        .toSet()
        .join(' ');
    final locality = <String>[];
    for (final key in [
      'neighbourhood',
      'neighborhood',
      'suburb',
      'city',
      'town',
      'village',
      'locality',
      'district',
      'county',
      'state',
      'country',
    ]) {
      final part = cleanPart(properties[key]);
      if (part != null) locality.add(part);
    }

    final parts = <String>[];
    if (name != null) parts.add(name);
    if (addressLine.isNotEmpty &&
        !parts.any((part) => part.toLowerCase() == addressLine.toLowerCase())) {
      parts.add(addressLine);
    }
    for (final part in locality) {
      if (!parts.any(
          (existing) => existing.toLowerCase() == part.toLowerCase())) {
        parts.add(part);
      }
    }
    if (parts.isEmpty) continue;

    final score = (addressLine.isNotEmpty ? 100 : 0) +
        (name != null ? 40 : 0) +
        (locality.isNotEmpty ? 20 : 0);
    if (score > bestScore) {
      bestScore = score;
      bestLabel = parts.join(', ');
    }
  }
  return bestLabel;
}

String? expressAddressLabelFromNominatimPayload(
  Object? payload, {
  String? countryCode,
}) {
  if (payload is! Map) return null;
  final address = payload['address'];
  if (address is! Map) return null;

  final expectedCountry = countryCode?.trim().toUpperCase();
  final resultCountry = address['country_code']?.toString().toUpperCase();
  if (expectedCountry != null &&
      expectedCountry.length == 2 &&
      resultCountry != null &&
      resultCountry != expectedCountry) {
    return null;
  }

  String? cleanPart(Object? raw) {
    final value = raw?.toString().trim();
    return value == null ||
            value.isEmpty ||
            isExpressPlaceholderAddress(value)
        ? null
        : value;
  }

  final houseNumber = cleanPart(address['house_number']);
  final street = cleanPart(
    address['road'] ??
        address['pedestrian'] ??
        address['residential'] ??
        address['footway'] ??
        address['path'] ??
        address['cycleway'],
  );
  final streetAddress = [houseNumber, street]
      .whereType<String>()
      .toSet()
      .join(' ');
  final parts = <String>[];
  if (streetAddress.isNotEmpty) parts.add(streetAddress);
  for (final key in [
    'neighbourhood',
    'suburb',
    'city_district',
    'city',
    'town',
    'village',
    'municipality',
    'county',
    'state',
    'country',
  ]) {
    final part = cleanPart(address[key]);
    if (part != null &&
        !parts.any(
          (existing) => existing.toLowerCase() == part.toLowerCase(),
        )) {
      parts.add(part);
    }
  }

  if (parts.isNotEmpty) return parts.join(', ');
  final displayName = cleanPart(payload['display_name']);
  return displayName;
}

bool isExpressPlaceholderAddress(Object? value) {
  final text = value?.toString().trim().toLowerCase() ?? '';
  return text.isEmpty ||
      text == 'origen' ||
      text == 'destino' ||
      text == 'origen no disponible' ||
      text == 'destino no disponible' ||
      text == 'ubicación seleccionada' ||
      text == 'ubicacion seleccionada' ||
      text.startsWith('ubicación seleccionada ·') ||
      text.startsWith('ubicacion seleccionada ·') ||
      text == 'punto seleccionado' ||
      text == 'punto marcado en el mapa' ||
      text.startsWith('punto seleccionado ·') ||
      text == 'mi ubicación' ||
      text == 'mi ubicacion' ||
      text == 'mi ubicación actual' ||
      text == 'mi ubicacion actual' ||
      text == 'ubicación actual' ||
      text == 'ubicacion actual' ||
      text == 'selecciona dónde te encuentras' ||
      text == 'selecciona donde te encuentras' ||
      text.contains('buscando dirección') ||
      text.contains('buscando direccion') ||
      text.contains('ajustando ubicación') ||
      text.contains('ajustando ubicacion');
}

Future<bool> resolveExpressRouteAddressLabels(
  Map<String, dynamic> route, {
  String pickupAddressKey = 'pickup_address',
  String pickupLatitudeKey = 'pickup_latitude',
  String pickupLongitudeKey = 'pickup_longitude',
  String destinationAddressKey = 'destination_address',
  String destinationLatitudeKey = 'destination_latitude',
  String destinationLongitudeKey = 'destination_longitude',
}) async {
  final lookups = <Future<(String, String?)>>[];
  void addLookup(String addressKey, String latitudeKey, String longitudeKey) {
    if (!isExpressPlaceholderAddress(route[addressKey])) return;
    final latitude = route[latitudeKey];
    final longitude = route[longitudeKey];
    final lat = latitude is num ? latitude.toDouble() :
        double.tryParse(latitude?.toString() ?? '');
    final lng = longitude is num ? longitude.toDouble() :
        double.tryParse(longitude?.toString() ?? '');
    if (lat == null || lng == null) return;
    lookups.add(ExpressMapProvider.reverseGeocodeLocationLabelCached(
      point: LatLng(lat, lng),
    ).then((label) => (addressKey, label)));
  }

  addLookup(pickupAddressKey, pickupLatitudeKey, pickupLongitudeKey);
  addLookup(
    destinationAddressKey,
    destinationLatitudeKey,
    destinationLongitudeKey,
  );
  if (lookups.isEmpty) return false;

  var changed = false;
  for (final (key, label) in await Future.wait(lookups)) {
    if (label == null || label.isEmpty) continue;
    route[key] = label;
    changed = true;
  }
  return changed;
}

class _MapboxCountingHttpClient extends http.BaseClient {
  // EXPRESS_DIAG temporal: contador de peticiones de tesela, sin URL.
  static int _diagSends = 0;
  final http.Client _inner;

  _MapboxCountingHttpClient(this._inner);

  bool _isMapboxStaticTile(Uri uri) =>
      uri.host == 'api.mapbox.com' &&
      uri.path.contains('/styles/v1/') &&
      uri.path.contains('/tiles/');

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    _diagSends++;
    if (_diagSends <= 3 || _diagSends % 25 == 0) {
      debugPrint('[EXPRESS_DIAG] tile_http_send n=$_diagSends');
    }
    final counted = _isMapboxStaticTile(request.url);
    if (counted) {
      ExpressMapProvider.noteMapboxStaticTileRequest();
    }

    try {
      final response = await _inner.send(request);
      // EXPRESS_DIAG temporal: solo códigos de error, sin URL.
      if (response.statusCode >= 400) {
        debugPrint('[EXPRESS_DIAG] tile_http status=${response.statusCode} counted=$counted');
      }
      if (counted) {
        if (response.statusCode >= 200 && response.statusCode < 400) {
          ExpressMapProvider.noteMapboxTileSuccess();
        } else if (response.statusCode == 401 ||
            response.statusCode == 403 ||
            response.statusCode == 429 ||
            response.statusCode >= 500) {
          ExpressMapProvider.noteMapboxTileFailure();
        }
      }
      return response;
    } catch (error) {
      // EXPRESS_DIAG temporal: NetworkTileProvider silencia la excepción y
      // deja una tesela transparente; aquí queda constancia del tipo.
      debugPrint('[EXPRESS_DIAG] tile_http_error ${error.runtimeType}');
      // A missing network connection is not a Mapbox service failure. Keeping
      // the Mapbox provider selected lets NetworkTileProvider serve the
      // persistent tile cache instead of switching the whole map to OSM.
      rethrow;
    }
  }

  @override
  void close() {
    _inner.close();
  }
}

/// Capa base de todos los mapas. Con el interruptor del panel «Prueba: mapa
/// vectorial» encendido dibuja el mapa vectorial: en web con Mapbox GL y en
/// Android con teselas vectoriales de Mapbox. Con el interruptor apagado, sin
/// token, sin cuota de Mapbox o si el vectorial falla, usa las teselas de
/// siempre.
class ExpressBaseTileLayer extends StatelessWidget {
  final TileBuilder? tileBuilder;

  const ExpressBaseTileLayer({
    super.key,
    this.tileBuilder,
  });

  @override
  Widget build(BuildContext context) {
    final night = ExpressNightBasemap.of(context);
    // En «Noche» las teselas se tiñen como capa completa (express_night_map).
    final tileBuilder = night ? null : this.tileBuilder;
    if (expressNativeVectorSupported) {
      // Mismo criterio de oscuro que el mapa de teselas (quien pasa
      // tileBuilder ya decidió que es oscuro) y que el tema de la app.
      final dark = night ||
          tileBuilder != null ||
          Theme.of(context).brightness == Brightness.dark;
      return ListenableBuilder(
        listenable: ExpressMapProvider.basemapChanges,
        builder: (context, _) {
          final raster =
              _RasterTileLayer(tileBuilder: tileBuilder, night: night);
          // Sin vectorial: teselas de siempre (que caen a OpenStreetMap).
          if (!ExpressMapProvider.androidVectorActive) return raster;
          // Android: SDK oficial de Mapbox, igual que la web. Otros destinos
          // nativos siguen con el paquete de teselas vectoriales.
          if (expressMapboxNativeSupported) {
            // Fondo del estilo mientras Mapbox carga: sin cuadrícula.
            return ColoredBox(
              color: night
                  ? expressNightLand
                  : dark
                      ? const Color(0xFF17233A)
                      : const Color(0xFFF2EFE9),
              child: _ExpressMapboxNativeLayer(dark: dark, night: night),
            );
          }
          return _ExpressNativeVectorScope(
              dark: dark, night: night, fallback: raster);
        },
      );
    }
    if (!vectorBasemapSupported) {
      return _RasterTileLayer(tileBuilder: tileBuilder, night: night);
    }
    return ListenableBuilder(
      listenable: Listenable.merge([
        ExpressMapProvider.vectorMapEnabled,
        ExpressMapProvider.vectorMapFailed,
      ]),
      builder: (context, _) => ExpressMapProvider.vectorMapEnabled.value &&
              !ExpressMapProvider.vectorMapFailed.value
          ? const _ExpressVectorLayer()
          : _RasterTileLayer(tileBuilder: tileBuilder, night: night),
    );
  }
}

/// Mapa oficial de Mapbox (SDK nativo) detrás de flutter_map, con la cámara
/// sincronizada. Va como hijo de FlutterMap, así que se redibuja con cada
/// cambio de cámara, igual que el mapa vectorial de la web.
class _ExpressMapboxNativeLayer extends StatefulWidget {
  const _ExpressMapboxNativeLayer({required this.dark, this.night = false});

  final bool dark;
  final bool night;

  @override
  State<_ExpressMapboxNativeLayer> createState() =>
      _ExpressMapboxNativeLayerState();
}

class _ExpressMapboxNativeLayerState extends State<_ExpressMapboxNativeLayer> {
  @override
  void initState() {
    super.initState();
    // Se ve la atribución de Mapbox de la propia app.
    scheduleMicrotask(() {
      ExpressMapProvider.attributionUsesMapbox.value = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final camera = MapCamera.of(context);
    return ExpressMapboxNativeBasemap(
      token: ExpressMapProvider.publicTokenForVectorMap,
      dark: widget.dark,
      night: widget.night,
      latitude: camera.center.latitude,
      longitude: camera.center.longitude,
      zoom: camera.zoom,
      rotation: camera.rotation,
      onFailed: ExpressMapProvider.noteVectorMapFailed,
    );
  }
}

/// Mapa vectorial de Android dentro de flutter_map. Cuenta cada tesela en la
/// cuota de Mapbox y avisa al cortacircuitos si Mapbox falla.
class _ExpressNativeVectorScope extends StatefulWidget {
  const _ExpressNativeVectorScope({
    required this.dark,
    this.night = false,
    required this.fallback,
  });

  final bool dark;
  final bool night;
  final Widget fallback;

  @override
  State<_ExpressNativeVectorScope> createState() =>
      _ExpressNativeVectorScopeState();
}

class _ExpressNativeVectorScopeState extends State<_ExpressNativeVectorScope> {
  @override
  void initState() {
    super.initState();
    // La capa de teselas normales fija este aviso; con el vectorial hay que
    // hacerlo aquí para que se vea la atribución de Mapbox.
    scheduleMicrotask(() {
      ExpressMapProvider.attributionUsesMapbox.value = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    return ExpressNativeVectorTileLayer(
      token: ExpressMapProvider.publicTokenForVectorMap,
      dark: widget.dark,
      night: widget.night,
      fallback: widget.fallback,
      onTileRequest: ExpressMapProvider.noteMapboxStaticTileRequest,
      onTileSuccess: ExpressMapProvider.noteMapboxTileSuccess,
      onTileFailure: ExpressMapProvider.noteMapboxTileFailure,
    );
  }
}

/// Mapa vectorial detrás de flutter_map, con la cámara sincronizada. Va como
/// hijo de FlutterMap, así que se redibuja con cada cambio de cámara.
class _ExpressVectorLayer extends StatefulWidget {
  const _ExpressVectorLayer();

  @override
  State<_ExpressVectorLayer> createState() => _ExpressVectorLayerState();
}

class _ExpressVectorLayerState extends State<_ExpressVectorLayer> {
  final VectorBasemapController _controller = VectorBasemapController();

  @override
  Widget build(BuildContext context) {
    final camera = MapCamera.of(context);
    _controller.move(
      camera.center.latitude,
      camera.center.longitude,
      camera.zoom,
      rotation: camera.rotation,
    );
    final night = ExpressNightBasemap.of(context);
    final dark = night || Theme.of(context).brightness == Brightness.dark;
    // Mismo fondo que el estilo (paintDark en index.html): mientras Mapbox GL
    // carga no se ve una cuadrícula ni blanco, igual que la capa raster.
    return ColoredBox(
      color: night
          ? expressNightLand
          : dark
              ? const Color(0xFF17233A)
              : const Color(0xFFF2EFE9),
      child: ExpressVectorBasemap(
        controller: _controller,
        token: ExpressMapProvider.publicTokenForVectorMap,
        dark: dark,
        night: night,
        latitude: camera.center.latitude,
        longitude: camera.center.longitude,
        zoom: camera.zoom,
        rotation: camera.rotation,
        onFailed: ExpressMapProvider.noteVectorMapFailed,
      ),
    );
  }
}

class _RasterTileLayer extends StatefulWidget {
  final TileBuilder? tileBuilder;

  final bool night;

  const _RasterTileLayer({this.tileBuilder, this.night = false});

  @override
  State<_RasterTileLayer> createState() => _ExpressBaseTileLayerState();
}

class _TileLayerSpec {
  const _TileLayerSpec({
    required this.mapbox,
    required this.generation,
    required this.provider,
  });

  final bool mapbox;
  final int generation;
  final ExpressHandoverTileProvider provider;
}

class _ExpressBaseTileLayerState extends State<_RasterTileLayer> {
  // Mantiene visible el mapa anterior hasta que la nueva fuente entrega su
  // primer mosaico real. No hay temporizador ni retirada a ciegas: el mapa
  // nunca se queda en blanco por un cambio de cuota o de fuente.
  final TileHandoverController _handover = TileHandoverController();
  _TileLayerSpec? _active;
  _TileLayerSpec? _outgoing;
  bool _built = false;

  @override
  void initState() {
    super.initState();
    _handover.addListener(_onHandoverChanged);
    ExpressMapProvider.useMapboxTiles.addListener(_onModeChanged);
    _onModeChanged();
  }

  @override
  void dispose() {
    _coldStartTimer?.cancel();
    ExpressMapProvider.useMapboxTiles.removeListener(_onModeChanged);
    _handover.removeListener(_onHandoverChanged);
    _handover.dispose();
    unawaited(ExpressMapProvider.flushPendingUsage());
    super.dispose();
  }

  // Respaldo local a OSM cuando Mapbox no entrega ninguna tesela en un
  // arranque en frío. Se limpia cuando cambia la decisión de cuota.
  bool _osmFallback = false;
  Timer? _coldStartTimer;
  int _lastRealGeneration = -1;

  void _onModeChanged() {
    _osmFallback = false;
    _applyMode(
      !ExpressMapProvider.osmEnabled || ExpressMapProvider.useMapboxTiles.value,
    );
  }

  void _applyMode(bool requestedMapbox) {
    final mapbox = requestedMapbox && !_osmFallback;
    final previous = _active;
    final generation = _handover.begin(mapbox);
    // EXPRESS_DIAG temporal: sin URL, token ni coordenadas.
    debugPrint('[EXPRESS_DIAG] tile_layer_apply mapbox=$mapbox generation=$generation previous=${previous != null} pending=${_handover.handoverPending}');
    if (generation == null) return;
    _coldStartTimer?.cancel();
    _coldStartTimer = null;

    // La capa saliente deja de pedir teselas, pero conserva las ya visibles.
    if (previous != null) previous.provider.freeze();
    _outgoing ??= previous;
    _active = _TileLayerSpec(
      mapbox: mapbox,
      generation: generation,
      provider: _newTileProvider(mapbox: mapbox, generation: generation),
    );
    if (_built) setState(() {});
    if (mapbox && _outgoing == null && !ExpressMapProvider.osmEnabled) {
      _scheduleMapboxRetry(generation, 1);
    }
    if (mapbox && _outgoing == null && ExpressMapProvider.osmEnabled) {
      _coldStartTimer = Timer(mapboxColdStartFallbackDelay, () {
        if (!mounted) return;
        if (!coldStartNeedsOsmFallback(
          mapboxActive: true,
          outgoingVisible: _outgoing != null,
          realTileSeen: _lastRealGeneration == generation,
        )) {
          return;
        }
        _osmFallback = true;
        // La capa de Mapbox nunca se mostró: se descarta sin relevo.
        final fallbackGeneration = _handover.beginWithoutOutgoing(false);
        _active = _TileLayerSpec(
          mapbox: false,
          generation: fallbackGeneration,
          provider: _newTileProvider(
            mapbox: false,
            generation: fallbackGeneration,
          ),
        );
        _outgoing = null;
        setState(() {});
      });
    }
  }

  // Solo Mapbox: si no llega ninguna tesela real (petición perdida, límite
  // de tasa momentáneo, red que se recupera), la capa se vuelve a crear con
  // un cliente nuevo en vez de dejar el mapa vacío. Reintenta con pausa
  // hasta que llegue la primera tesela.
  void _scheduleMapboxRetry(int generation, int attempt) {
    // Arranque en frío: si la primera petición se queda sin respuesta, la
    // capa se rehace pronto (antes esperaba 5 s y el mapa tardaba ~10 s).
    final delay = Duration(
      seconds: attempt <= 2 ? 2 : (attempt == 3 ? 4 : 8),
    );
    _coldStartTimer = Timer(delay, () {
      if (!mounted || ExpressMapProvider.osmEnabled) return;
      if (_active?.generation != generation) return;
      if (_lastRealGeneration == generation || _outgoing != null) return;
      final next = _handover.beginWithoutOutgoing(true);
      final old = _active;
      _active = _TileLayerSpec(
        mapbox: true,
        generation: next,
        provider: _newTileProvider(mapbox: true, generation: next),
      );
      old?.provider.freeze();
      setState(() {});
      _scheduleMapboxRetry(next, attempt + 1);
    });
  }

  ExpressHandoverTileProvider _newTileProvider({
    required bool mapbox,
    required int generation,
  }) {
    final countedClient = _MapboxCountingHttpClient(http.Client());
    // A brief 5xx from either tile host should not become a transparent tile.
    // 429 is deliberately excluded so we respect provider rate limits.
    final ownedClient = RetryClient(
      countedClient,
      retries: 2,
      when: (response) => const {500, 502, 503, 504}.contains(
        response.statusCode,
      ),
      whenError: (error, _) => error is http.ClientException,
      delay: (retryCount) => Duration(milliseconds: 400 * (retryCount + 1)),
    );
    final provider = ExpressHandoverTileProvider(
      httpClient: ownedClient,
      ownedClient: ownedClient,
      cachingProvider: ExpressMapProvider.offlineTileCache,
      onRealTile: () => _onRealTile(generation),
    );
    // Las capas de apoyo usan su propio proveedor sin dueño del cliente: así
    // desmontarlas al cambiar de zoom no cierra la red de la capa principal.
    provider.underlay = ExpressHandoverTileProvider(
      httpClient: ownedClient,
      cachingProvider: ExpressMapProvider.offlineTileCache,
    );
    return provider;
  }

  void _onRealTile(int generation) {
    _lastRealGeneration = generation;
    debugPrint('[EXPRESS_DIAG] tile_real generation=$generation');
    // La imagen puede resolverse de forma síncrona durante el build: se
    // difiere para no notificar cambios de estado dentro de la construcción.
    scheduleMicrotask(() {
      if (mounted) _handover.onRealTile(generation);
    });
  }

  void _onHandoverChanged() {
    final mapbox = _handover.attributionIsMapbox;
    scheduleMicrotask(() {
      ExpressMapProvider.attributionUsesMapbox.value = mapbox;
    });
    if (!_handover.handoverPending) _outgoing = null;
    if (_built && mounted) setState(() {});
  }

  // Capa de contexto: pocas teselas de zoom bajo, escaladas, que quedan
  // debajo de la capa real. Al alejar el mapa, la zona recién descubierta
  // muestra calles borrosas en vez de gris mientras llegan las teselas
  // nítidas. Nunca tapa nada: las teselas reales van encima.
  Widget _underlayLayer(
    BuildContext context,
    _TileLayerSpec spec, {
    required int nativeZoom,
    double? minZoom,
  }) {
    final mapbox = spec.mapbox;
    return TileLayer(
      key: ValueKey<String>('underlay-$nativeZoom-${spec.generation}'),
      minZoom: minZoom ?? 0,
      urlTemplate: mapbox
          ? ExpressMapProvider.primaryTileUrl
          : ExpressMapProvider.osmTileUrl,
      fallbackUrl: mapbox ? ExpressMapProvider.fallbackTileUrl : null,
      tileDimension: mapbox ? 512 : 256,
      zoomOffset: mapbox ? -1 : 0,
      retinaMode: false,
      minNativeZoom: nativeZoom,
      maxNativeZoom: nativeZoom,
      keepBuffer: 2,
      panBuffer: 0,
      tileDisplay: const TileDisplay.instantaneous(),
      tileProvider: spec.provider.underlay ?? spec.provider,
      tileBuilder: widget.tileBuilder,
      userAgentPackageName: 'com.express.usuario1',
      errorTileCallback: (_, __, ___) {},
    );
  }

  Widget _tileLayer(BuildContext context, _TileLayerSpec spec) {
    final mapbox = spec.mapbox;
    return TileLayer(
      key: ValueKey<String>('tiles-${spec.generation}'),
      urlTemplate: mapbox
          ? ExpressMapProvider.primaryTileUrl
          : ExpressMapProvider.osmTileUrl,
      // Mapbox can return a failed tile (shown by flutter_map as a large
      // grey tile with a diagonal cross) before its quota circuit switches
      // providers. Retry that same tile against OSM immediately so every
      // Express map, including checkout and order tracking, stays readable.
      fallbackUrl: mapbox ? ExpressMapProvider.fallbackTileUrl : null,
      tileDimension: mapbox ? 512 : 256,
      zoomOffset: mapbox ? -1 : 0,
      // Use Mapbox's native @2x images only on high density displays.
      // Never simulate Retina on OSM: that quadruples tile requests.
      retinaMode: mapbox && MediaQuery.devicePixelRatioOf(context) >= 1.5,
      maxNativeZoom: mapbox ? 22 : 19,
      keepBuffer: 5,
      panBuffer: 2,
      // Fade replacement tiles in while the previous zoom remains underneath.
      tileDisplay: const TileDisplay.fadeIn(
        duration: Duration(milliseconds: 90),
      ),
      tileProvider: spec.provider,
      tileBuilder: widget.tileBuilder,
      userAgentPackageName: 'com.express.usuario1',
      // HTTP status failures are classified in the counting client.
      // Generic tile errors are usually connectivity loss and must not
      // disable the cached Mapbox layer.
      errorTileCallback: (_, __, ___) {},
    );
  }

  // Al entrar o salir de «Noche» la capa cambia de padre sin perder teselas.
  final _tilesKey = GlobalKey();

  @override
  Widget build(BuildContext context) {
    _built = true;
    final outgoing = _outgoing;
    final active = _active!;
    final zoom = MapCamera.maybeOf(context)?.zoom ?? 15;
    final tiles = Stack(
      key: _tilesKey,
      children: <Widget>[
        // Color de calle en lugar del gris por defecto de flutter_map.
        Positioned.fill(
          child: ColoredBox(
            color: widget.tileBuilder == null
                ? const Color(0xFFF2EFE9)
                : const Color(0xFF14161A),
          ),
        ),
        // Tres niveles de contexto, cada uno solo dentro de su rango de zoom:
        // así ninguno se estira más de unas 11 veces y el texto nunca se ve
        // gigante y borroso (antes un nivel lejano se estiraba hasta 256 veces).
        // Dos niveles de contexto: uno amplio y uno medio que solo trabaja de
        // cerca, para que al alejar o mover nunca se vea gris ni demasiado
        // borroso mientras llegan las teselas nítidas. Se montan según el zoom
        // real de la cámara: `minZoom` de flutter_map no las apaga, y con el
        // mapa muy alejado pedían miles de teselas diminutas (el mapa quedaba
        // a medias).
        if (zoom >= 10 && zoom < 14.5)
          _underlayLayer(
            context,
            active,
            nativeZoom: active.mapbox ? 11 : 12,
          ),
        if (zoom >= 13 && zoom < 17.5)
          _underlayLayer(
            context,
            active,
            nativeZoom: active.mapbox ? 14 : 15,
          ),
        // Muy cerca: el siguiente nivel (calles) para que, mientras llegan las
        // teselas nítidas, el texto no se vea gigante y borroso.
        if (zoom >= 16)
          _underlayLayer(
            context,
            active,
            nativeZoom: active.mapbox ? 17 : 18,
          ),
        if (outgoing != null) _tileLayer(context, outgoing),
        _tileLayer(context, active),
      ],
    );
    return widget.night ? expressNightTiles(tiles) : tiles;
  }
}

class _CachedRoute {
  final ExpressMapRoute route;
  final DateTime createdAt;

  const _CachedRoute(this.route, this.createdAt);
}

class ExpressMapAttribution extends StatelessWidget {
  /// Una línea de texto chica, para mapas pequeños donde el logo y el botón
  /// taparían el mapa.
  final bool compact;

  const ExpressMapAttribution({super.key, this.compact = false});

  static final Uri _mapboxUri =
      Uri.parse('https://www.mapbox.com/about/maps');
  static final Uri _osmUri =
      Uri.parse('https://www.openstreetmap.org/copyright');
  static final Uri _feedbackUri =
      Uri.parse('https://apps.mapbox.com/feedback/');

  static Future<void> _open(Uri uri) async {
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Widget _compact(bool useMapbox) => Align(
        alignment: Alignment.bottomRight,
        child: GestureDetector(
          onTap: () => _open(useMapbox ? _mapboxUri : _osmUri),
          child: Container(
            color: const Color(0xB3FFFFFF),
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
            child: Text(
              useMapbox ? '© Mapbox © OpenStreetMap' : '© OpenStreetMap',
              style: const TextStyle(fontSize: 8, color: Color(0xFF4B5563)),
            ),
          ),
        ),
      );

  Widget _osmOnly() => RichAttributionWidget(
        attributions: [
          TextSourceAttribution(
            'OpenStreetMap contributors',
            onTap: () => _open(_osmUri),
          ),
        ],
      );

  Widget _mapbox() => RichAttributionWidget(
        permanentHeight: 34,
        attributions: [
          LogoSourceAttribution(
            Container(
              color: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
              child: Image.network(
                'https://cdn.prod.website-files.com/'
                '6050a76fa6a633d5d54ae714/'
                '657a891ba7274ba4f8b3a168_img-main-logo.png',
                fit: BoxFit.contain,
              ),
            ),
            height: 30,
            tooltip: 'Mapbox',
            onTap: () => _open(_mapboxUri),
          ),
          TextSourceAttribution(
            'Mapbox',
            onTap: () => _open(_mapboxUri),
          ),
          TextSourceAttribution(
            'OpenStreetMap',
            onTap: () => _open(_osmUri),
          ),
          TextSourceAttribution(
            'Improve this map',
            prependCopyright: false,
            onTap: () => _open(_feedbackUri),
          ),
        ],
      );

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: ExpressMapProvider.attributionUsesMapbox,
      builder: (context, useMapbox, _) => compact
          ? _compact(useMapbox)
          : useMapbox
          ? _mapbox()
          : _osmOnly(),
    );
  }
}
