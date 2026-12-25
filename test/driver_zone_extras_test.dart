import 'dart:math' as math;

import 'package:expressdelivery/driver_zone_extras.dart';
import 'package:expressdelivery/driver_zone_extras_ui.dart';
import 'package:expressdelivery/express_account_pages.dart';
import 'package:expressdelivery/services/express_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

const _grid = HexGrid(lat: -14.8333, lng: -64.9);

/// Cuadritos a distancia [from]..[to] (en pasos) del origen.
List<HexCell> _disc(int to, {int from = 0}) => [
  for (var q = -to; q <= to; q++)
    for (var r = -to; r <= to; r++)
      if ([q.abs(), r.abs(), (q + r).abs()].reduce(math.max) case final d
          when d >= from && d <= to)
        (q: q, r: r),
];

/// El mapa con solo la capa de zonas, en un teléfono de 360 de ancho.
Future<MapController> _layer(
  WidgetTester tester,
  List<ZoneExtraZone> zones, {
  required double zoom,
  LatLng? driver,
}) async {
  tester.view.physicalSize = const Size(360, 640);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final map = MapController();
  final slot = ZoneExtraSlot(id: 's', start: 0, end: 60, zones: zones);
  await tester.pumpWidget(
    MaterialApp(
      home: FlutterMap(
        mapController: map,
        options: MapOptions(
          initialCenter: _grid.center((q: 0, r: 0)),
          initialZoom: zoom,
        ),
        children: [
          DriverZoneExtrasLayer(
            extras: ZoneExtras(enabled: true, grid: _grid, slots: [slot]),
            slot: slot,
            selectedZoneId: null,
            driver: driver,
            onZone: (_) {},
          ),
        ],
      ),
    ),
  );
  await tester.pump();
  return map;
}

ZoneExtraZone _zone(String id, double amount, List<HexCell> cells) =>
    ZoneExtraZone(id: id, name: id, amount: amount, cells: cells);

List<Polygon> _polygons(WidgetTester tester, String key) {
  final found = find.byKey(ValueKey(key));
  return found.evaluate().isEmpty
      ? const []
      : tester.widget<PolygonLayer>(found).polygons.cast<Polygon>();
}

/// Lo que se ve de cada etiqueta (sin la zona táctil invisible).
List<Rect> _pills(WidgetTester tester) => [
  for (final pill
      in find
          .byWidgetPredicate(
            (w) =>
                w.key is ValueKey<String> &&
                (w.key! as ValueKey<String>).value.startsWith('zone-extra-') &&
                w is! PolygonLayer,
          )
          .evaluate())
    tester.getRect(
      find
          .descendant(
            of: find.byWidget(pill.widget),
            matching: find.byType(DecoratedBox),
          )
          .first,
    ),
];

Map<String, dynamic> _raw({
  String current = 's2',
  bool enabled = true,
  bool capped = false,
  bool done = false,
  String currency = 'BOB',
}) => {
  'enabled': enabled,
  'currency': currency,
  'grid': {'lat': -14.8333, 'lng': -64.9, 'radius': 50},
  'current_slot': current,
  'capped': capped,
  'driver_done': done,
  'slots': [
    {
      'id': 's2',
      'start': 1020,
      'end': 1140,
      'zones': [
        {
          'id': 'c',
          'name': 'Centro',
          'amount': 2,
          'cells': ['0,0', '1,0', '0,1'],
        },
        {
          'id': 't',
          'name': 'Terminal',
          'amount': 3,
          'cells': ['5,2'],
        },
      ],
    },
    {
      'id': 's3',
      'start': 1140,
      'end': 1260,
      'zones': [
        {
          'id': 'n',
          'name': 'Norte',
          'amount': '1',
          'cells': ['-3,4', 'mal'],
        },
      ],
    },
  ],
};

class _Service extends ExpressService {
  Map<String, dynamic> extras = _raw();
  Map<String, dynamic> amounts = {'fijo': 2};
  final asked = <List<String>>[];

  @override
  Future<Map<String, dynamic>> driverZoneExtras() async => extras;

  @override
  Future<Map<String, dynamic>> driverZoneExtrasForRequests(
    List<String> ids,
  ) async {
    asked.add(ids);
    return amounts;
  }

  @override
  Future<Object?> driverZoneExtraTrip(String tripId) async => {
    'amount': 2,
    'status': 'reserved',
    'zone_name': 'Centro',
    'currency': 'BOB',
  };
}

DriverZoneExtrasController _controller(_Service service) =>
    DriverZoneExtrasController(
      service,
      clock: () => DateTime(2026, 12, 24, 17, 30),
    );

