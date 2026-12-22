import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:vector_tile/vector_tile.dart';

import 'map_provider.dart';

/// Punto fijo de recogida: una esquina o la mitad de una cuadra.
class StreetPoint {
  final LatLng point;
  final bool corner;

  /// «Prat con Bolívar» o «Prat, entre Bolívar y Thompson». Null si Mapbox no
  /// tiene el nombre de la calle.
  final String? address;

  const StreetPoint(this.point, {required this.corner, this.address});

  String get kind => corner ? 'Esquina' : 'Mitad de cuadra';
}

/// Tramo de calle en metros, medido desde el punto de partida.
class StreetLine {
  final String name;
  final List<math.Point<double>> points;

  const StreetLine(this.name, this.points);
}

/// Puntos fijos de recogida cerca de un lugar: las esquinas y la mitad de cada
/// lado de la cuadra. Las calles salen del mapa de Mapbox y todo se calcula en
/// el momento, en el teléfono: no se guardan ni se mandan al servidor.
class StreetCorners {
  StreetCorners._();

  static const int _zoom = 16;
  static const double _earth = 6378137;

  // Más corta que esto, la cuadra no necesita el punto del medio.
  static const double _minBlock = 60;

  // Calles donde un vehículo puede detenerse: ni autopistas ni pasajes.
  static const Set<String> _drivable = {
    'street',
    'street_limited',
    'primary',
    'secondary',
    'tertiary',
    'trunk',
  };

  static const Distance _distance = Distance();
  static final Map<String, List<StreetPoint>> _cache = {};

  /// El punto fijo más cercano a [point], o null si no hay ninguno.
  static StreetPoint? nearest(LatLng point, List<StreetPoint> points) {
    StreetPoint? best;
    var bestDistance = double.infinity;
    for (final candidate in points) {
      final d = _distance(point, candidate.point);
      if (d < bestDistance) {
        bestDistance = d;
        best = candidate;
      }
    }
    return best;
  }

  /// Puntos a [radius] metros o menos. Lista vacía si no hay calles o falla la
  /// red: entonces la persona pone el punto a mano.
  static Future<List<StreetPoint>> around(
    LatLng center, {
    double radius = 200,
    http.Client? client,
    String? token,
  }) async {
    final key = '${center.latitude.toStringAsFixed(4)},'
        '${center.longitude.toStringAsFixed(4)}';
    final cached = _cache[key];
    if (cached != null) return cached;
    final access = token ??
        (ExpressMapProvider.canUseMapboxTiles
            ? ExpressMapProvider.publicTokenForVectorMap
            : '');
    if (access.isEmpty) return const [];
    final web = client ?? http.Client();
    try {
      // Un poco más lejos, para conocer las cuadras completas del borde.
      final tiles = _tilesAround(center, radius + 150);
      final streets = <StreetLine>[];
      await Future.wait([
        for (final (x, y) in tiles)
          () async {
            if (token == null) {
              ExpressMapProvider.noteMapboxStaticTileRequest();
            }
            final response = await web
                .get(Uri.https(
                  'api.mapbox.com',
                  '/v4/mapbox.mapbox-streets-v8/$_zoom/$x/$y.mvt',
                  {'access_token': access},
                ))
                .timeout(const Duration(seconds: 6));
            if (response.statusCode != 200) {
              throw http.ClientException('HTTP ${response.statusCode}');
            }
            streets.addAll(streetsOfTile(response.bodyBytes, x, y, center));
          }(),
      ]);
      final points = pointsFrom(streets, center, radius: radius);
      if (_cache.length > 20) _cache.clear();
      _cache[key] = points;
      return points;
    } catch (_) {
      return const [];
    } finally {
      if (client == null) web.close();
    }
  }

  static double _worldX(double longitude) =>
      (longitude + 180) / 360 * (1 << _zoom);

  static double _worldY(double latitude) {
    final rad = latitude * math.pi / 180;
    return (1 - math.log(math.tan(rad) + 1 / math.cos(rad)) / math.pi) /
        2 *
        (1 << _zoom);
  }

  /// Metros por tesela en esa latitud.
  static double _tileMeters(LatLng center) =>
      2 *
      math.pi *
      _earth *
      math.cos(center.latitude * math.pi / 180) /
      (1 << _zoom);

  static Set<(int, int)> _tilesAround(LatLng center, double meters) {
    final x = _worldX(center.longitude);
    final y = _worldY(center.latitude);
    final d = meters / _tileMeters(center);
    return {
      for (var tx = (x - d).floor(); tx <= (x + d).floor(); tx++)
        for (var ty = (y - d).floor(); ty <= (y + d).floor(); ty++) (tx, ty),
    };
  }

