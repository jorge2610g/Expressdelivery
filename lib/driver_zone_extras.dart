import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import 'driver_heat_layer.dart' show DriverHeatCell;
import 'driver_page_kit.dart';

// Calor y adicionales en un solo mapa («Noche», maqueta del conductor,
// pantalla 12). Modelo, geometría y capa del mapa.

double? _number(Object? value) =>
    value is num ? value.toDouble() : double.tryParse('$value');

int? _integer(Object? value) => _number(value)?.round();

List<Map> _maps(Object? list) =>
    list is List ? list.whereType<Map>().toList() : const [];

/// Verdadero si [p] está dentro del anillo (sin repetir el primer punto).
bool zoneRingContains(List<LatLng> ring, LatLng p) {
  var inside = false;
  for (var i = 0, j = ring.length - 1; i < ring.length; j = i++) {
    final a = ring[i], b = ring[j];
    if ((a.latitude > p.latitude) != (b.latitude > p.latitude) &&
        p.longitude <
            (b.longitude - a.longitude) *
                    (p.latitude - a.latitude) /
                    (b.latitude - a.latitude) +
                a.longitude) {
      inside = !inside;
    }
  }
  return inside;
}

/// Metros de [p] al borde más cercano del anillo.
double zoneRingMeters(List<LatLng> ring, LatLng p) {
  final kx = 111320 * math.cos(p.latitude * math.pi / 180);
  const ky = 110540.0;
  var best = double.infinity;
  for (var i = 0; i < ring.length; i++) {
    final a = ring[i], b = ring[(i + 1) % ring.length];
    final ax = (a.longitude - p.longitude) * kx;
    final ay = (a.latitude - p.latitude) * ky;
    final dx = (b.longitude - a.longitude) * kx;
    final dy = (b.latitude - a.latitude) * ky;
    final t = (-(ax * dx + ay * dy) / math.max(dx * dx + dy * dy, 1e-9)).clamp(
      0.0,
      1.0,
    );
    final x = ax + t * dx, y = ay + t * dy;
    best = math.min(best, x * x + y * y);
  }
  return math.sqrt(best);
}

/// Barrio con su forma real y lo que pasa en él ahora.
class ZonePlace {
  final String id;
  final String name;

  /// Anillo exterior, sin repetir el primer punto.
  final List<LatLng> ring;

  /// Cuánto piden ahora, de 0 a 1.
  final double heat;

  /// Adicional de ahora; null si no hay.
  final double? amount;

  /// 'demand', 'schedule' o null.
  final String? source;

  const ZonePlace({
    required this.id,
    required this.name,
    required this.ring,
    this.heat = 0,
    this.amount,
    this.source,
  });

  bool contains(LatLng p) => zoneRingContains(ring, p);
}

class ZoneExtraZone {
  final String id;
  final String placeId;
  final String name;
  final double amount;
  const ZoneExtraZone({
    required this.id,
    required this.placeId,
    required this.name,
    required this.amount,
  });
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

  /// Lo que paga el barrio en este horario.
  double? amountOf(String placeId) {
    double? amount;
    for (final z in zones) {
      if (z.placeId == placeId && z.amount > (amount ?? 0)) amount = z.amount;
    }
    return amount;
  }
}

/// Respuesta de `my_driver_zone_extras_v1`.
class ZoneExtras {
  final bool enabled;
  final String currency;
  final String? currentSlotId;

  /// Se acabó el gasto del día.
  final bool capped;

  /// El conductor llegó a su máximo de servicios con adicional.
  final bool driverDone;
  final bool paysRides;
  final bool paysParcels;
  final List<ZonePlace> places;
  final List<ZoneExtraSlot> slots;

  const ZoneExtras({
    required this.enabled,
    this.currency = 'BOB',
    this.currentSlotId,
    this.capped = false,
    this.driverDone = false,
    this.paysRides = true,
    this.paysParcels = false,
    this.places = const [],
    this.slots = const [],
  });

  static const off = ZoneExtras(enabled: false);

  /// Encendido y con barrios: si no, se ve el mapa de calor de siempre.
  bool get visible => enabled && places.isNotEmpty;

