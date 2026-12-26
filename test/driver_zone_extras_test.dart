import 'dart:convert';
import 'dart:io';

import 'package:expressdelivery/driver_zone_extras.dart';
import 'package:expressdelivery/driver_zone_extras_ui.dart';
import 'package:expressdelivery/express_account_pages.dart';
import 'package:expressdelivery/services/express_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

/// Los 11 barrios de Iquique del modelo aprobado.
final _barrios =
    (jsonDecode(File('test/fixtures/barrios_iquique.json').readAsStringSync())
            as List)
        .cast<Map<String, dynamic>>();

/// Dentro de Mercado y dentro de Cavancha.
const _mercado = LatLng(-20.2258, -70.1403);
const _cavancha = LatLng(-20.2351, -70.1473);
const _medio = LatLng(-20.2235, -70.1440);
const _mar = LatLng(-20.2300, -70.1700);

Map<String, dynamic> _raw({
  String? current = 's2',
  bool enabled = true,
  bool capped = false,
  bool done = false,
  Map<String, num> amounts = const {'Mercado': 300, 'Cavancha': 500},
  Map<String, num> heat = const {'Mercado': .6, 'Cavancha': .9, 'Centro': .3},
  String source = 'schedule',
  List<Object>? slots,
}) => {
  'enabled': enabled,
  'currency': 'CLP',
  'current_slot': current,
  'capped': capped,
  'driver_done': done,
  'pays_rides': true,
  'pays_parcels': false,
  'places': [
    for (final b in _barrios)
      {
        'id': b['name'],
        'name': b['name'],
        'polygon': b['polygon'],
        'heat': heat[b['name']] ?? 0,
        'amount': amounts[b['name']],
        'source': amounts[b['name']] == null ? null : source,
      },
  ],
  'slots':
      slots ??
      [
        {
          'id': 's2',
          'start': 1020,
          'end': 1140,
          'zones': [
            {'id': 'a', 'place_id': 'Mercado', 'amount': 300},
            {'id': 'b', 'place_id': 'Cavancha', 'amount': '500'},
          ],
        },
        {
          'id': 's3',
          'start': 1140,
          'end': 1260,
          'zones': [
            {'id': 'c', 'place_id': 'Zofri', 'amount': 800},
            {'id': 'd', 'place_id': null, 'amount': 800},
          ],
        },
      ],
};

class _Service extends ExpressService {
  Map<String, dynamic> extras = _raw();
  Map<String, dynamic> amounts = {'fijo': 300, 'oferta': 300};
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

class _FailingService extends _Service {
  @override
  Future<Map<String, dynamic>> driverZoneExtras() async =>
      throw Exception('sin red');
}

DriverZoneExtrasController _controller([_Service? service]) =>
    DriverZoneExtrasController(
      service ?? _Service(),
      clock: () => DateTime(2026, 12, 24, 17, 30),
    );

void _phone(WidgetTester tester, [Size size = const Size(390, 844)]) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// El mapa con solo la capa de barrios.
Widget _map(
  MapController map,
  ZoneExtras extras, {
  double zoom = 13.6,
  LatLng center = _medio,
  LatLng? driver,
  String? selected,
  ZoneExtraSlot? slot,
  VoidCallback? onRefresh,
  bool reduce = false,
  bool ticking = true,
}) => MaterialApp(
  home: Builder(
    builder: (context) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: reduce),
      child: TickerMode(
        enabled: ticking,
        child: FlutterMap(
          mapController: map,
          options: MapOptions(initialCenter: center, initialZoom: zoom),
          children: [
            DriverZoneExtrasLayer(
              extras: extras,
              slot: slot,
              selectedZoneId: selected,
              driver: driver,
              onZone: (_) {},
              onRefresh: onRefresh,
            ),
          ],
        ),
      ),
    ),
  ),
);

ZoneExtrasPainter _painter(WidgetTester tester) =>
    tester
            .widget<CustomPaint>(find.byKey(const ValueKey('zone-extra-map')))
            .painter!
        as ZoneExtrasPainter;