  /// Calles de una tesela de Mapbox Streets v8, en metros desde [center].
  static List<StreetLine> streetsOfTile(
      Uint8List bytes, int x, int y, LatLng center) {
    final size = _tileMeters(center);
    final cx = _worldX(center.longitude);
    final cy = _worldY(center.latitude);
    final out = <StreetLine>[];
    for (final layer in VectorTile.fromBytes(bytes: bytes).layers) {
      if (layer.name != 'road') continue;
      for (final feature in layer.features) {
        if (feature.type != VectorTileGeomType.LINESTRING) continue;
        var kind = '';
        var structure = '';
        var name = '';
        for (var i = 0; i + 1 < feature.tags.length; i += 2) {
          final value = layer.values[feature.tags[i + 1]].dartStringValue;
          if (value == null) continue;
          switch (layer.keys[feature.tags[i]]) {
            case 'class':
              kind = value;
            case 'structure':
              structure = value;
            case 'name':
              name = value.trim();
          }
        }
        if (!_drivable.contains(kind) ||
            structure == 'tunnel' ||
            structure == 'bridge') {
          continue;
        }
        for (final line in _decode(feature.geometryList ?? const [])) {
          // Cada tesela trae un borde repetido de la vecina: se recorta.
          for (final piece in _clip(line, layer.extent.toDouble())) {
            out.add(StreetLine(name, [
              for (final p in piece)
                math.Point(
                  (x + p.x / layer.extent - cx) * size,
                  (cy - y - p.y / layer.extent) * size,
                ),
            ]));
          }
        }
      }
    }
    return out;
  }

  /// Líneas de una geometría MVT (órdenes MoveTo y LineTo con deltas zigzag).
  static List<List<math.Point<double>>> _decode(List<int> geometry) {
    final lines = <List<math.Point<double>>>[];
    var x = 0;
    var y = 0;
    var i = 0;
    int delta() {
      final n = geometry[i++];
      return n.isOdd ? -((n + 1) ~/ 2) : n ~/ 2;
    }

    while (i < geometry.length) {
      final command = geometry[i] & 7;
      final count = geometry[i++] >> 3;
      if (command != 1 && command != 2) break;
      for (var c = 0; c < count && i + 1 < geometry.length; c++) {
        x += delta();
        y += delta();
        if (command == 1 || lines.isEmpty) lines.add([]);
        lines.last.add(math.Point(x.toDouble(), y.toDouble()));
      }
    }
    return lines.where((line) => line.length > 1).toList();
  }

  /// Partes de la línea dentro del cuadrado 0..[max].
  static List<List<math.Point<double>>> _clip(
      List<math.Point<double>> line, double max) {
    final out = <List<math.Point<double>>>[];
    for (var i = 0; i + 1 < line.length; i++) {
      final a = line[i];
      final d = line[i + 1] - a;
      var from = 0.0;
      var to = 1.0;
      for (final (p, q) in [
        (-d.x, a.x),
        (d.x, max - a.x),
        (-d.y, a.y),
        (d.y, max - a.y),
      ]) {
        if (p == 0) {
          if (q < 0) from = 2;
        } else if (p < 0) {
          from = math.max(from, q / p);
        } else {
          to = math.min(to, q / p);
        }
      }
      if (from >= to) continue;
      final start = a + d * from;
      final end = a + d * to;
      if (out.isEmpty || out.last.last.distanceTo(start) > .01) {
        out.add([start]);
      }
      out.last.add(end);
    }
    return out;
  }

  /// Une los tramos de la misma calle que se tocan en una punta.
  static List<StreetLine> _join(List<StreetLine> lines) {
    const gap = 2.0;
    final byName = <String, List<List<math.Point<double>>>>{};
    final out = <StreetLine>[];
    for (final line in lines) {
      if (line.points.length < 2) continue;
      if (line.name.isEmpty) {
        out.add(line);
      } else {
        byName.putIfAbsent(line.name, () => []).add(line.points);
      }
    }
    byName.forEach((name, pending) {
      while (pending.isNotEmpty) {
        var chain = [...pending.removeLast()];
        for (var i = 0; i < pending.length;) {
          final next = pending[i];
          if (chain.last.distanceTo(next.first) <= gap) {
            chain.addAll(next.skip(1));
          } else if (chain.last.distanceTo(next.last) <= gap) {
            chain.addAll(next.reversed.skip(1));
          } else if (chain.first.distanceTo(next.last) <= gap) {
            chain = [...next, ...chain.skip(1)];
          } else if (chain.first.distanceTo(next.first) <= gap) {
            chain = [...next.reversed, ...chain.skip(1)];
          } else {
            i++;
            continue;
          }
          pending.removeAt(i);
          i = 0;
        }
        out.add(StreetLine(name, chain));
      }
    });
    return out;
  }

