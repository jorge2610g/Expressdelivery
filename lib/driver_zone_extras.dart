import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import 'driver_page_kit.dart';

// Adicionales por zona y hora del conductor («panal», maqueta del conductor,
// pantalla 12). Modelo, rejilla hexagonal y capa del mapa.

double? _number(Object? value) =>
    value is num ? value.toDouble() : double.tryParse('$value');

int? _integer(Object? value) => _number(value)?.round();

/// Cuadrito de la rejilla en coordenadas axiales.
typedef HexCell = ({int q, int r});

String hexKey(HexCell cell) => '${cell.q},${cell.r}';

HexCell? hexOfKey(String key) {
  final parts = key.split(',');
  if (parts.length != 2) return null;
  final q = int.tryParse(parts[0].trim());
  final r = int.tryParse(parts[1].trim());
  return q == null || r == null ? null : (q: q, r: r);
}

/// Rejilla de hexágonos de punta arriba. Es la misma en SQL, app y panel.
class HexGrid {
  final double lat;
  final double lng;
  final double radius;
  const HexGrid({required this.lat, required this.lng, this.radius = 50});

  double get _metersPerLng => math.cos(lat * math.pi / 180) * 111320;

  /// Punto a [mx] metros al este y [my] al norte del origen.
  LatLng point(double mx, double my) =>
      LatLng(lat + my / 110540, lng + mx / _metersPerLng);

  LatLng center(HexCell c) =>
      point(radius * math.sqrt(3) * (c.q + c.r / 2), radius * 1.5 * c.r);

  HexCell cellAt(LatLng p) {
    final mx = (p.longitude - lng) * _metersPerLng;
    final my = (p.latitude - lat) * 110540;
    final x = (math.sqrt(3) / 3 * mx - my / 3) / radius;
    final z = (2 / 3 * my) / radius;
    final y = -x - z;
    var rx = (x + .5).floor();
    var ry = (y + .5).floor();
    var rz = (z + .5).floor();
    final dx = (rx - x).abs(), dy = (ry - y).abs(), dz = (rz - z).abs();
    if (dx > dy && dx > dz) {
      rx = -ry - rz;
    } else if (dy > dz) {
      ry = -rx - rz;
    } else {
      rz = -rx - ry;
    }
    return (q: rx, r: rz);
  }

  // Vértices en una malla entera (x en √3·R/2, y en R/2), en el orden
  // 60·i − 90 grados: así dos cuadritos vecinos comparten lados exactos.
  static const List<(int, int)> _vertices = [
    (0, -2),
    (1, -1),
    (1, 1),
    (0, 2),
    (-1, 1),
    (-1, -1),
  ];

  LatLng _lattice((int, int) v) =>
      point(v.$1 * radius * math.sqrt(3) / 2, v.$2 * radius / 2);

  (int, int) _vertex(HexCell c, int i) =>
      (2 * c.q + c.r + _vertices[i].$1, 3 * c.r + _vertices[i].$2);

  List<LatLng> corners(HexCell c) => [
    for (var i = 0; i < 6; i++) _lattice(_vertex(c, i)),
  ];

  /// Bordes del grupo en la malla entera: solo los lados que no comparten dos
  /// cuadritos. Cada vuelta llega sin repetir el primer punto.
  List<List<(int, int)>> _loops(Iterable<HexCell> cells) {
    final edges = <((int, int), (int, int))>{};
    for (final cell in cells.toSet()) {
      for (var i = 0; i < 6; i++) {
        final a = _vertex(cell, i), b = _vertex(cell, (i + 1) % 6);
        if (!edges.remove((b, a))) edges.add((a, b));
      }
    }
    final next = {for (final (a, b) in edges) a: b};
    final loops = <List<(int, int)>>[];
    while (next.isNotEmpty) {
      final start = next.keys.first;
      final loop = [start];
      var at = next.remove(start);
      while (at != null && at != start) {
        loop.add(at);
        at = next.remove(at);
      }
      loops.add(loop);
    }
    return loops;
  }