/// Los montos a la vista, por barrio.
Map<String, Marker> _labels(WidgetTester tester) => {
  for (final m in tester.widget<MarkerLayer>(find.byType(MarkerLayer)).markers)
    if (m.key case ValueKey<String>(
      :final value,
    ) when value.startsWith('zone-label-'))
      value.substring('zone-label-'.length): m,
};

void main() {
  group('respuesta del servidor', () {
    test('lee barrios y horarios y descarta lo que no entiende', () {
      final raw = _raw();
      raw['places'] = <Object>[
        ...raw['places'] as List,
        {'id': 'x', 'polygon': 'mal'},
        {
          'id': 'y',
          'polygon': [
            [1, 2],
            [3, 4],
          ],
        },
        {'polygon': []},
        'x',
      ];
      final extras = ZoneExtras.parse(raw);
      expect(extras.visible, isTrue);
      expect(extras.places, hasLength(11));
      expect(extras.slots.map((s) => s.short), ['17 a 19', '19 a 21']);
      expect(extras.slots.first.amountOf('Cavancha'), 500);
      expect(extras.slots.last.zones, hasLength(1));
      expect(extras.amounts(), {'Mercado': 300, 'Cavancha': 500});
      expect(extras.amounts(extras.slots.last), {'Zofri': 800});
      expect(extras.placeAt(_mercado)!.name, 'Mercado');
      expect(extras.placeAt(_cavancha)!.name, 'Cavancha');
      expect(extras.placeAt(_mar), isNull);
    });

    test('nunca lanza y con la forma vieja se ve el mapa de siempre', () {
      for (final bad in [
        null,
        'x',
        <String, dynamic>{},
        {'enabled': true},
        {'enabled': true, 'places': 3, 'slots': 'x'},
        {
          'enabled': true,
          'places': [
            {
              'id': 'a',
              'polygon': [
                null,
                1,
                ['x', 'y'],
              ],
            },
          ],
        },
        // La forma vieja: rejilla y cuadritos.
        {
          'enabled': true,
          'grid': {'lat': -20.2, 'lng': -70.1, 'radius': 50},
          'slots': [
            {
              'start': 1,
              'end': 2,
              'zones': [
                {
                  'amount': 2,
                  'cells': ['0,0'],
                },
              ],
            },
          ],
        },
      ]) {
        expect(ZoneExtras.parse(bad).visible, isFalse, reason: '$bad');
      }
      expect(ZoneExtras.parse(_raw(enabled: false)).visible, isFalse);
    });

    test('solo demanda, sin horarios, también se ve', () {
      final extras = ZoneExtras.parse(_raw(slots: [], current: null));
      expect(extras.visible, isTrue);
    });

    test('con tope o máximo del conductor no se promete monto', () {
      expect(ZoneExtras.parse(_raw(capped: true)).amounts(), isEmpty);
      expect(ZoneExtras.parse(_raw(done: true)).amounts(), isEmpty);
    });
  });

  test('textos de la tarjeta', () {
    final extras = ZoneExtras.parse(_raw());
    expect(zoneExtraCardText(extras, driver: _mercado), (
      r'Estás en Mercado · + $300 por viaje',
      'Ahora, de 17:00 a 19:00 · Precio fijo y ofertados',
    ));
    expect(
      zoneExtraCardText(
        ZoneExtras.parse(_raw(source: 'demand')),
        driver: _mercado,
      ).$2,
      'Ahora · Piden mucho aquí · Precio fijo y ofertados',
    );
    expect(
      zoneExtraCardText(extras, selectedZoneId: 'Cavancha').$1,
      r'Cavancha · + $500 por viaje',
    );
    expect(
      zoneExtraCardText(extras, selectedZoneId: 'Centro').$1,
      'Centro · sin adicional ahora',
    );
    expect(
      zoneExtraCardText(
        ZoneExtras.parse(_raw(amounts: {'Cavancha': 500})),
        driver: _mercado,
      ),
      ('Mercado · sin adicional ahora', r'Más cerca: Cavancha + $500'),
    );
    expect(
      zoneExtraCardText(ZoneExtras.parse(_raw(amounts: {})), driver: _mercado),
      (
        'Mercado · sin adicional ahora',
        'Ahora, de 17:00 a 19:00 · Precio fijo y ofertados',
      ),
    );
    expect(
      zoneExtraCardText(extras, driver: _mar).$1,
      'Aquí no hay adicional ahora',
    );
    expect(
      zoneExtraCardText(extras, slot: extras.slots.last, driver: _mercado),
      ('Mercado · sin adicional', 'De 19:00 a 21:00 · Precio fijo y ofertados'),
    );
    expect(
      zoneExtraCardText(ZoneExtras.parse(_raw(capped: true))).$1,
      'Hoy ya no quedan adicionales',
    );
    expect(
      zoneExtraCardText(ZoneExtras.parse(_raw(done: true))).$1,
      'Ya completaste tus adicionales de hoy',
    );
  });

  test(
    '«Ahora» vuelve y al cambiar de horario la vista se pone al día',
    () async {
      final service = _Service();
      final controller = _controller(service);
      addTearDown(controller.dispose);
      await controller.refresh();
      expect(controller.slot, isNull);
      controller.selectSlot('s3');
      await controller.refresh();
      expect(controller.slot!.id, 's3', reason: 'se respeta lo que miraba');
      controller.selectSlot('s2');
      expect(controller.slot, isNull, reason: 's2 es ahora');
      controller.selectSlot('s3');
      service.extras = _raw(current: 's3');
      await controller.refresh();
      expect(controller.slot, isNull);
    },
  );

  test('precio fijo y ofertados, una consulta por lote', () async {
    final service = _Service();
    final controller = _controller(service);
    addTearDown(controller.dispose);
    final rides = [
      {
        'id': 'fijo',
        'pricing_mode': 'fixed',
        'proposed_fare': 2000,
        'currency': 'CLP',
      },
      {
        'id': 'oferta',
        'pricing_mode': 'offer',
        'proposed_fare': 2000,
        'currency': 'CLP',
      },
      {'id': 'pedido', '_express_delivery': true},
    ];
    await controller.ensureRequests(rides);
    await controller.ensureRequests(rides);
    expect(service.asked, [
      ['fijo', 'oferta'],
    ]);
    expect(
      controller.requestNote(rides[0]),
      r'Adicional de la zona: + $ 300 a tu billetera. '
      r'Ganas $ 2.300 en total.',
    );
    expect(
      controller.requestNote(rides[1]),
      r'Adicional de la zona: + $ 300 a tu billetera. '
      'Se suma a lo que acuerden.',
    );
    expect(controller.requestNote(rides[2]), isNull);
  });

  test('si cambia lo que paga, la solicitud se vuelve a consultar', () async {
    final service = _Service();
    final controller = _controller(service);
    addTearDown(controller.dispose);
    final rides = [
      {'id': 'fijo', 'proposed_fare': 2000},
    ];
    await controller.refresh();
    await controller.ensureRequests(rides);
    await controller.refresh();
    await controller.ensureRequests(rides);
    expect(service.asked, hasLength(1));
    service
      ..extras = _raw(amounts: {})
      ..amounts = {};
    await controller.refresh();
    await controller.ensureRequests(rides);
    expect(service.asked, hasLength(2));
    expect(controller.requestNote(rides.first), isNull);
  });

  test('el calor normal espera a saber si hay adicionales', () async {
    final service = _Service();
    final controller = _controller(service);
    expect(controller.answered, isFalse);
    await controller.refresh();
    expect(controller.answered, isTrue);
    expect(controller.showing, isTrue);
    controller.dispose();

    // Si la consulta falla, el conductor no se queda sin el calor normal.
    final failing = _controller(_FailingService());
    var changes = 0;
    failing.addListener(() => changes++);
    await failing.refresh();
    expect(failing.answered, isTrue);
    expect(failing.showing, isFalse);
    expect(changes, 1);
    failing.dispose();

    final home = File('lib/video_style_home.dart').readAsStringSync();
    expect(
      home,
      matches(
        RegExp(
          r'!zoneExtras\.answered \|\|\s+zoneExtras\.showing \|\|\s+'
          r'driverHeatCells\.isEmpty\s+\? const SizedBox\.shrink\(\)',
        ),
      ),
    );
  });

  test('apagado no vuelve a consultar solicitudes', () async {
    final service = _Service()..extras = _raw(enabled: false);
    final controller = _controller(service);
    addTearDown(controller.dispose);
    await controller.refresh();
    expect(controller.showing, isFalse);
    await controller.ensureRequests([
      {'id': 'fijo'},
    ]);
    expect(service.asked, isEmpty);
  });

  test('viaje y cobro', () async {
    final controller = _controller();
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

  test('el Inicio solo cambia con los adicionales a la vista', () {
    final home = File('lib/video_style_home.dart').readAsStringSync();
    // Con y sin adicionales, el Inicio usa el mismo mapa base.
    expect(
      home,
      contains('if (!driverVectorMapTest) _expressMapTileLayer(context),'),
    );
    expect(home, contains('dark: _riderHomeDark(context),'));
    for (final gone in ['express_night_map', 'ExpressNightBasemap', 'night:']) {
      expect(home, isNot(contains(gone)));
    }
    expect(File('lib/express_night_map.dart').existsSync(), isFalse);
    expect(home, isNot(contains('_driverNightTheme')));
    expect(home, isNot(contains('data: mapTheme')));
    // Apagado: el mapa de calor de siempre.
    expect(home, contains('DriverHeatLayer(cells: driverHeatCells)'));
    final ui = File('lib/driver_zone_extras_ui.dart').readAsStringSync();
    expect(ui, isNot(contains('DriverZoneExtrasSwitch')));
    expect(ui.toLowerCase(), isNot(contains('solo precio fijo')));
    expect(ui.toLowerCase(), isNot(contains('pasajeros pidiendo')));
  });

  testWidgets('tarjeta: montos, toque, otra hora, Ahora y ayuda', (
    tester,
  ) async {
    _phone(tester);
    final service = _Service();
    final controller = _controller(service);
    await controller.refresh();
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
                      initialCenter: _medio,
                      initialZoom: 13.6,
                      onTap: (_, p) => controller.tapAt(p),
                    ),
                    children: [
                      DriverZoneExtrasLayer(
                        extras: controller.data,
                        slot: controller.slot,
                        selectedZoneId: controller.selectedZoneId,
                        driver: _mercado,
                        onZone: controller.toggleZone,
                      ),
                    ],
                  ),
                ),
                DriverZoneExtrasCard(controller: controller, driver: _mercado),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text(r'Estás en Mercado · + $300 por viaje'), findsOneWidget);
    expect(find.text(r'Estás en Mercado · +$300'), findsOneWidget);
    await tester.tap(find.text(r'+$500'));
    await tester.pumpAndSettle();
    expect(find.text(r'Cavancha · + $500 por viaje'), findsOneWidget);
    await tester.tap(find.text('19 a 21'));
    await tester.pumpAndSettle();
    expect(find.text(r'+$800'), findsOneWidget);
    expect(find.text(r'+$500'), findsNothing);
    expect(find.text('Mercado · sin adicional'), findsOneWidget);
    await tester.tap(find.text('17 a 19'));
    await tester.pumpAndSettle();
    expect(find.text(r'+$500'), findsOneWidget);
    // Entre horarios aparece «Ahora».
    expect(find.text('Ahora'), findsNothing);
    service.extras = _raw(current: null, source: 'demand');
    await controller.refresh();
    await tester.pumpAndSettle();
    await tester.tap(find.text('19 a 21'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ahora'));
    await tester.pumpAndSettle();
    expect(find.text(r'+$500'), findsOneWidget);
    await tester.tap(find.byTooltip('Cómo funcionan los adicionales'));
    await tester.pumpAndSettle();
    expect(find.text('El azul muestra dónde piden'), findsOneWidget);
    expect(find.text('Precio fijo y ofertados'), findsOneWidget);
    expect(find.textContaining('se paga el mayor'), findsOneWidget);
    expect(find.textContaining('al terminar el viaje'), findsOneWidget);
    expect(find.text('Tienen un tope'), findsOneWidget);
    await tester.ensureVisible(find.text('Entendido'));
    await tester.tap(find.text('Entendido'));
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox());
    controller.dispose();
    expect(tester.takeException(), isNull);
  });

  group('mapa', () {
    testWidgets('calor sin monto se pinta; sin nada, solo la línea', (
      tester,
    ) async {
      _phone(tester);
      await tester.pumpWidget(_map(MapController(), ZoneExtras.parse(_raw())));
      final painter = _painter(tester);
      expect(painter.intensity('Centro'), closeTo(.3, 1e-9));
      expect(painter.intensity('Norte'), 0);
      expect(painter.intensity('Zofri'), 0);
      expect(painter.intensity('Cavancha'), greaterThan(.89));
      expect(_labels(tester).keys, unorderedEquals(['Mercado', 'Cavancha']));
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('demanda sin horarios muestra su monto', (tester) async {
      _phone(tester);
      await tester.pumpWidget(
        _map(
          MapController(),
          ZoneExtras.parse(
            _raw(
              slots: [],
              current: null,
              source: 'demand',
              amounts: {'Centro': 400},
              heat: {},
            ),
          ),
        ),
      );
      expect(_labels(tester).keys, ['Centro']);
      expect(_painter(tester).intensity('Centro'), greaterThan(.5));
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('otra hora: sus montos y sin el calor de ahora', (
      tester,
    ) async {
      _phone(tester);
      final extras = ZoneExtras.parse(_raw());
      await tester.pumpWidget(
        _map(MapController(), extras, slot: extras.slots.last),
      );
      expect(_labels(tester).keys, ['Zofri']);
      expect(_painter(tester).intensity('Centro'), 0);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('con tope no hay montos, pero sí calor', (tester) async {
      _phone(tester);
      await tester.pumpWidget(
        _map(MapController(), ZoneExtras.parse(_raw(capped: true))),
      );
      expect(_labels(tester), isEmpty);
      expect(_painter(tester).intensity('Cavancha'), closeTo(.9, 1e-9));
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('el panal aparece de cerca, anclado y de 10 a 14 px', (
      tester,
    ) async {
      for (var zoom = 12.0; zoom < 18; zoom += .07) {
        expect(zoneExtraHexPx(zoom), inInclusiveRange(10, 14.3));
      }
      expect(
        [zoneExtraDetail(13), zoneExtraDetail(14.95), zoneExtraDetail(17)],
        [0, closeTo(.5, 1e-9), 1],
      );
      _phone(tester);
      final map = MapController();
      await tester.pumpWidget(_map(map, ZoneExtras.parse(_raw())));
      expect(_painter(tester).lastCells, 0);
      map.move(_cavancha, 14.9);
      await tester.pump();
      final half = _painter(tester).lastCells;
      expect(half, greaterThan(50));
      map.move(_cavancha, 16.5);
      await tester.pump();
      // Solo las celdas que se ven: nunca las de toda la ciudad.
      expect(_painter(tester).lastCells, inExclusiveRange(200, 3500));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('montos dentro de su barrio, sin pisarse ni tapar, y girado', (
      tester,
    ) async {
      _phone(tester);
      final extras = ZoneExtras.parse(
        _raw(amounts: {for (final b in _barrios) b['name'] as String: 300}),
      );
      final map = MapController();
      await tester.pumpWidget(_map(map, extras, driver: _mercado));
      for (final (zoom, turn) in [
        (12.6, 0.0),
        (13.6, 0.0),
        (13.6, 70.0),
        (15.0, 200.0),
      ]) {
        map.moveAndRotate(_medio, zoom, turn);
        await tester.pumpAndSettle();
        final labels = _labels(tester);
        expect(labels, isNotEmpty);
        expect(labels.keys, isNot(contains('Mercado')), reason: 'va el globo');
        final me = map.camera.latLngToScreenOffset(_mercado);
        final boxes = <Rect>[];
        for (final entry in labels.entries) {
          final place = extras.places.firstWhere((p) => p.id == entry.key);
          expect(place.contains(entry.value.point), isTrue, reason: entry.key);
          final finder = find.byKey(ValueKey('zone-extra-${entry.key}'));
          // Fuera de la pantalla no se dibuja.
          if (finder.evaluate().isEmpty) continue;
          expect(tester.getSize(finder).height, greaterThanOrEqualTo(44));
          final box = tester.getRect(
            find.descendant(of: finder, matching: find.byType(Text)),
          );
          expect(box.contains(me), isFalse, reason: 'tapa al conductor');
          for (final other in boxes) {
            expect(box.overlaps(other), isFalse, reason: '$zoom $turn');
          }
          boxes.add(box);
        }
      }
      map.moveAndRotate(_medio, 9.5, 0);
      await tester.pumpAndSettle();
      expect(_labels(tester), isEmpty, reason: 'muy lejos se ocultan');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('al mover y acercar, el monto no salta', (tester) async {
      _phone(tester);
      final map = MapController();
      await tester.pumpWidget(
        _map(map, ZoneExtras.parse(_raw()), center: _cavancha, zoom: 14),
      );
      final before = _labels(tester)['Cavancha']!.point;
      for (var zoom = 14.1; zoom < 15.4; zoom += .1) {
        map.move(
          LatLng(_cavancha.latitude + (zoom - 14) / 3000, _cavancha.longitude),
          zoom,
        );
        await tester.pump();
        expect(_labels(tester)['Cavancha']!.point, before, reason: '$zoom');
      }
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('sube y se apaga suave; en reposo no redibuja', (tester) async {
      _phone(tester);
      final map = MapController();
      await tester.pumpWidget(_map(map, ZoneExtras.parse(_raw())));
      await tester.pumpAndSettle();
      expect(tester.binding.hasScheduledFrame, isFalse);
      await tester.pumpWidget(
        _map(map, ZoneExtras.parse(_raw(amounts: {}, heat: {}))),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(
        _painter(tester).intensity('Cavancha'),
        inExclusiveRange(0.05, .95),
      );
      expect(find.byKey(const ValueKey('zone-extra-gone-Cavancha')), findsOne);
      await tester.pumpAndSettle();
      expect(_painter(tester).intensity('Cavancha'), 0);
      expect(find.text(r'+$500'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('con movimiento reducido cambia de una vez', (tester) async {
      _phone(tester);
      final map = MapController();
      await tester.pumpWidget(
        _map(map, ZoneExtras.parse(_raw()), reduce: true),
      );
      await tester.pumpWidget(
        _map(map, ZoneExtras.parse(_raw(amounts: {}, heat: {})), reduce: true),
      );
      expect(_painter(tester).intensity('Cavancha'), 0);
      expect(find.text(r'+$500'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('pide datos cada 45 s a la vista y al volver a la app', (
      tester,
    ) async {
      _phone(tester);
      var asked = 0;
      final map = MapController();
      final extras = ZoneExtras.parse(_raw());
      await tester.pumpWidget(_map(map, extras, onRefresh: () => asked++));
      await tester.pump(const Duration(seconds: 44));
      expect(asked, 0);
      await tester.pump(const Duration(seconds: 2));
      expect(asked, 1);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump(const Duration(seconds: 90));
      expect(asked, 1);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      expect(asked, 2);
      // Otra pestaña encima: el mapa no está a la vista.
      await tester.pumpWidget(
        _map(map, extras, onRefresh: () => asked++, ticking: false),
      );
      await tester.pump(const Duration(seconds: 90));
      expect(asked, 2);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 90));
      expect(asked, 2);
    });
  });

  group('claro y oscuro', () {
    Widget app(Brightness brightness, DriverZoneExtrasController controller) =>
        MaterialApp(
          themeAnimationDuration: Duration.zero,
          theme: ThemeData(brightness: brightness),
          home: Scaffold(
            body: Column(
              children: [
                Expanded(
                  child: FlutterMap(
                    options: const MapOptions(
                      initialCenter: _medio,
                      initialZoom: 13.6,
                    ),
                    children: [
                      DriverZoneExtrasLayer(
                        extras: controller.data,
                        selectedZoneId: null,
                        driver: _mercado,
                        onZone: (_) {},
                      ),
                    ],
                  ),
                ),
                DriverZoneExtrasCard(controller: controller, driver: _mercado),
              ],
            ),
          ),
        );

    double contrast(Color a, Color b) {
      final x = a.computeLuminance() + .05, y = b.computeLuminance() + .05;
      return x > y ? x / y : y / x;
    }

    Color ink(WidgetTester tester, String text) =>
        tester.widget<Text>(find.text(text)).style!.color!;

    /// El primer fondo pintado detrás de un texto.
    Color back(WidgetTester tester, String text) {
      Color? color;
      tester.element(find.text(text)).visitAncestorElements((element) {
        final widget = element.widget;
        final found = switch (widget) {
          Container(decoration: BoxDecoration(:final color)) => color,
          Material(:final color) => color,
          _ => null,
        };
        if (found == null || found.a < .5) return true;
        color = found;
        return false;
      });
      return color!;
    }

    for (final brightness in Brightness.values) {
      testWidgets('textos legibles en ${brightness.name}', (tester) async {
        _phone(tester);
        final controller = _controller();
        await controller.refresh();
        await tester.pumpWidget(app(brightness, controller));
        await tester.pumpAndSettle();
        for (final text in [
          r'Estás en Mercado · +$300',
          r'Estás en Mercado · + $300 por viaje',
          'Ahora, de 17:00 a 19:00 · Precio fijo y ofertados',
          '17 a 19',
          '19 a 21',
        ]) {
          expect(
            contrast(ink(tester, text), back(tester, text)),
            greaterThanOrEqualTo(4.5),
            reason: text,
          );
        }
        // El monto: píldora azul de Express con texto blanco en los dos modos.
        final light = brightness == Brightness.light;
        final pill = find.descendant(
          of: find.byKey(const ValueKey('zone-extra-Cavancha')),
          matching: find.byKey(const ValueKey('zone-extra-pill')),
        );
        final fill =
            (tester.widget<DecoratedBox>(pill).decoration as BoxDecoration)
                .color!;
        expect(fill, zoneExtraBlue);
        expect(ink(tester, r'+$500'), Colors.white);
        expect(contrast(Colors.white, fill), greaterThanOrEqualTo(4.5));
        expect(
          tester
              .getSize(find.byKey(const ValueKey('zone-extra-Cavancha')))
              .height,
          greaterThanOrEqualTo(44),
        );
        expect(_painter(tester).dark, !light);
        expect(
          back(
            tester,
            r'Estás en Mercado · + $300 por viaje',
          ).computeLuminance(),
          light ? greaterThan(.9) : lessThan(.1),
        );
        await tester.pumpWidget(const SizedBox());
        controller.dispose();
      });
    }

    testWidgets('cambiar de tema con el mapa abierto no lo recrea', (
      tester,
    ) async {
      _phone(tester);
      final controller = _controller();
      await controller.refresh();
      await tester.pumpWidget(app(Brightness.light, controller));
      await tester.pumpAndSettle();
      final map = tester.state(find.byType(FlutterMap));
      final layer = tester.state(find.byType(DriverZoneExtrasLayer));
      final before = _painter(tester);
      await tester.pumpWidget(app(Brightness.dark, controller));
      await tester.pumpAndSettle();
      expect(tester.state(find.byType(FlutterMap)), same(map));
      expect(tester.state(find.byType(DriverZoneExtrasLayer)), same(layer));
      expect(_painter(tester).dark, isTrue);
      expect(_painter(tester).shouldRepaint(before), isTrue);
      expect(
        tester.widget<Text>(find.text(r'+$500')).style!.color,
        Colors.white,
      );
      await tester.pumpWidget(const SizedBox());
      controller.dispose();
    });
  });
}
