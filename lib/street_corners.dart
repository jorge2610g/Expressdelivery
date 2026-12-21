import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

import 'map_provider.dart';

/// Esquinas (cruces de calles) cercanas a un punto, para que el punto de
/// recogida quede donde un vehículo sí puede detenerse.
class StreetCorners {
  StreetCorners._();

  static const Distance _distance = Distance();
  static final Map<String, List<LatLng>> _cache = {};

  /// Cruces a partir de la respuesta JSON de Overpass: nodos compartidos por
  /// dos o más calles distintas.
  static List<LatLng> parseCorners(Map<String, dynamic> json) {
    final elements = json['elements'];
    if (elements is! List) return const [];
    final coords = <int, LatLng>{};
    final uses = <int, Set<int>>{};
    for (final e in elements) {
      if (e is! Map) continue;
      final type = e['type'];
      final id = e['id'];
      if (id is! int) continue;
      if (type == 'node') {
        final lat = e['lat'];
        final lon = e['lon'];
        if (lat is num && lon is num) {
          coords[id] = LatLng(lat.toDouble(), lon.toDouble());
        }
      } else if (type == 'way') {
        final nodes = e['nodes'];
        if (nodes is! List) continue;
        for (final n in nodes) {
          if (n is int) uses.putIfAbsent(n, () => <int>{}).add(id);
        }
      }
    }
    final corners = <LatLng>[];
    uses.forEach((node, ways) {
      final point = coords[node];
      if (ways.length >= 2 && point != null) corners.add(point);
    });
    return corners;
  }

  /// La esquina más cercana a [point] dentro de [maxMeters], o null.
  static LatLng? nearest(
    LatLng point,
    List<LatLng> corners, {
    double maxMeters = 70,
  }) {
    LatLng? best;
    var bestDistance = maxMeters;
    for (final c in corners) {
      final d = _distance(point, c);
      if (d <= bestDistance) {
        bestDistance = d;
        best = c;
      }
    }
    return best;
  }

  /// Cruces en 200 m a la redonda. Devuelve lista vacía si falla la red.
  static Future<List<LatLng>> around(LatLng point) async {
    final key =
        '${point.latitude.toStringAsFixed(3)},'
        '${point.longitude.toStringAsFixed(3)}';
    final cached = _cache[key];
    if (cached != null) return cached;
    // Overpass es un servicio de OpenStreetMap: apagado con el resto del respaldo.
    if (!ExpressMapProvider.osmEnabled) return const [];
    try {
      final query =
          '[out:json][timeout:8];'
          'way(around:200,${point.latitude},${point.longitude})'
          '["highway"~"^(residential|tertiary|secondary|primary|trunk|unclassified|living_street)\$"];'
          'out body;>;out skel qt;';
      final response = await http
          .post(
            Uri.https('overpass-api.de', '/api/interpreter'),
            body: {'data': query},
          )
          .timeout(const Duration(seconds: 6));
      if (response.statusCode != 200) return const [];
      final json = jsonDecode(utf8.decode(response.bodyBytes));
      if (json is! Map<String, dynamic>) return const [];
      final corners = parseCorners(json);
      if (_cache.length > 40) _cache.clear();
      _cache[key] = corners;
      return corners;
    } catch (_) {
      return const [];
    }
  }
}

/// Límite del punto de abordaje respecto a su ancla (metros).
const double kPickupLimitMeters = 200;

/// Reglas del punto de abordaje, las mismas de la pantalla «Punto de
/// encuentro»: primero nunca queda a más de [kPickupLimitMeters] del [anchor] y
/// luego se pega a la esquina más cercana (hasta 70 m). Sin esquinas queda donde
/// está (o en el borde del límite si hubo que recortarlo).
LatLng snapPickupLatLng({
  required LatLng point,
  required LatLng anchor,
  required List<LatLng> corners,
}) {
  const distance = Distance();
  var p = point;
  var clamped = false;
  if (distance(anchor, p) > kPickupLimitMeters) {
    final bearing = distance.bearing(anchor, p);
    p = distance.offset(anchor, kPickupLimitMeters - 5, bearing);
    clamped = true;
  }
  final corner = StreetCorners.nearest(p, corners);
  return corner ?? (clamped ? p : point);
}

/// Punto de abordaje ajustado con las reglas de arriba, sin abrir pantalla.
/// Si no hay red, falla la consulta de calles o se agota el tiempo, devuelve
/// el punto original (como antes de existir el pegado automático).
Future<LatLng> snapPickupAutomatically(
  LatLng point, {
  Future<List<LatLng>> Function(LatLng point)? loadCorners,
  Duration timeout = const Duration(seconds: 4),
}) async {
  try {
    final corners =
        await (loadCorners ?? StreetCorners.around)(point).timeout(timeout);
    return snapPickupLatLng(point: point, anchor: point, corners: corners);
  } catch (_) {
    return point;
  }
}