  /// Contorno único, cada vuelta cerrada.
  List<List<LatLng>> outline(Iterable<HexCell> cells) => [
    for (final loop in _loops(cells))
      [for (final v in loop) _lattice(v), _lattice(loop.first)],
  ];

  /// La zona como polígonos rellenos, con sus huecos. Con [smooth] en 1 los
  /// dientes del panal quedan rectos; vecinas siguen compartiendo el borde.
  List<HexArea> areas(Iterable<HexCell> cells, {double smooth = 0}) {
    final outers = <(List<(int, int)>, int, List<List<(int, int)>>)>[];
    final holes = <List<(int, int)>>[];
    for (final loop in _loops(cells)) {
      var area = 0;
      for (var i = 0; i < loop.length; i++) {
        final a = loop[i], b = loop[(i + 1) % loop.length];
        area += a.$1 * b.$2 - b.$1 * a.$2;
      }
      area > 0 ? outers.add((loop, area, [])) : holes.add(loop);
    }
    outers.sort((a, b) => a.$2.compareTo(b.$2));
    for (final hole in holes) {
      // La vuelta exterior más chica que lo contiene.
      for (final outer in outers) {
        if (_inside(hole.first, outer.$1)) {
          outer.$3.add(hole);
          break;
        }
      }
    }
    List<LatLng> ring(List<(int, int)> loop) {
      final n = loop.length;
      return [
        for (var i = 0; i < n; i++)
          () {
            final v = loop[i], a = loop[(i + n - 1) % n], b = loop[(i + 1) % n];
            final x = v.$1 + smooth * ((a.$1 + b.$1) / 2 - v.$1) / 2;
            final y = v.$2 + smooth * ((a.$2 + b.$2) / 2 - v.$2) / 2;
            return point(x * radius * math.sqrt(3) / 2, y * radius / 2);
          }(),
      ];
    }

    return [
      for (final (outer, _, inner) in outers)
        (outer: ring(outer), holes: [for (final h in inner) ring(h)]),
    ];
  }

  static bool _inside((int, int) p, List<(int, int)> loop) {
    var inside = false;
    for (var i = 0, j = loop.length - 1; i < loop.length; j = i++) {
      final a = loop[i], b = loop[j];
      if ((a.$2 > p.$2) != (b.$2 > p.$2) &&
          p.$1 < (b.$1 - a.$1) * (p.$2 - a.$2) / (b.$2 - a.$2) + a.$1) {
        inside = !inside;
      }
    }
    return inside;
  }

  static const List<(int, int)> _neighbors = [
    (1, -1),
    (1, 0),
    (0, 1),
    (-1, 1),
    (-1, 0),
    (0, -1),
  ];

  /// Sitios para la etiqueta, el mejor primero: los cuadritos más lejos del
  /// borde (y entre ellos, los más cercanos al medio). Siempre son de la zona.
  List<HexCell> interior(Iterable<HexCell> cells) {
    final all = cells.toSet();
    if (all.isEmpty) return const [];
    Iterable<HexCell> around(HexCell c) =>
        _neighbors.map((n) => (q: c.q + n.$1, r: c.r + n.$2));
    final depth = <HexCell, int>{
      for (final c in all)
        if (!around(c).every(all.contains)) c: 0,
    };
    var edge = depth.keys.toList();
    while (edge.isNotEmpty) {
      final next = <HexCell>[];
      for (final c in edge) {
        for (final n in around(c)) {
          if (all.contains(n) && !depth.containsKey(n)) {
            depth[n] = depth[c]! + 1;
            next.add(n);
          }
        }
      }
      edge = next;
    }
    var q = 0.0, r = 0.0;
    for (final c in all) {
      q += c.q / all.length;
      r += c.r / all.length;
    }
    double far(HexCell c) {
      final dq = c.q - q, dr = c.r - r;
      return dq * dq + dq * dr + dr * dr;
    }

    return all.toList()..sort((a, b) {
      final d = depth[b]!.compareTo(depth[a]!);
      return d != 0 ? d : far(a).compareTo(far(b));
    });
  }
}

