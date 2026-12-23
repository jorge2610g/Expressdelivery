import 'dart:async';
import 'dart:io';

import 'package:expressdelivery/passenger_home_view.dart';
import 'package:expressdelivery/passenger_in_progress.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> ride(String id, String status,
        {String to = 'Mall Zofri, Iquique',
        int offers = 0,
        double? lat,
        String service = 'ride',
        DateTime? at,
        DateTime? scheduled}) =>
    {
      'kind': 'ride',
      'id': id,
      'service': service,
      'category': 'motorcycle',
      'status': status,
      'label': to,
      'offers': offers,
      'driver_latitude': lat,
      'driver_longitude': lat == null ? null : -70.14,
      'location_updated_at': (at ?? DateTime.now()).toUtc().toIso8601String(),
      'target_latitude': -20.21,
      'target_longitude': -70.14,
      'scheduled_for': scheduled?.toUtc().toIso8601String(),
    };

Map<String, dynamic> order(String id, String status,
        {String shop = 'Sabores del Puerto', String service = 'restaurants'}) =>
    {
      'kind': 'order',
      'id': id,
      'service': service,
      'status': status,
      'label': shop,
    };

final many = [
  ride('t5', 'searching', to: 'Terminal Agropecuario'),
  ride('t2', 'in_progress', to: 'Playa Cavancha', lat: -20.236),
  ride('t3', 'driver_arriving', to: 'Hospital Regional', lat: -20.222),
  ride('t4', 'offers_received', to: 'Plaza Prat', offers: 2),
  ride('t1', 'driver_waiting'),
  order('p1', 'delivering'),
  order('p2', 'preparing', shop: 'Súper Central', service: 'markets'),
];

InProgressItem? item(Map<String, dynamic> row) => InProgressItem.fromRow(row);

Future<PassengerInProgressController> pump(
  WidgetTester tester,
  List<Map<String, dynamic>> rows, {
  ValueChanged<InProgressItem>? onOpen,
  Future<List<Map<String, dynamic>>> Function()? load,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final c = PassengerInProgressController(load: load ?? () async => rows);
  addTearDown(c.dispose);
  await tester.pumpWidget(MaterialApp(
    home: PassengerHomeView(
      whenLabel: 'Ahora',
      onWhen: () {},
      onSearch: () {},
      places: const [],
      services: const ['ride'],
      onService: (_) {},
      artBuilder: (_) => const SizedBox(),
      inProgress:
          PassengerInProgressSection(controller: c, onOpen: onOpen ?? (_) {}),
    ),
  ));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
  return c;
}

Future<void> close(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 12));
}

