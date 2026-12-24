import 'package:expressdelivery/driver_zone_extras.dart';
import 'package:expressdelivery/driver_zone_extras_ui.dart';
import 'package:expressdelivery/express_account_pages.dart';
import 'package:expressdelivery/services/express_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';

const _grid = HexGrid(lat: -14.8333, lng: -64.9);

Map<String, dynamic> _raw({
  String current = 's2',
  bool enabled = true,
  bool capped = false,
  bool done = false,
  String currency = 'BOB',
}) =>
    {
      'enabled': enabled,
      'currency': currency,
      'grid': {'lat': -14.8333, 'lng': -64.9, 'radius': 150},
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
      List<String> ids) async {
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
    DriverZoneExtrasController(service,
        clock: () => DateTime(2026, 12, 24, 17, 30));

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
      for (final bad in [null, 'x', <String, dynamic>{}, {'enabled': true}]) {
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
    expect(zoneExtraCardText(extras, now, driver: here),
        ('Estás en + Bs 2 por viaje', 'Ahora, de 17:00 a 19:00 · Solo precio fijo'));
    expect(zoneExtraCardText(extras, now).$1, 'Aquí no hay adicional ahora');
    expect(zoneExtraCardText(extras, now, selectedZoneId: 't').$1,
        'Terminal: + Bs 3 por viaje');
    expect(zoneExtraCardText(extras, later, driver: here),
        ('Aquí pagará sin adicional', 'Hoy, de 19:00 a 21:00 · Solo precio fijo'));
    expect(
        zoneExtraCardText(extras, later,
                driver: _grid.center((q: -3, r: 4)))
            .$1,
        'Aquí pagará + Bs 1 por viaje');
    expect(zoneExtraCardText(ZoneExtras.parse(_raw(capped: true)), now).$1,
        'Hoy ya no quedan adicionales');
    expect(zoneExtraCardText(ZoneExtras.parse(_raw(done: true)), now).$1,
        'Ya completaste tus adicionales de hoy');
  });

  test('al cambiar de horario la selección vuelve sola a la hora actual',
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
  });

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
      ['fijo']
    ]);
    expect(
        controller.requestNote(rides.first),
        'Adicional de la zona: + Bs 2 a tu billetera. '
        'Ganas Bs 7 en total.');
    expect(controller.requestNote(rides.last), isNull);
  });

  test('viaje y cobro', () async {
    final controller = _controller(_Service());
    addTearDown(controller.dispose);
    await controller.ensureTrip('v1', 'in_progress');
    expect(controller.tripNote({'id': 'v1'}),
        'Adicional de la zona: + Bs 2 a tu billetera al terminar.');
    expect(
        controller.cashDetail({'id': 'v1'}, 'Bs 5'),
        'Al pasajero cóbrale solo Bs 5. Express te suma Bs 2 de adicional en '
        'tu billetera.');
    expect(controller.tripNote({'id': 'otro'}), isNull);
  });

  test('la billetera lo llama «Adicional de zona»', () {
    final text = driverMovementText(
        {'type': 'adjustment', 'reference': 'zone_extra:Centro'});
    expect((text.label, text.note), ('Adicional de zona', 'Centro'));
  });

  testWidgets('mapa: un monto por zona, se toca y muestra la tarjeta',
      (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final controller = _controller(_Service());
    await controller.refresh();
    final driver = _grid.center((q: 0, r: 0));
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ListenableBuilder(
          listenable: controller,
          builder: (context, _) => Column(
            children: [
              Expanded(
                child: FlutterMap(
                  options: MapOptions(
                    initialCenter: _grid.center((q: 2, r: 1)),
                    initialZoom: 13.5,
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
    ));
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
}