/// Polígono de una zona: borde exterior y huecos.
typedef HexArea = ({List<LatLng> outer, List<List<LatLng>> holes});

/// Ancho en pantalla (px) de un cuadrito con el acercamiento actual.
double zoneExtraCellPx(MapCamera camera, HexGrid grid) =>
    (camera.latLngToScreenOffset(grid.point(grid.radius * math.sqrt(3), 0)) -
            camera.latLngToScreenOffset(grid.point(0, 0)))
        .distance;

/// 0: lejos, solo el polígono; 1: cerca, cuadritos normales. Entre 12 y 24 px
/// los bordes de los cuadritos van apareciendo.
double zoneExtraDetail(double cellPx) => ((cellPx - 12) / 12).clamp(0.0, 1.0);

class ZoneExtraZone {
  final String id;
  final String name;
  final double amount;
  final List<HexCell> cells;
  const ZoneExtraZone({
    required this.id,
    required this.name,
    required this.amount,
    required this.cells,
  });

  bool contains(HexCell cell) => cells.contains(cell);
}

class ZoneExtraSlot {
  final String id;

  /// Minutos del día en la hora de la zona (1440 = medianoche).
  final int start;
  final int end;
  final List<ZoneExtraZone> zones;
  const ZoneExtraSlot({
    required this.id,
    required this.start,
    required this.end,
    required this.zones,
  });

  static String _clock(int minutes, {bool short = false}) {
    final h = minutes ~/ 60, m = minutes % 60;
    return short && m == 0 ? '$h' : '$h:${m.toString().padLeft(2, '0')}';
  }

  /// «7 a 9», para la barra de horas.
  String get short =>
      '${_clock(start, short: true)} a ${_clock(end, short: true)}';

  /// «de 17:00 a 19:00».
  String get long => 'de ${_clock(start)} a ${_clock(end)}';
}

/// Respuesta de `my_driver_zone_extras_v1`.
class ZoneExtras {
  final bool enabled;
  final String currency;
  final HexGrid grid;
  final String? currentSlotId;

  /// Se acabó el gasto del día.
  final bool capped;

  /// El conductor llegó a su máximo de servicios con adicional.
  final bool driverDone;
  final List<ZoneExtraSlot> slots;

  const ZoneExtras({
    required this.enabled,
    this.currency = 'BOB',
    this.grid = const HexGrid(lat: 0, lng: 0),
    this.currentSlotId,
    this.capped = false,
    this.driverDone = false,
    this.slots = const [],
  });

  static const off = ZoneExtras(enabled: false);

  /// Encendido y con horarios hoy: si no, no se muestra nada.
  bool get visible => enabled && slots.isNotEmpty;

  /// Nunca lanza: lo que no se entiende, no se muestra.
  static ZoneExtras parse(Object? raw) {
    if (raw is! Map || raw['enabled'] != true) return off;
    final grid = raw['grid'];
    if (grid is! Map) return off;
    final lat = _number(grid['lat']), lng = _number(grid['lng']);
    final radius = _number(grid['radius']) ?? 50;
    if (lat == null || lng == null || radius <= 0) return off;

    List<Map> maps(Object? list) =>
        list is List ? list.whereType<Map>().toList() : const [];
    final slots = <ZoneExtraSlot>[];
    for (final slot in maps(raw['slots'])) {
      final start = _integer(slot['start']), end = _integer(slot['end']);
      if (start == null || end == null || end <= start) continue;
      final zones = <ZoneExtraZone>[];
      for (final zone in maps(slot['zones'])) {
        final amount = _number(zone['amount']);
        final rawCells = zone['cells'];
        final cells = [
          if (rawCells is List)
            for (final key in rawCells)
              if (hexOfKey('$key') case final HexCell cell) cell,
        ];
        if (amount == null || amount <= 0 || cells.isEmpty) continue;
        zones.add(
          ZoneExtraZone(
            id: '${zone['id'] ?? zone['name']}',
            name: '${zone['name'] ?? ''}',
            amount: amount,
            cells: cells,
          ),
        );
      }
      slots.add(
        ZoneExtraSlot(
          id: '${slot['id'] ?? '$start-$end'}',
          start: start,
          end: end,
          zones: zones,
        ),
      );
    }
    slots.sort((a, b) => a.start.compareTo(b.start));
    return ZoneExtras(
      enabled: true,
      currency: '${raw['currency'] ?? 'BOB'}',
      grid: HexGrid(lat: lat, lng: lng, radius: radius),
      currentSlotId: raw['current_slot']?.toString(),
      capped: raw['capped'] == true,
      driverDone: raw['driver_done'] == true,
      slots: slots,
    );
  }