void main() {
  test('Mercado Pago sin pagar dice «Falta pagar», no «Esperando al local»', () {
    final due = item(order('a', 'awaiting_payment'))!;
    expect(due.title, 'Falta pagar tu pedido');
    expect(due.end, 'Pagar');
    final sql = File(
      'supabase/migrations/20261224090000_en_curso_falta_pagar.sql',
    ).readAsStringSync();
    expect(sql, contains("o.status='pending' and o.payment_method='mercado_pago'"));
    expect(sql, contains("in ('pending','rejected','expired') then 'awaiting_payment'"));
    final page = File('lib/express_delivery_v2_page.dart').readAsStringSync();
    expect(page, contains("_mpUnpaid(status, order)\n        ? 'Falta pagar tu pedido'"));
  });

  test('estados de viaje, envío y pedido', () {
    expect(item(ride('a', 'driver_waiting'))!.title, 'Tu conductor llegó');
    expect(item(ride('a', 'driver_waiting'))!.end, 'Te espera');
    expect(item(ride('a', 'searching', offers: 1))!.title, 'Tienes 1 oferta');
    expect(item(ride('a', 'searching'))!.end, isNull);
    final parcel = item(ride('a', 'in_progress', service: 'delivery'))!;
    expect(parcel.title, 'Paquete en camino');
    expect(parcel.subtitle, 'Envío · A Mall Zofri');
    expect(item(order('a', 'awaiting_transfer'))!.end, 'Pagar');
    expect(item(order('a', 'pending'))!.title, 'Esperando al local');
    expect(item(order('a', 'searching_driver'))!.step, 3);
    for (final done in ['completed', 'cancelled', 'delivered']) {
      expect(item(ride('a', done)), isNull);
    }
  });

  test('los minutos no se inventan', () {
    expect(item(ride('a', 'in_progress', lat: -20.236))!.end, matches(r'^\d+ min$'));
    expect(item(ride('a', 'in_progress'))!.end, isNull);
    final old = DateTime.now().subtract(const Duration(minutes: 20));
    expect(item(ride('a', 'in_progress', lat: -20.236, at: old))!.end, isNull);
  });

  test('un viaje programado aparece solo cuando empieza la búsqueda', () {
    final now = DateTime.now();
    expect(item(ride('a', 'searching', scheduled: now.add(const Duration(hours: 3)))),
        isNull);
    expect(item(ride('a', 'searching', scheduled: now.add(const Duration(minutes: 5)))),
        isNotNull);
  });

  test('título y orden: primero lo que necesita a la persona', () {
    final items = sortInProgress(many.map(item).whereType<InProgressItem>());
    expect(inProgressTitle(items), '5 viajes y 2 pedidos en curso');
    expect(items.map((i) => i.id), ['t1', 't4', 't3', 't2', 'p1', 'p2', 't5']);
    expect(
        inProgressTitle([
          item(ride('a', 'searching'))!,
          item(ride('b', 'searching', service: 'delivery'))!,
          item(order('c', 'pending'))!,
        ]),
        '1 viaje, 1 envío y 1 pedido en curso');
  });

  testWidgets('sin nada en curso no hay sección', (tester) async {
    await pump(tester, const []);
    expect(find.byKey(const ValueKey('passenger-in-progress')), findsNothing);
    await close(tester);
  });

  testWidgets('uno solo: todo el ancho, sobre el buscador y sin «Ver todos»',
      (tester) async {
    InProgressItem? opened;
    await pump(tester, [ride('t1', 'driver_waiting')], onOpen: (i) => opened = i);
    expect(find.text('1 viaje en curso'), findsOneWidget);
    expect(find.text('Ver todos'), findsNothing);
    final card = find.byKey(const ValueKey('in-progress-t1'));
    expect(tester.getSize(card).width, 354);
    expect(
        tester.getBottomLeft(card).dy,
        lessThan(tester
            .getTopLeft(find.byKey(const ValueKey('passenger-home-search')))
            .dy));
    await tester.tap(card);
    expect(opened?.id, 't1');
    await close(tester);
  });

  testWidgets('varios: carrusel, hoja por grupos y abrir desde la hoja',
      (tester) async {
    InProgressItem? opened;
    await pump(tester, many, onOpen: (i) => opened = i);
    expect(find.text('5 viajes y 2 pedidos en curso'), findsOneWidget);
    expect(tester.getSize(find.byKey(const ValueKey('in-progress-t1'))).width, 302);
    await tester.tap(find.text('Ver todos'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Viajes · 5'), findsOneWidget);
    expect(find.text('Pedidos · 2'), findsOneWidget);
    expect(find.textContaining('Envíos ·'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('in-progress-row-t3')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(opened?.id, 't3');
    await close(tester);
  });

  testWidgets('se actualiza sola, conserva lo último sin señal y para al salir',
      (tester) async {
    var calls = 0;
    await pump(tester, const [], load: () async {
      calls++;
      if (calls == 2) throw Exception('sin señal');
      return [ride('t1', calls == 1 ? 'searching' : 'driver_waiting')];
    });
    expect(find.text('Buscando conductor'), findsOneWidget);
    await tester.pump(const Duration(seconds: 10));
    await tester.pump();
    expect(find.text('Buscando conductor'), findsOneWidget);
    await tester.pump(const Duration(seconds: 10));
    await tester.pump();
    expect(find.text('Tu conductor llegó'), findsOneWidget);
    await close(tester);
    final before = calls;
    await tester.pump(const Duration(minutes: 2));
    expect(calls, before);
  });

  test('un cambio durante la consulta provoca otra', () async {
    var calls = 0;
    final gate = Completer<void>();
    final c = PassengerInProgressController(load: () async {
      if (++calls == 1) await gate.future;
      return calls == 1 ? [ride('viejo', 'searching')] : [ride('nuevo', 'searching')];
    });
    final f = c.refresh();
    c.refresh();
    gate.complete();
    await f;
    expect(calls, 2);
    expect(c.items.single.id, 'nuevo');
    c.seed(ride('nuevo', 'driver_waiting'));
    expect(c.items.single.title, 'Tu conductor llegó');
    c.dispose();
  });
}