  /// Nunca lanza: lo que no se entiende, no se muestra.
  static ZoneExtras parse(Object? raw) {
    if (raw is! Map || raw['enabled'] != true) return off;
    final places = <ZonePlace>[];
    for (final place in _maps(raw['places'])) {
      final id = place['id']?.toString();
      final polygon = place['polygon'];
      if (id == null || polygon is! List) continue;
      final ring = <LatLng>[];
      for (final p in polygon) {
        if (p is! List || p.length < 2) continue;
        final lat = _number(p[0]), lng = _number(p[1]);
        if (lat == null || lng == null || lat.abs() > 85 || lng.abs() > 180) {
          continue;
        }
        ring.add(LatLng(lat, lng));
      }
      if (ring.length < 3) continue;
      final amount = _number(place['amount']);
      final heat = _number(place['heat']) ?? 0;
      places.add(
        ZonePlace(
          id: id,
          name: '${place['name'] ?? ''}',
          ring: ring,
          heat: heat.isFinite ? heat.clamp(0.0, 1.0) : 0,
          amount: amount != null && amount > 0 ? amount : null,
          source: place['source']?.toString(),
        ),
      );
    }
    final slots = <ZoneExtraSlot>[];
    for (final slot in _maps(raw['slots'])) {
      final start = _integer(slot['start']), end = _integer(slot['end']);
      if (start == null || end == null || end <= start) continue;
      final zones = <ZoneExtraZone>[];
      for (final zone in _maps(slot['zones'])) {
        final amount = _number(zone['amount']);
        final placeId = zone['place_id']?.toString();
        if (amount == null || amount <= 0 || placeId == null) continue;
        zones.add(
          ZoneExtraZone(
            id: '${zone['id'] ?? placeId}',
            placeId: placeId,
            name: '${zone['name'] ?? ''}',
            amount: amount,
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
      currentSlotId: raw['current_slot']?.toString(),
      capped: raw['capped'] == true,
      driverDone: raw['driver_done'] == true,
      paysRides: raw['pays_rides'] != false,
      paysParcels: raw['pays_parcels'] == true,
      places: places,
      slots: slots,
    );
  }

  /// Sin adicionales disponibles no se promete ningún monto.
  bool get promises => !capped && !driverDone;

  /// Montos a la vista: los de ahora, o los de [slot] si se mira otra hora.
  Map<String, double> amounts([ZoneExtraSlot? slot]) => {
    if (promises)
      for (final p in places)
        if (slot == null ? p.amount : slot.amountOf(p.id)
            case final double amount)
          p.id: amount,
  };

  ZonePlace? placeAt(LatLng point) {
    for (final p in places) {
      if (p.contains(point)) return p;
    }
    return null;
  }
}

/// «+ Bs 2» o «+ $ 200».
String zoneExtraLabel(num amount, String currency) =>
    '+ ${driverMoney(amount, currency)}';

/// «$300», como en el mapa y la tarjeta.
String zoneExtraShortMoney(num amount, String currency) =>
    driverMoney(amount, currency).replaceFirst(r'$ ', r'$');

/// 0: de lejos, sin panal; 1: de cerca.
double zoneExtraDetail(double zoom) => ((zoom - 14.4) / 1.1).clamp(0.0, 1.0);

/// Nivel del panal (cambia cada medio punto de acercamiento).
double zoneExtraHexLevel(double zoom) => (zoom * 2).round() / 2;

/// Ancho en pantalla (px) de una celda del panal: entre 10 y 14.
double zoneExtraHexPx(double zoom) =>
    12 * math.pow(2, zoom - zoneExtraHexLevel(zoom)).toDouble();

// La geometría se guarda en píxeles del acercamiento 16.
const _baseZoom = 16.0;

/// Azul marino y azul de la versión clara.
const zoneExtraNavy = Color(0xFF0B2A5B);
const _zoneBlue = Color(0xFF0B57D0);
const _blobReach = 2.4;

typedef _Blob = ({Offset at, double radius, double weight});

/// Forma de un barrio ya proyectada; se calcula una sola vez.
class _Shape {
  final ZonePlace place;
  final ui.Path path;
  final Rect bounds;

  /// Sitios para la etiqueta, el mejor primero. Siempre dentro del barrio.
  final List<LatLng> spots;
  final List<Offset> spotsAt;

  /// Metros por unidad de la geometría.
  final double unit;

  /// Lado mayor, en metros.
  double get meters => math.max(bounds.width, bounds.height) * unit;

  _Shape(
    this.place,
    this.path,
    this.bounds,
    this.spots,
    this.spotsAt,
    this.unit,
  );

  static _Shape build(ZonePlace place, Offset Function(LatLng) project) {
    final points = [for (final p in place.ring) project(p)];
    final path = ui.Path()..addPolygon(points, true);
    final bounds = path.getBounds();
    // Puntos interiores de una malla: primero los más lejos del borde y,
    // entre ellos, los más cercanos al medio.
    var south = 90.0, north = -90.0, west = 180.0, east = -180.0;
    for (final p in place.ring) {
      south = math.min(south, p.latitude);
      north = math.max(north, p.latitude);
      west = math.min(west, p.longitude);
      east = math.max(east, p.longitude);
    }
    final inside = <(LatLng, double)>[];
    for (var i = 0; i < 14; i++) {
      for (var j = 0; j < 14; j++) {
        final p = LatLng(
          south + (north - south) * (i + .5) / 14,
          west + (east - west) * (j + .5) / 14,
        );
        if (!place.contains(p)) continue;
        inside.add((p, zoneRingMeters(place.ring, p)));
      }
    }
    var lat = 0.0, lng = 0.0;
    for (final (p, _) in inside) {
      lat += p.latitude / inside.length;
      lng += p.longitude / inside.length;
    }
    double score((LatLng, double) c) {
      final dy = (c.$1.latitude - lat) * 110540;
      final dx =
          (c.$1.longitude - lng) * 111320 * math.cos(lat * math.pi / 180);
      return c.$2 - .5 * math.sqrt(dx * dx + dy * dy);
    }

    inside.sort((a, b) => score(b).compareTo(score(a)));
    final spots = [for (final c in inside.take(40)) c.$1];
    final unit =
        40075016 *
        math.cos(place.ring.first.latitude * math.pi / 180) /
        (256 * math.pow(2, _baseZoom));
    return _Shape(
      place,
      path,
      bounds,
      spots,
      [for (final p in spots) project(p)],
      unit,
    );
  }

  /// Manchas de calor: los puntos de demanda que caen en el barrio o, si no
  /// hay, sus dos mejores sitios.
  List<_Blob> blobs(List<(Offset, double)> heat, double intensity) {
    final radius = 250 / unit;
    final near = [
      for (final (at, weight) in heat)
        if (bounds.inflate(radius * .5).contains(at) && weight > 0)
          (at: at, radius: radius, weight: weight),
    ];
    if (near.isNotEmpty || spotsAt.isEmpty || intensity <= 0) return near;
    final first = spotsAt.first;
    var second = first;
    for (final spot in spotsAt) {
      if ((spot - first).distance > (second - first).distance) second = spot;
    }
    final size = (bounds.shortestSide * .55).clamp(180 / unit, 380 / unit);
    return [
      (at: first, radius: size, weight: .9),
      (at: second, radius: size * .8, weight: .65),
    ];
  }
}

/// Cómo se ve un barrio: cuánto azul (0 a 1) y dónde está la mancha.
typedef _Visual = ({double on, List<_Blob> blobs});

typedef _Cell = ({_Shape shape, double field})?;

/// Fondo, mancha, panal y bordes de los barrios.
class ZoneExtrasPainter extends CustomPainter {
  final MapCamera camera;
  final LatLng origin;
  final List<_Shape> _shapes;
  final Map<String, _Visual> _from;
  final Map<String, _Visual> _to;
  final Animation<double> progress;
  final String? selectedId;

  /// Sigue el tema de la app: «Noche» o su versión clara.
  final bool dark;
  final Map<(int, int, int), _Cell> _cells;

  ZoneExtrasPainter._({
    required this.camera,
    required this.origin,
    required List<_Shape> shapes,
    required Map<String, _Visual> from,
    required Map<String, _Visual> to,
    required this.progress,
    required this.selectedId,
    required this.dark,
    required Map<(int, int, int), _Cell> cells,
  }) : _shapes = shapes,
       _from = from,
       _to = to,
       _cells = cells,
       super(repaint: progress);

  /// Cuánto azul lleva el barrio ahora mismo.
  double intensity(String placeId) {
    final t = Curves.easeInOut.transform(progress.value);
    final a = _from[placeId]?.on ?? 0, b = _to[placeId]?.on ?? 0;
    return a + (b - a) * t;
  }

  double get detail => zoneExtraDetail(camera.zoom);

  /// Celdas del panal dibujadas la última vez.
  int lastCells = 0;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = math.pow(2, camera.zoom - _baseZoom).toDouble();
    final o = camera.getOffsetFromOrigin(origin);
    final start = camera.projectAtZoom(origin, _baseZoom);
    final view = camera.visibleBounds;
    final visible = Rect.fromPoints(
      camera.projectAtZoom(view.northWest, _baseZoom) - start,
      camera.projectAtZoom(view.southEast, _baseZoom) - start,
    ).inflate(24 / scale);
    canvas
      ..save()
      ..translate(o.dx, o.dy)
      ..scale(scale);
    final shown = [
      for (final s in _shapes)
        if (s.bounds.overlaps(visible)) s,
    ];
    final detail = this.detail;
    final paint = Paint();
    for (final s in shown) {
      final on = intensity(s.place.id);
      if (on <= .001) continue;
      final strength = math.min(1.0, on * 5);
      canvas
        ..save()
        ..clipPath(s.path)
        ..drawPath(
          s.path,
          paint
            ..style = PaintingStyle.fill
            ..color = dark
                ? Color.fromRGBO(37, 104, 240, (.2 + .26 * on) * strength)
                // En claro, más calor es más azul: el mapa se sigue leyendo.
                : Color.fromRGBO(
                    11,
                    87,
                    208,
                    (.04 + .26 * on) * (1 - .45 * detail) * strength,
                  ),
        );
      final t = Curves.easeInOut.transform(progress.value);
      final fade = (1 - detail * .65) * strength;
      for (final (visual, weight) in [
        (_from[s.place.id], 1 - t),
        (_to[s.place.id], t),
      ]) {
        if (visual == null || weight <= 0) continue;
        for (final blob in visual.blobs) {
          final a = blob.weight * fade * weight;
          final r = blob.radius * 1.25;
          canvas.drawCircle(
            blob.at,
            r,
            Paint()
              ..shader = ui.Gradient.radial(
                blob.at,
                r,
                dark
                    ? [
                        Color.fromRGBO(125, 190, 255, .72 * a),
                        Color.fromRGBO(46, 132, 255, .45 * a),
                        const Color(0x002E84FF),
                      ]
                    : [
                        Color.fromRGBO(8, 52, 150, .55 * a),
                        Color.fromRGBO(11, 87, 208, .3 * a),
                        const Color(0x000B57D0),
                      ],
                const [0, .5, 1],
              ),
          );
        }
      }
      canvas.restore();
    }
    lastCells = 0;
    if (detail > 0) _paintCells(canvas, shown, visible, start, scale, detail);

    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round;
    for (final s in shown) {
      final on = math.min(1.0, intensity(s.place.id) * 5);
      // Halo suave debajo de la línea fina.
      canvas.drawPath(
        s.path,
        line
          ..strokeWidth = (dark ? 5 : 3.5 + 2 * on) / scale
          ..color = dark
              ? Color.fromRGBO(147, 197, 253, .06 + .12 * on)
              : Color.fromRGBO(255, 255, 255, .45 + .45 * on),
      );
      canvas.drawPath(
        s.path,
        line
          ..strokeWidth = (dark ? 1 + .4 * on : 1 + on) / scale
          ..color = dark
              ? Color.lerp(
                  const Color(0x66EBF2FF),
                  const Color(0xF2BFDBFE),
                  on,
                )!
              // Sin nada, una línea tenue.
              : Color.lerp(const Color(0x4D0B57D0), _zoneBlue, on)!,
      );
    }
    for (final s in shown) {
      if (s.place.id != selectedId) continue;
      canvas
        ..drawPath(
          s.path,
          Paint()..color = Color(dark ? 0x21BFDBFE : 0x1A0B2A5B),
        )
        ..drawPath(
          s.path,
          line
            ..strokeWidth = 10 / scale
            ..color = Color(dark ? 0x5960A5FA : 0xE6FFFFFF),
        )
        ..drawPath(
          s.path,
          line
            ..strokeWidth = (dark ? 2.8 : 4) / scale
            ..color = dark ? Colors.white : zoneExtraNavy,
        );
    }
    canvas.restore();
  }

  /// Panal anclado al mapa: cada celda tiene su sitio fijo en el mundo.
  void _paintCells(
    Canvas canvas,
    List<_Shape> shown,
    Rect visible,
    Offset start,
    double scale,
    double detail,
  ) {
    final level = zoneExtraHexLevel(camera.zoom);
    final width = 12 * math.pow(2, _baseZoom - level).toDouble();
    final radius = width / math.sqrt(3);
    final height = radius * 1.5;
    final drawn = math.max(0.0, radius - .8 / scale);
    if (_cells.length > 60000) _cells.clear();
    final buckets = <int, ui.Path>{};
    for (var i = 0; i < shown.length; i++) {
      final s = shown[i];
      final on = intensity(s.place.id);
      if (on <= .001) continue;
      final box = s.bounds.intersect(visible).shift(start);
      if (box.width <= 0 || box.height <= 0) continue;
      final blobs = _to[s.place.id]?.blobs ?? const <_Blob>[];
      for (
        var r = (box.top / height).floor();
        r <= (box.bottom / height).ceil();
        r++
      ) {
        for (
          var q = (box.left / width).floor() - 1;
          q <= (box.right / width).ceil();
          q++
        ) {
          final at = Offset((q + (r & 1) * .5) * width, r * height) - start;
          final cell = _cells.putIfAbsent(((level * 2).round(), q, r), () {
            for (final shape in _shapes) {
              if (!shape.bounds.contains(at) || !shape.path.contains(at)) {
                continue;
              }
              return (
                shape: shape,
                field: _field(
                  at,
                  _to[shape.place.id]?.blobs ?? const <_Blob>[],
                ),
              );
            }
            return null;
          });
          if (cell == null || !identical(cell.shape, s)) continue;
          final field = blobs.isEmpty ? 0.0 : cell.field;
          final tone = field > .62 ? 2 : (field > .32 ? 1 : 0);
          final alpha =
              (detail * math.min(1.0, on * 5) * (.16 + field * .42) * 24)
                  .round()
                  .clamp(0, 24);
          if (alpha == 0) continue;
          final path = buckets.putIfAbsent(tone * 32 + alpha, ui.Path.new);
          path.addPolygon([
            for (final (dx, dy) in _corners) at + Offset(dx, dy) * drawn,
          ], true);
          lastCells++;
        }
      }
    }
    final tones = dark
        ? const [(62, 134, 250), (86, 156, 255), (130, 190, 255)]
        : const [(11, 87, 208), (11, 74, 186), (9, 60, 160)];
    // En claro las celdas son suaves y las separa una línea blanca.
    final edge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = .8 / scale
      ..color = Color.fromRGBO(255, 255, 255, .34 * detail);
    for (final entry in buckets.entries) {
      final (r, g, b) = tones[entry.key ~/ 32];
      final alpha = (entry.key % 32) / 24;
      canvas.drawPath(
        entry.value,
        Paint()..color = Color.fromRGBO(r, g, b, dark ? alpha : alpha * .46),
      );
      if (!dark) canvas.drawPath(entry.value, edge);
    }
  }

  static const _corners = [
    (0.0, -1.0),
    (.866, -.5),
    (.866, .5),
    (0.0, 1.0),
    (-.866, .5),
    (-.866, -.5),
  ];

  static double _field(Offset at, List<_Blob> blobs) {
    var field = 0.0;
    for (final blob in blobs) {
      final d = (at - blob.at).distance / blob.radius;
      if (d < _blobReach) {
        field = math.max(field, blob.weight * math.exp(-d * d * 1.4));
      }
    }
    return field;
  }

  @override
  bool shouldRepaint(ZoneExtrasPainter old) =>
      old.camera.center != camera.center ||
      old.camera.zoom != camera.zoom ||
      old.camera.rotation != camera.rotation ||
      old.camera.nonRotatedSize != camera.nonRotatedSize ||
      !identical(old._to, _to) ||
      old.selectedId != selectedId ||
      old.dark != dark;
}

typedef _Label = ({String id, LatLng point, bool small, double amount});

const _labelHeight = 30.0, _labelTouch = 44.0, _driverClear = 18.0;
const _labelShadows = [
  Shadow(color: Color(0xE6050F28), blurRadius: 9, offset: Offset(0, 2)),
  Shadow(color: Color(0x99081230), blurRadius: 3),
];

/// Halo blanco: el monto se lee sobre el mapa claro y sobre el calor fuerte.
const _labelHalo = [
  Shadow(color: Colors.white, blurRadius: 1, offset: Offset(1.6, 0)),
  Shadow(color: Colors.white, blurRadius: 1, offset: Offset(-1.6, 0)),
  Shadow(color: Colors.white, blurRadius: 1, offset: Offset(0, 1.6)),
  Shadow(color: Colors.white, blurRadius: 1, offset: Offset(0, -1.6)),
  Shadow(color: Colors.white, blurRadius: 1, offset: Offset(1.2, 1.2)),
  Shadow(color: Colors.white, blurRadius: 1, offset: Offset(-1.2, -1.2)),
  Shadow(color: Colors.white, blurRadius: 1, offset: Offset(1.2, -1.2)),
  Shadow(color: Colors.white, blurRadius: 1, offset: Offset(-1.2, 1.2)),
  Shadow(color: Colors.white, blurRadius: 7),
  Shadow(color: Colors.white, blurRadius: 7),
];

/// Los barrios del mapa «Noche»: calor, panal de cerca y el monto donde hay
/// adicional. En reposo no se redibuja.
class DriverZoneExtrasLayer extends StatefulWidget {
  final ZoneExtras extras;

  /// Otra hora elegida; null es ahora.
  final ZoneExtraSlot? slot;
  final String? selectedZoneId;
  final LatLng? driver;
  final List<DriverHeatCell> heat;
  final ValueChanged<String> onZone;

  /// Se llama cada 45 s con el mapa a la vista y al volver a la app.
  final VoidCallback? onRefresh;
  const DriverZoneExtrasLayer({
    super.key,
    required this.extras,
    required this.selectedZoneId,
    required this.driver,
    required this.onZone,
    this.slot,
    this.heat = const [],
    this.onRefresh,
  });

  static const refreshEvery = Duration(seconds: 45);

  @override
  State<DriverZoneExtrasLayer> createState() => _DriverZoneExtrasLayerState();
}

class _DriverZoneExtrasLayerState extends State<DriverZoneExtrasLayer>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _change =
      AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 420),
        value: 1,
      )..addStatusListener((status) {
        // Lo que se apagó deja de existir.
        if (status == AnimationStatus.completed && _gone.isNotEmpty && mounted) {
          setState(() => _gone = const {});
        }
      });
  Timer? _timer;
  ValueNotifier<bool>? _ticking;

  List<_Shape> _shapes = const [];
  LatLng? _origin;
  Map<String, _Visual> _from = const {};
  Map<String, _Visual> _to = const {};
  Map<String, double> _amounts = const {};

  /// Montos que se están apagando.
  Map<String, double> _gone = const {};
  String _signature = '';
  Map<(int, int, int), _Cell> _cells = {};

  /// Último sitio de cada etiqueta.
  final _labelAt = <String, LatLng>{};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _timer = Timer.periodic(DriverZoneExtrasLayer.refreshEvery, (_) {
      final state = WidgetsBinding.instance.lifecycleState;
      if ((state == null || state == AppLifecycleState.resumed) &&
          (_ticking?.value ?? true)) {
        widget.onRefresh?.call();
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // ignore: deprecated_member_use
    _ticking = TickerMode.getNotifier(context) as ValueNotifier<bool>?;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) widget.onRefresh?.call();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _change.dispose();
    super.dispose();
  }

  /// Rehace la geometría y los colores solo si cambiaron los datos.
  void _sync(MapCamera camera) {
    final places = widget.extras.places;
    final same =
        places.length == _shapes.length &&
        [
          for (var i = 0; i < places.length; i++)
            places[i].id == _shapes[i].place.id &&
                listEquals(places[i].ring, _shapes[i].place.ring),
        ].every((v) => v);
    final slot = widget.slot;
    final amounts = widget.extras.amounts(slot);
    final signature = [
      for (final p in places)
        '${p.id}:${amounts[p.id]}:${slot == null ? p.heat : 0}',
      for (final c in widget.heat)
        '${c.latitude},${c.longitude},${c.intensity}',
      slot?.id,
    ].join('|');
    if (same && signature == _signature) return;
    final origin = _origin ??= places.first.ring.first;
    final start = camera.projectAtZoom(origin, _baseZoom);
    Offset project(LatLng p) => camera.projectAtZoom(p, _baseZoom) - start;
    if (!same) {
      _shapes = [for (final p in places) _Shape.build(p, project)];
      _labelAt.clear();
    }
    _signature = signature;
    final top = amounts.values.fold(0.0, math.max);
    final heat = slot != null
        ? const <(Offset, double)>[]
        : [
            for (final c in widget.heat)
              (project(LatLng(c.latitude, c.longitude)), c.intensity),
          ];
    final next = <String, _Visual>{};
    for (var i = 0; i < _shapes.length; i++) {
      final place = places[i], shape = _shapes[i];
      final amount = amounts[place.id];
      var on = slot == null ? place.heat : 0.0;
      if (amount != null) on = math.max(on, .35 + .65 * amount / top);
      next[place.id] = (
        on: on,
        blobs: on <= 0 ? const [] : shape.blobs(heat, on),
      );
    }
    // Aparece, sube o se apaga suave.
    final first = _to.isEmpty;
    final t = Curves.easeInOut.transform(_change.value);
    _from = {
      for (final entry in _to.entries)
        entry.key: t >= .5
            ? entry.value
            : (_from[entry.key] ?? entry.value),
    };
    _gone = {
      for (final entry in _amounts.entries)
        if (!amounts.containsKey(entry.key)) entry.key: entry.value,
    };
    _to = next;
    _amounts = amounts;
    _cells = {};
    final still = MediaQuery.disableAnimationsOf(context);
    final moved = next.entries.any((e) => _from[e.key]?.on != e.value.on);
    if (first || still || !moved) {
      _from = next;
      _gone = const {};
      _change.value = 1;
    } else {
      _change.forward(from: 0);
    }
  }

  /// Dónde va cada monto sin pisar otro ni al conductor. Manda el monto mayor;
  /// de lejos se achica o se oculta.
  List<_Label> _labels(
    MapCamera camera,
    Map<String, double> amounts,
    List<Rect> taken,
    String? skip,
  ) {
    final order = [
      for (final s in _shapes)
        if (amounts.containsKey(s.place.id) && s.place.id != skip) s,
    ]..sort((a, b) {
      final amount = amounts[b.place.id]!.compareTo(amounts[a.place.id]!);
      if (amount != 0) return amount;
      if (a.place.id == widget.selectedZoneId) return -1;
      if (b.place.id == widget.selectedZoneId) return 1;
      return b.meters.compareTo(a.meters);
    });
    final metersPerPx =
        _shapes.first.unit * math.pow(2, _baseZoom - camera.zoom);
    final labels = <_Label>[];
    for (final shape in order) {
      final size = shape.meters / metersPerPx;
      if (size < 28) continue;
      final amount = amounts[shape.place.id]!;
      final text =
          '+${zoneExtraShortMoney(amount, widget.extras.currency)}';
      // Si grande no cabe en su barrio, se prueba chica.
      for (final small in [if (size >= 56) false, true]) {
        final base = small ? 13.0 : _textSize(amount);
        final measured = _measure(
          text,
          shape.place.id == widget.selectedZoneId ? base * 1.12 : base,
        );
        final width = measured.width + 6;
        final height = measured.height;
        Rect rect(Offset at) =>
            Rect.fromCenter(center: at, width: width, height: height);
        LatLng? point;
        // Si donde estaba sigue libre, no se mueve: al acercar no salta.
        final before = _labelAt[shape.place.id];
        for (final spot in [?before, ...shape.spots]) {
          final r = rect(camera.latLngToScreenOffset(spot));
          if (!taken.any(r.overlaps)) {
            point = spot;
            break;
          }
        }
        if (point == null) continue;
        taken.add(rect(camera.latLngToScreenOffset(point)));
        _labelAt[shape.place.id] = point;
        labels.add((
          id: shape.place.id,
          point: point,
          small: small,
          amount: amount,
        ));
        break;
      }
    }
    return labels;
  }

  @override
  Widget build(BuildContext context) {
    final camera = MapCamera.of(context);
    final extras = widget.extras;
    if (extras.places.isEmpty) return const SizedBox.shrink();
    _sync(camera);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final currency = extras.currency;
    final driver = widget.driver;
    final here = driver == null ? null : extras.placeAt(driver);
    final taken = <Rect>[];
    String? bubble;
    Rect? bubbleRect;
    if (driver != null) {
      final me = camera.latLngToScreenOffset(driver);
      taken.add(Rect.fromCircle(center: me, radius: _driverClear));
      if (here != null) {
        final amount = _amounts[here.id];
        bubble =
            'Estás en ${here.name}'
            '${amount == null ? '' : ' · +${zoneExtraShortMoney(amount, currency)}'}';
        bubbleRect = Rect.fromCenter(
          center: me.translate(0, -42),
          width: math.min(280, bubble.length * 7.2 + 28),
          height: 36,
        );
        taken.add(bubbleRect);
      }
    }
    final labels = _labels(camera, _amounts, taken, here?.id);
    Marker label(_Label l, {required bool leaving}) {
      final shape = _shapes.firstWhere((s) => s.place.id == l.id);
      return Marker(
        key: ValueKey('zone-label-${l.id}'),
        point: l.point,
        width: 130,
        height: _labelTouch,
        child: Center(
          child: FadeTransition(
            opacity: leaving ? ReverseAnimation(_change) : _appear(l.id),
            child: _Amount(
              key: ValueKey('zone-extra-${leaving ? 'gone-' : ''}${l.id}'),
              label: '+${zoneExtraShortMoney(l.amount, currency)}',
              semantics:
                  '${shape.place.name}, adicional de '
                  '${driverMoney(l.amount, currency)}',
              size: l.small ? 13 : _textSize(l.amount),
              selected: l.id == widget.selectedZoneId,
              onTap: leaving ? null : () => widget.onZone(l.id),
            ),
          ),
        ),
      );
    }

    return Stack(
      children: [
        MobileLayerTransformer(
          child: IgnorePointer(
            child: RepaintBoundary(
              child: CustomPaint(
                key: const ValueKey('zone-extra-map'),
                size: Size.infinite,
                painter: ZoneExtrasPainter._(
                  camera: camera,
                  origin: _origin!,
                  shapes: _shapes,
                  from: _from,
                  to: _to,
                  progress: _change,
                  selectedId: widget.selectedZoneId,
                  dark: dark,
                  cells: _cells,
                ),
              ),
            ),
          ),
        ),
        MarkerLayer(
          rotate: true,
          markers: [
            for (final s in _shapes)
              if (_gone[s.place.id] case final double amount
                  when s.spots.isNotEmpty)
                label((
                  id: s.place.id,
                  point: _labelAt[s.place.id] ?? s.spots.first,
                  small: false,
                  amount: amount,
                ), leaving: true),
            for (final l in labels) label(l, leaving: false),
            if (bubble != null)
              Marker(
                point: driver!,
                width: 290,
                height: 62,
                alignment: Alignment.topCenter,
                child: IgnorePointer(
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: _Bubble(
                      key: const ValueKey('zone-extra-me'),
                      text: bubble,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }

  /// Un monto que antes no estaba aparece de a poco.
  Animation<double> _appear(String id) =>
      _change.isCompleted || (_from[id]?.on ?? 0) > 0
      ? kAlwaysCompleteAnimation
      : _change;

  final _measured = <(String, double), Size>{};

  Size _measure(String text, double size) =>
      _measured.putIfAbsent((text, size), () {
        final painter = TextPainter(
          text: TextSpan(
            text: text,
            style: TextStyle(fontSize: size, fontWeight: FontWeight.w900),
          ),
          textDirection: TextDirection.ltr,
          maxLines: 1,
        )..layout();
        final result = painter.size;
        painter.dispose();
        return result;
      });

  double _textSize(double amount) {
    final amounts = _amounts.values.toSet().toList()..sort();
    if (amounts.length < 2) return 17.5;
    final i = math.max(0, amounts.indexOf(amount));
    return 15.5 + 4.5 * i / (amounts.length - 1);
  }
}

/// «+$300»: blanco con sombra o azul marino con halo; se toca en 44 de alto.
class _Amount extends StatelessWidget {
  final String label;
  final String semantics;
  final double size;
  final bool selected;
  final VoidCallback? onTap;
  const _Amount({
    super.key,
    required this.label,
    required this.semantics,
    required this.size,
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
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minWidth: _labelTouch,
          minHeight: _labelTouch,
        ),
        child: Center(
          widthFactor: 1,
          child: SizedBox(
            height: _labelHeight,
            child: Center(
              widthFactor: 1,
              child: Text(
                label,
                maxLines: 1,
                textScaler: TextScaler.noScaling,
                style: TextStyle(
                  color: Theme.of(context).brightness == Brightness.dark
                      ? Colors.white
                      : zoneExtraNavy,
                  fontSize: selected ? size * 1.12 : size,
                  fontWeight: FontWeight.w900,
                  shadows: Theme.of(context).brightness == Brightness.dark
                      ? _labelShadows
                      : _labelHalo,
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Globo sobre el conductor: en qué barrio está y cuánto suma.
class _Bubble extends StatelessWidget {
  final String text;
  const _Bubble({super.key, required this.text});

  static bool _dark(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark;

  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: _dark(context) ? Colors.white : zoneExtraNavy,
        borderRadius: BorderRadius.circular(18),
        boxShadow: const [
          BoxShadow(
            color: Color(0x73050F28),
            blurRadius: 14,
            offset: Offset(0, 5),
          ),
        ],
      ),
      child: Text(
        text,
        maxLines: 1,
        textScaler: TextScaler.noScaling,
        style: TextStyle(
          color: _dark(context) ? const Color(0xFF0B1B3F) : Colors.white,
          fontSize: 13,
          fontWeight: FontWeight.w800,
        ),
      ),
    ),
  );
}