  /// Tono 1 a 3 de un monto. Con montos 1, 2 y 3 es el monto; con otros, su
  /// lugar entre los montos del día.
  int level(double amount) {
    final amounts = {
      for (final s in slots)
        for (final z in s.zones) z.amount,
    }.toList()..sort();
    if (amounts.every((a) => a == 1 || a == 2 || a == 3)) {
      return amount.round().clamp(1, 3);
    }
    if (amounts.length < 2) return 2;
    final i = amounts.indexOf(amount).clamp(0, amounts.length - 1);
    return 1 + (i * 2 / (amounts.length - 1)).round();
  }
}

/// «+ Bs 2» o «+ $ 200».
String zoneExtraLabel(num amount, String currency) =>
    '+ ${driverMoney(amount, currency)}';

const _fills = [Color(0xFFC3D7F8), Color(0xFF6FA0F0), Color(0xFF0B57D0)];
const _lines = [Color(0xFF6FA0F0), Color(0xFF0B57D0), Color(0xFF0B3E91)];
const _selectedLine = Color(0xFF111827);

const _fillAlpha = .45;
const _pillHeight = 30.0, _pillTouch = 44.0, _driverClear = 14.0;

/// Geometría de una zona; se calcula una sola vez.
class _ZoneShape {
  final ZoneExtraZone zone;
  final HexGrid grid;
  _ZoneShape(this.zone, this.grid);

  /// Contorno según cuánto se suaviza (0 a 4 cuartos).
  final _areas = <int, List<HexArea>>{};
  List<HexArea> areas(int smooth) =>
      _areas[smooth] ??= grid.areas(zone.cells, smooth: smooth / 4);

  late final List<({LatLng center, List<LatLng> corners})> cells = [
    for (final c in zone.cells)
      (center: grid.center(c), corners: grid.corners(c)),
  ];

  late final List<LatLng> spots = [
    for (final c in grid.interior(zone.cells)) grid.center(c),
  ];

  /// Lado mayor de la zona, en metros.
  late final double meters = () {
    var minX = double.infinity, minY = double.infinity;
    var maxX = -double.infinity, maxY = -double.infinity;
    for (final c in zone.cells) {
      final x = math.sqrt(3) * (c.q + c.r / 2), y = 1.5 * c.r;
      minX = math.min(minX, x);
      maxX = math.max(maxX, x);
      minY = math.min(minY, y);
      maxY = math.max(maxY, y);
    }
    return grid.radius * math.max(maxX - minX + math.sqrt(3), maxY - minY + 2);
  }();
}

typedef _Label = ({_ZoneShape shape, LatLng point, bool small});

/// La zona elegida del horario: de lejos un polígono relleno, de cerca sus
/// cuadritos, y el monto dentro de ella.
class DriverZoneExtrasLayer extends StatefulWidget {
  final ZoneExtras extras;
  final ZoneExtraSlot slot;
  final String? selectedZoneId;
  final LatLng? driver;
  final ValueChanged<String> onZone;
  const DriverZoneExtrasLayer({
    super.key,
    required this.extras,
    required this.slot,
    required this.selectedZoneId,
    required this.driver,
    required this.onZone,
  });

  @override
  State<DriverZoneExtrasLayer> createState() => _DriverZoneExtrasLayerState();
}