  /// Esquinas y mitades de cuadra a [radius] metros o menos de [center].
  static List<StreetPoint> pointsFrom(
    List<StreetLine> streets,
    LatLng center, {
    double radius = 200,
  }) {
    final lines = _join(streets);
    final crossings = <_Crossing>[];
    // Por calle: a qué distancia de su comienzo está cada cruce.
    final along = [for (final _ in lines) <(double, String)>[]];
    final reach = radius + 200;
    for (var a = 0; a < lines.length; a++) {
      for (var b = a + 1; b < lines.length; b++) {
        if (lines[a].name.isNotEmpty && lines[a].name == lines[b].name) {
          continue;
        }
        var beforeA = 0.0;
        final pa = lines[a].points;
        final pb = lines[b].points;
        for (var i = 0; i + 1 < pa.length; i++) {
          final lengthA = pa[i].distanceTo(pa[i + 1]);
          var beforeB = 0.0;
          for (var j = 0; j + 1 < pb.length; j++) {
            final lengthB = pb[j].distanceTo(pb[j + 1]);
            final hit = _cross(pa[i], pa[i + 1], pb[j], pb[j + 1]);
            if (hit != null) {
              final (point, ta, tb) = hit;
              if (point.magnitude <= reach) {
                along[a].add((beforeA + ta * lengthA, lines[b].name));
                along[b].add((beforeB + tb * lengthB, lines[a].name));
                crossings.add(_Crossing(point, lines[a].name, lines[b].name));
              }
            }
            beforeB += lengthB;
          }
          beforeA += lengthA;
        }
      }
    }

    // Una avenida de dos calzadas cruza dos veces: queda una sola esquina.
    final corners = <_Crossing>[];
    // Primero los cruces con nombre, para no perder la dirección.
    crossings.sort((x, y) => x.unnamed.compareTo(y.unnamed));
    for (final c in crossings) {
      if (corners.every((o) => o.point.distanceTo(c.point) > 18)) {
        corners.add(c);
      }
    }
    final found = <(math.Point<double>, bool, String?)>[
      for (final c in corners) (c.point, true, c.address),
    ];

    for (var i = 0; i < lines.length; i++) {
      final cuts = along[i]..sort((x, y) => x.$1.compareTo(y.$1));
      for (var k = 0; k + 1 < cuts.length; k++) {
        final (from, first) = cuts[k];
        final (to, second) = cuts[k + 1];
        if (to - from < _minBlock) continue;
        final point = _at(lines[i].points, (from + to) / 2);
        // Las dos calzadas de una avenida dan un solo punto del medio.
        if (found.any((o) => o.$1.distanceTo(point) < 18)) continue;
        final name = lines[i].name;
        found.add((
          point,
          false,
          name.isEmpty
              ? null
              : first.isEmpty || second.isEmpty || first == second
                  ? name
                  : '$name, entre $first y $second',
        ));
      }
    }

    // La distancia al borde se mide igual que en la pantalla.
    final cos = math.cos(center.latitude * math.pi / 180);
    return [
      for (final (p, corner, address) in found)
        if (p.magnitude <= radius)
          StreetPoint(
            LatLng(
              center.latitude + p.y / _earth * 180 / math.pi,
              center.longitude + p.x / (_earth * cos) * 180 / math.pi,
            ),
            corner: corner,
            address: address,
          ),
    ];
  }

  /// Cruce de dos tramos, con 3 m de tolerancia en las puntas (una calle que
  /// termina en otra). Null si no se cruzan o van casi en la misma dirección.
  static (math.Point<double>, double, double)? _cross(
    math.Point<double> a,
    math.Point<double> b,
    math.Point<double> c,
    math.Point<double> d,
  ) {
    final u = b - a;
    final v = d - c;
    final lu = u.magnitude;
    final lv = v.magnitude;
    if (lu == 0 || lv == 0) return null;
    final den = u.x * v.y - u.y * v.x;
    if (den.abs() < .25 * lu * lv) return null;
    final w = c - a;
    final ta = (w.x * v.y - w.y * v.x) / den;
    final tb = (w.x * u.y - w.y * u.x) / den;
    final ea = 3 / lu;
    final eb = 3 / lv;
    if (ta < -ea || ta > 1 + ea || tb < -eb || tb > 1 + eb) return null;
    return (a + u * ta, ta.clamp(0.0, 1.0), tb.clamp(0.0, 1.0));
  }

  static math.Point<double> _at(List<math.Point<double>> line, double meters) {
    var left = meters;
    for (var i = 0; i + 1 < line.length; i++) {
      final length = line[i].distanceTo(line[i + 1]);
      if (left <= length && length > 0) {
        return line[i] + (line[i + 1] - line[i]) * (left / length);
      }
      left -= length;
    }
    return line.last;
  }
}

class _Crossing {
  final math.Point<double> point;
  final String first;
  final String second;

  const _Crossing(this.point, this.first, this.second);

  int get unnamed => (first.isEmpty ? 1 : 0) + (second.isEmpty ? 1 : 0);

  String? get address => switch (unnamed) {
        0 => '$first con $second',
        1 => '$first$second, esquina',
        _ => null,
      };
}
