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
  const HexGrid({required this.lat, required this.lng, this.radius = 150});

  double get _metersPerLng => math.cos(lat * math.pi / 180) * 111320;

  /// Punto a [mx] metros al este y [my] al norte del origen.
  LatLng point(double mx, double my) =>
      LatLng(lat + my / 110540, lng + mx / _metersPerLng);

  LatLng center(HexCell c) => point(
        radius * math.sqrt(3) * (c.q + c.r / 2),
        radius * 1.5 * c.r,
      );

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

  List<LatLng> corners(HexCell c) =>
      [for (var i = 0; i < 6; i++) _lattice(_vertex(c, i))];

  /// Contorno único: solo los lados que no comparten dos cuadritos.
  List<List<LatLng>> outline(Iterable<HexCell> cells) {
    final edges = <((int, int), (int, int))>{};
    for (final cell in cells.toSet()) {
      for (var i = 0; i < 6; i++) {
        final a = _vertex(cell, i), b = _vertex(cell, (i + 1) % 6);
        if (!edges.remove((b, a))) edges.add((a, b));
      }
    }
    final next = {for (final (a, b) in edges) a: b};
    final rings = <List<LatLng>>[];
    while (next.isNotEmpty) {
      final start = next.keys.first;
      final ring = [_lattice(start)];
      var at = next.remove(start);
      while (at != null) {
        ring.add(_lattice(at));
        at = next.remove(at);
      }
      rings.add(ring);
    }
    return rings;
  }
}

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
    final radius = _number(grid['radius']) ?? 150;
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
        zones.add(ZoneExtraZone(
          id: '${zone['id'] ?? zone['name']}',
          name: '${zone['name'] ?? ''}',
          amount: amount,
          cells: cells,
        ));
      }
      slots.add(ZoneExtraSlot(
        id: '${slot['id'] ?? '$start-$end'}',
        start: start,
        end: end,
        zones: zones,
      ));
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
    }.toList()
      ..sort();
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

typedef _ZoneShape = ({
  ZoneExtraZone zone,
  List<List<LatLng>> cells,
  List<List<LatLng>> outline,
  LatLng center,
});

/// Cuadritos, contorno y monto de cada zona del horario elegido.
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
    return _shapes = [
      for (final zone in widget.slot.zones)
        (
          zone: zone,
          cells: [for (final c in zone.cells) grid.corners(c)],
          outline: grid.outline(zone.cells),
          center: () {
            var lat = 0.0, lng = 0.0;
            for (final c in zone.cells) {
              final p = grid.center(c);
              lat += p.latitude;
              lng += p.longitude;
            }
            return LatLng(lat / zone.cells.length, lng / zone.cells.length);
          }(),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final shapes = _build();
    final extras = widget.extras;
    final driver = widget.driver;
    final here = driver == null ? null : extras.grid.cellAt(driver);
    // Sin adicionales disponibles no se promete ningún monto.
    final amounts = !extras.capped && !extras.driverDone;
    return Stack(
      children: [
        PolygonLayer(
          simplificationTolerance: 0,
          polygons: [
            for (final s in shapes)
              for (final cell in s.cells)
                Polygon(
                  points: cell,
                  color: _fills[extras.level(s.zone.amount) - 1]
                      .withValues(alpha: .72),
                  borderColor: Colors.white,
                  borderStrokeWidth: 1.6,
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
                  for (final ring in s.outline)
                    Polyline(
                      points: ring,
                      color: selected
                          ? _selectedLine
                          : _lines[extras.level(s.zone.amount) - 1],
                      strokeWidth: selected ? 4 : 2.5,
                      strokeJoin: StrokeJoin.round,
                    ),
          ],
        ),
        if (amounts)
          MarkerLayer(
            rotate: true,
            markers: [
              for (final s in shapes)
                Marker(
                  point: s.center,
                  width: 120,
                  height: 112,
                  child: Align(
                    // Sube para no tapar el punto del conductor.
                    alignment: here != null && s.zone.contains(here)
                        ? Alignment.topCenter
                        : Alignment.center,
                    child: _Pill(
                      key: ValueKey('zone-extra-${s.zone.id}'),
                      label: zoneExtraLabel(s.zone.amount, extras.currency),
                      semantics: '${s.zone.name}, adicional de '
                          '${driverMoney(s.zone.amount, extras.currency)}',
                      selected: s.zone.id == widget.selectedZoneId,
                      onTap: () => widget.onZone(s.zone.id),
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
  final bool selected;
  final VoidCallback onTap;
  const _Pill({
    super.key,
    required this.label,
    required this.semantics,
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
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minWidth: 68),
            height: 44,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(22),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x47111827),
                  blurRadius: 8,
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
                style: const TextStyle(
                  color: Color(0xFF0B2A5B),
                  fontSize: 16,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          ),
        ),
      );
}