class _DriverZoneExtrasLayerState extends State<DriverZoneExtrasLayer> {
  // La geometría solo se rehace al cambiar de horario o llegar datos nuevos.
  ZoneExtraSlot? _slot;
  List<_ZoneShape> _shapes = const [];

  List<_ZoneShape> _build() {
    if (identical(_slot, widget.slot)) return _shapes;
    _slot = widget.slot;
    final grid = widget.extras.grid;
    _labelAt.clear();
    return _shapes = [
      for (final zone in widget.slot.zones) _ZoneShape(zone, grid),
    ];
  }

  /// Último sitio de cada etiqueta.
  final _labelAt = <String, LatLng>{};

  /// Dónde va cada monto sin pisar otro ni el punto del conductor. Manda el
  /// monto mayor; de lejos la etiqueta se achica o se oculta.
  List<_Label> _labels(
    MapCamera camera,
    List<_ZoneShape> shapes,
    double metersPerPx,
  ) {
    final driver = widget.driver;
    final me = driver == null
        ? null
        : Rect.fromCircle(
            center: camera.latLngToScreenOffset(driver),
            radius: _driverClear,
          );
    final order = [...shapes]
      ..sort((a, b) {
        final amount = b.zone.amount.compareTo(a.zone.amount);
        if (amount != 0) return amount;
        if (a.zone.id == widget.selectedZoneId) return -1;
        if (b.zone.id == widget.selectedZoneId) return 1;
        return b.meters.compareTo(a.meters);
      });
    final taken = <Rect>[];
    final labels = <_Label>[];
    for (final shape in order) {
      final size = shape.meters / metersPerPx;
      if (size < 28) continue;
      final text = zoneExtraLabel(shape.zone.amount, widget.extras.currency);
      // Si grande no cabe en su zona, se prueba chica.
      for (final small in [if (size >= 56) false, true]) {
        final width = text.length * (small ? 6.8 : 8.2) + (small ? 12 : 18);
        final height = small ? 22.0 : _pillHeight;
        Rect rect(Offset at) =>
            Rect.fromCenter(center: at, width: width, height: height);
        bool free(Offset at) {
          final r = rect(at);
          return !taken.any(r.overlaps) && (me == null || !r.overlaps(me));
        }

        LatLng? point;
        // Si donde estaba sigue libre, no se mueve: al acercar no salta.
        final before = _labelAt[shape.zone.id];
        for (final spot in [?before, ...shape.spots]) {
          if (free(camera.latLngToScreenOffset(spot))) {
            point = spot;
            break;
          }
        }
        // Toda la zona cae bajo el conductor: se corre lo justo a un lado,
        // sin salirse de la zona.
        if (point == null && me != null && shape.spots.isNotEmpty) {
          final at = camera.latLngToScreenOffset(shape.spots.first);
          final dy = height / 2 + 1, dx = width / 2 + 1;
          for (final side in [
            Offset(at.dx, me.top - dy),
            Offset(at.dx, me.bottom + dy),
            Offset(me.right + dx, at.dy),
            Offset(me.left - dx, at.dy),
          ]) {
            if (!free(side)) continue;
            final moved = camera.screenOffsetToLatLng(side);
            if (shape.zone.contains(widget.extras.grid.cellAt(moved))) {
              point = moved;
              break;
            }
          }
        }
        if (point == null) continue;
        taken.add(rect(camera.latLngToScreenOffset(point)));
        _labelAt[shape.zone.id] = point;
        labels.add((shape: shape, point: point, small: small));
        break;
      }
    }
    return labels;
  }