void main() {
  setUp(() => DriverZoneExtrasController.preferExtras = true);

  group('rejilla', () {
    test('(0,0) es el origen y el centro vuelve a su clave', () {
      final origin = _grid.center((q: 0, r: 0));
      expect(origin.latitude, -14.8333);
      expect(origin.longitude, -64.9);
      for (var q = -20; q <= 20; q++) {
        for (var r = -20; r <= 20; r++) {
          expect(_grid.cellAt(_grid.center((q: q, r: r))), (q: q, r: r));
        }
      }
      expect(hexOfKey('-3,4'), (q: -3, r: 4));
      expect(hexKey((q: -3, r: 4)), '-3,4');
      expect(hexOfKey('3'), isNull);
    });

    test('el contorno no repite los lados compartidos', () {
      expect(_grid.outline([(q: 0, r: 0)]).single, hasLength(7));
      // Dos vecinos: 12 lados menos el compartido por ambos.
      expect(_grid.outline([(q: 0, r: 0), (q: 1, r: 0)]).single, hasLength(11));
      // Separados: un contorno cada uno.
      expect(_grid.outline([(q: 0, r: 0), (q: 5, r: 0)]), hasLength(2));
    });
  });

  group('respuesta del servidor', () {
    test('lee horarios y zonas y descarta lo que no entiende', () {
      final extras = ZoneExtras.parse(_raw());
      expect(extras.visible, isTrue);
      expect(extras.slots.map((s) => s.short), ['17 a 19', '19 a 21']);
      expect(extras.slots.first.long, 'de 17:00 a 19:00');
      expect(extras.slots.last.zones.single.cells, [(q: -3, r: 4)]);
      expect(extras.level(3), 3);
      for (final bad in [
        null,
        'x',
        <String, dynamic>{},
        {'enabled': true},
      ]) {
        expect(ZoneExtras.parse(bad).visible, isFalse);
      }
    });

    test('apagado o sin horarios hoy no se muestra', () {
      expect(ZoneExtras.parse(_raw(enabled: false)).visible, isFalse);
      expect(ZoneExtras.parse({..._raw(), 'slots': []}).visible, isFalse);
    });

    test('con otros montos el tono es relativo', () {
      final raw = _raw(currency: 'CLP');
      final zones = ((raw['slots'] as List).first as Map)['zones'] as List;
      (zones[0] as Map)['amount'] = 200;
      (zones[1] as Map)['amount'] = 500;
      (((raw['slots'] as List).last as Map)['zones'] as List).first['amount'] =
          100;
      final extras = ZoneExtras.parse(raw);
      expect([100.0, 200.0, 500.0].map(extras.level), [1, 2, 3]);
      expect(zoneExtraLabel(200, 'CLP'), r'+ $ 200');
    });
  });

  test('textos de la tarjeta según zona, hora y topes', () {
    final extras = ZoneExtras.parse(_raw());
    final now = extras.slots.first, later = extras.slots.last;
    final here = _grid.center((q: 0, r: 0));
    expect(zoneExtraCardText(extras, now, driver: here), (
      'Estás en + Bs 2 por viaje',
      'Ahora, de 17:00 a 19:00 · Solo precio fijo',
    ));
    expect(zoneExtraCardText(extras, now).$1, 'Aquí no hay adicional ahora');
    expect(
      zoneExtraCardText(extras, now, selectedZoneId: 't').$1,
      'Terminal: + Bs 3 por viaje',
    );
    expect(zoneExtraCardText(extras, later, driver: here), (
      'Aquí pagará sin adicional',
      'Hoy, de 19:00 a 21:00 · Solo precio fijo',
    ));
    expect(
      zoneExtraCardText(extras, later, driver: _grid.center((q: -3, r: 4))).$1,
      'Aquí pagará + Bs 1 por viaje',
    );
    expect(
      zoneExtraCardText(ZoneExtras.parse(_raw(capped: true)), now).$1,
      'Hoy ya no quedan adicionales',
    );
    expect(
      zoneExtraCardText(ZoneExtras.parse(_raw(done: true)), now).$1,
      'Ya completaste tus adicionales de hoy',
    );
  });

  test(
    'al cambiar de horario la selección vuelve sola a la hora actual',
    () async {
      final service = _Service();
      final controller = _controller(service);
      addTearDown(controller.dispose);
      await controller.refresh();
      expect(controller.slot!.id, 's2');
      controller.selectSlot('s3');
      await controller.refresh();
      expect(controller.slot!.id, 's3', reason: 'se respeta lo que miraba');
      service.extras = _raw(current: 's3');
      await controller.refresh();
      expect(controller.slot!.id, 's3');
      controller.selectSlot('s2');
      service.extras = _raw(current: 's2');
      await controller.refresh();
      expect(controller.slot!.id, 's2');
    },
  );

  test('solo precio fijo, una sola consulta por lote', () async {
    final service = _Service()..amounts = {'fijo': 2, 'oferta': 2};
    final controller = _controller(service);
    addTearDown(controller.dispose);
    final rides = [
      {'id': 'fijo', 'pricing_mode': 'fixed', 'proposed_fare': 5},
      {'id': 'oferta', 'pricing_mode': 'offer', 'proposed_fare': 5},
    ];
    await controller.ensureRequests(rides);
    await controller.ensureRequests(rides);
    expect(service.asked, [
      ['fijo'],
    ]);
    expect(
      controller.requestNote(rides.first),
      'Adicional de la zona: + Bs 2 a tu billetera. '
      'Ganas Bs 7 en total.',
    );
    expect(controller.requestNote(rides.last), isNull);
  });

  test('viaje y cobro', () async {
    final controller = _controller(_Service());
    addTearDown(controller.dispose);
    await controller.ensureTrip('v1', 'in_progress');
    expect(
      controller.tripNote({'id': 'v1'}),
      'Adicional de la zona: + Bs 2 a tu billetera al terminar.',
    );
    expect(
      controller.cashDetail({'id': 'v1'}, 'Bs 5'),
      'Al pasajero cóbrale solo Bs 5. Express te suma Bs 2 de adicional en '
      'tu billetera.',
    );
    expect(controller.tripNote({'id': 'otro'}), isNull);
  });

  test('la billetera lo llama «Adicional de zona»', () {
    final text = driverMovementText({
      'type': 'adjustment',
      'reference': 'zone_extra:Centro',
    });
    expect((text.label, text.note), ('Adicional de zona', 'Centro'));
  });

  testWidgets('mapa: un monto por zona, se toca y muestra la tarjeta', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final controller = _controller(_Service());
    await controller.refresh();
    final driver = _grid.center((q: 0, r: 0));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListenableBuilder(
            listenable: controller,
            builder: (context, _) => Column(
              children: [
                Expanded(
                  child: FlutterMap(
                    options: MapOptions(
                      initialCenter: _grid.center((q: 2, r: 1)),
                      initialZoom: 16,
                    ),
                    children: [
                      DriverZoneExtrasLayer(
                        extras: controller.data,
                        slot: controller.slot!,
                        selectedZoneId: controller.selectedZoneId,
                        driver: driver,
                        onZone: controller.toggleZone,
                      ),
                    ],
                  ),
                ),
                DriverZoneExtrasCard(controller: controller, driver: driver),
              ],
            ),
          ),
        ),
      ),
    );
    expect(find.text('+ Bs 2'), findsOneWidget);
    expect(find.text('Estás en + Bs 2 por viaje'), findsOneWidget);
    await tester.tap(find.text('+ Bs 3'));
    await tester.pumpAndSettle();
    expect(find.text('Terminal: + Bs 3 por viaje'), findsOneWidget);
    await tester.tap(find.text('19 a 21'));
    await tester.pumpAndSettle();
    expect(find.text('+ Bs 1'), findsOneWidget);
    expect(find.text('Aquí pagará sin adicional'), findsOneWidget);
    await tester.tap(find.byTooltip('Cómo funcionan los adicionales'));
    await tester.pumpAndSettle();
    expect(find.text('Solo viajes a precio fijo'), findsOneWidget);
    await tester.tap(find.text('Entendido'));
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox());
    controller.dispose();
    expect(tester.takeException(), isNull);
  });

  group('nivel de detalle', () {
    test('cuadritos de 50 m si el servidor no dice otra cosa', () {
      final raw = _raw();
      (raw['grid'] as Map).remove('radius');
      expect(ZoneExtras.parse(raw).grid.radius, 50);
      expect(
        [zoneExtraDetail(8), zoneExtraDetail(18), zoneExtraDetail(60)],
        [0, .5, 1],
      );
    });

    test('misma cuenta de cuadritos que el panel (radio 50)', () {
      // La misma tabla está en la prueba del panel.
      expect(
        [
          for (final (x, y) in [(0, 0), (87, 0), (43, 75), (-260, 140)])
            hexKey(_grid.cellAt(_grid.point(x * 1.0, y * 1.0))),
          hexKey(_grid.cellAt(const LatLng(-14.8301, -64.8962))),
          hexKey(_grid.cellAt(const LatLng(-14.84, -64.91))),
        ],
        ['0,0', '1,0', '0,1', '-4,2', '2,5', '-7,-10'],
      );
    });

    test('el área de un anillo tiene hueco y al suavizar quedan rectas', () {
      final ring = _grid.areas(_disc(6, from: 4)).single;
      expect(ring.holes, hasLength(1));
      expect(_grid.areas([(q: 0, r: 0), (q: 9, r: 0)]), hasLength(2));
      // Una fila de cuadritos: el borde dentado se vuelve una línea recta.
      final row = [for (var q = 0; q < 8; q++) (q: q, r: 0)];
      int heights(double smooth) => _grid
          .areas(row, smooth: smooth)
          .single
          .outer
          .where(
            (p) =>
                p.latitude > _grid.lat &&
                p.longitude > _grid.center((q: 1, r: 0)).longitude &&
                p.longitude < _grid.center((q: 6, r: 0)).longitude,
          )
          .map((p) => (p.latitude * 1e7).round())
          .toSet()
          .length;
      expect(heights(0), 2);
      expect(heights(1), 1);
    });

    testWidgets('de lejos solo el polígono; de cerca, cuadritos a la vista', (
      tester,
    ) async {
      final cells = _disc(11);
      final map = await _layer(tester, [_zone('z', 500, cells)], zoom: 12.5);
      expect(_polygons(tester, 'zone-extra-cells'), isEmpty);
      final area = _polygons(tester, 'zone-extra-areas').single;
      expect(area.color!.a, inInclusiveRange(.35, .45));

      map.move(_grid.center((q: 0, r: 0)), 14.5);
      await tester.pump();
      final half = _polygons(tester, 'zone-extra-cells');
      expect(half, isNotEmpty);
      expect(half.first.borderColor.a, inExclusiveRange(0, 1));

      map.move(_grid.center((q: 0, r: 0)), 18);
      await tester.pump();
      final near = _polygons(tester, 'zone-extra-cells');
      expect(near.length, inExclusiveRange(0, cells.length / 3));
      expect(near.first.borderStrokeWidth, 1);
      expect(_polygons(tester, 'zone-extra-areas'), hasLength(1));
    });

    testWidgets('cada monto dentro de su zona y sin pisarse', (tester) async {
      final ring = _disc(9, from: 5), inner = _disc(4);
      final zones = [_zone('anillo', 200, ring), _zone('centro', 500, inner)];
      final driver = _grid.center((q: 0, r: 0));
      for (final zoom in [13.5, 14.5, 16.0]) {
        await _layer(tester, zones, zoom: zoom, driver: driver);
        final markers = tester
            .widget<MarkerLayer>(find.byType(MarkerLayer))
            .markers;
        expect(markers, isNotEmpty);
        for (final marker in markers) {
          final key = (marker.child as Center).child!.key! as ValueKey<String>;
          final zone = zones.firstWhere((z) => key.value.endsWith(z.id));
          expect(
            zone.contains(_grid.cellAt(marker.point)),
            isTrue,
            reason: '${zone.id} a $zoom',
          );
        }
        final pills = _pills(tester);
        final me = MapCamera.of(
          tester.element(find.byType(MarkerLayer)),
        ).latLngToScreenOffset(driver);
        for (var i = 0; i < pills.length; i++) {
          expect(pills[i].contains(me), isFalse, reason: 'tapa al conductor');
          for (var j = i + 1; j < pills.length; j++) {
            expect(pills[i].overlaps(pills[j]), isFalse);
          }
        }
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('de lejos se achica, se oculta o queda la de mayor monto', (
      tester,
    ) async {
      final zones = [
        _zone('menor', 100, [for (final c in _disc(2)) (q: c.q - 3, r: c.r)]),
        _zone('mayor', 300, [for (final c in _disc(2)) (q: c.q + 3, r: c.r)]),
      ];
      await _layer(tester, zones, zoom: 16);
      expect(_pills(tester), hasLength(2));
      expect(_pills(tester).first.height, 30);
      expect(
        tester.getSize(find.byKey(const ValueKey('zone-extra-mayor'))).height,
        greaterThanOrEqualTo(44),
      );
      await tester.pumpWidget(const SizedBox());
      await _layer(tester, zones, zoom: 13.4);
      expect(find.byKey(const ValueKey('zone-extra-mayor')), findsOneWidget);
      expect(find.byKey(const ValueKey('zone-extra-menor')), findsNothing);
      expect(_pills(tester).single.height, 22);
      await tester.pumpWidget(const SizedBox());
      await _layer(tester, zones, zoom: 11);
      expect(_pills(tester), isEmpty);
    });

    testWidgets('al acercar, el monto no salta de cuadrito', (tester) async {
      final map = await _layer(
        tester,
        [_zone('a', 300, _disc(4))],
        zoom: 15.5,
        driver: _grid.center((q: 0, r: 0)),
      );
      LatLng at() => tester
          .widget<MarkerLayer>(find.byType(MarkerLayer).last)
          .markers
          .single
          .point;
      final before = at();
      for (var zoom = 15.6; zoom < 17; zoom += .1) {
        map.move(map.camera.center, zoom);
        await tester.pump();
        expect(at(), before, reason: 'zoom $zoom');
      }
    });
  });
}