  @override
  Widget build(BuildContext context) {
    final shapes = _build();
    final extras = widget.extras;
    final camera = MapCamera.of(context);
    final cellPx = zoneExtraCellPx(camera, extras.grid);
    final detail = zoneExtraDetail(cellPx);
    final smooth = ((1 - detail) * 4).round();
    // Sin adicionales disponibles no se promete ningún monto.
    final amounts = !extras.capped && !extras.driverDone;

    var visible = const <({LatLng center, List<LatLng> corners})>[];
    if (detail > 0) {
      final view = camera.visibleBounds;
      final lat = extras.grid.radius * 2 / 110540;
      final lng = lat / math.cos(extras.grid.lat * math.pi / 180);
      visible = [
        for (final s in shapes)
          for (final c in s.cells)
            if (c.center.latitude >= view.south - lat &&
                c.center.latitude <= view.north + lat &&
                c.center.longitude >= view.west - lng &&
                c.center.longitude <= view.east + lng)
              c,
      ];
    }
    return Stack(
      children: [
        PolygonLayer(
          key: const ValueKey('zone-extra-areas'),
          simplificationTolerance: 0,
          polygons: [
            for (final s in shapes)
              for (final area in s.areas(smooth))
                Polygon(
                  points: area.outer,
                  holePointsList: area.holes,
                  color: _fills[extras.level(s.zone.amount) - 1].withValues(
                    alpha: _fillAlpha,
                  ),
                ),
          ],
        ),
        if (visible.isNotEmpty)
          PolygonLayer(
            key: const ValueKey('zone-extra-cells'),
            simplificationTolerance: 0,
            polygons: [
              for (final c in visible)
                Polygon(
                  points: c.corners,
                  borderColor: Colors.white.withValues(alpha: detail),
                  borderStrokeWidth: .4 + .6 * detail,
                ),
            ],
          ),
        PolylineLayer(
          simplificationTolerance: 0,
          polylines: [
            // La zona tocada va al final para que su contorno quede encima.
            for (final selected in const [false, true])
              for (final s in shapes)
                if ((s.zone.id == widget.selectedZoneId) == selected)
                  for (final area in s.areas(smooth))
                    for (final ring in [area.outer, ...area.holes])
                      Polyline(
                        points: [...ring, ring.first],
                        color: selected
                            ? _selectedLine
                            : _lines[extras.level(s.zone.amount) - 1],
                        strokeWidth: selected ? 4 : 1.5 + detail,
                        strokeJoin: StrokeJoin.round,
                      ),
          ],
        ),
        if (amounts)
          MarkerLayer(
            rotate: true,
            markers: [
              for (final label in _labels(
                camera,
                shapes,
                extras.grid.radius * math.sqrt(3) / cellPx,
              ))
                Marker(
                  point: label.point,
                  width: 120,
                  height: _pillTouch,
                  child: Center(
                    child: _Pill(
                      key: ValueKey('zone-extra-${label.shape.zone.id}'),
                      label: zoneExtraLabel(
                        label.shape.zone.amount,
                        extras.currency,
                      ),
                      semantics:
                          '${label.shape.zone.name}, adicional de '
                          '${driverMoney(label.shape.zone.amount, extras.currency)}',
                      small: label.small,
                      selected: label.shape.zone.id == widget.selectedZoneId,
                      onTap: () => widget.onZone(label.shape.zone.id),
                    ),
                  ),
                ),
            ],
          ),
      ],
    );
  }
}

class _Pill extends StatelessWidget {
  final String label;
  final String semantics;
  final bool small;
  final bool selected;
  final VoidCallback onTap;
  const _Pill({
    super.key,
    required this.label,
    required this.semantics,
    required this.small,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    label: semantics,
    excludeSemantics: true,
    onTap: onTap,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      // Se ve chica, pero se toca en 44 de alto.
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minWidth: _pillTouch,
          minHeight: _pillTouch,
        ),
        child: Center(
          widthFactor: 1,
          child: Container(
            height: small ? 22 : _pillHeight,
            padding: EdgeInsets.symmetric(horizontal: small ? 6 : 9),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(15),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x47111827),
                  blurRadius: 6,
                  offset: Offset(0, 2),
                ),
              ],
            ),
            child: Center(
              widthFactor: 1,
              child: Text(
                label,
                maxLines: 1,
                textScaler: TextScaler.noScaling,
                style: TextStyle(
                  color: const Color(0xFF0B2A5B),
                  fontSize: small ? 11 : 13.5,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
