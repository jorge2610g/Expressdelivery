import 'package:expressdelivery/express_account_pages.dart';
import 'package:expressdelivery/services/express_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Servicio falso: devuelve datos fijos, ordenados del más nuevo al más viejo,
/// y respeta `to` y `limit` como las funciones reales.
class _FakeService extends ExpressService {
  final List<Map<String, dynamic>> trips;
  final List<Map<String, dynamic>> orders;
  bool failTrips = false;
  int tripCalls = 0;
  _FakeService({this.trips = const [], this.orders = const []});

  @override
  String get userId => 'yo';

  @override
  String get runtimeChannel => 'preview';

  @override
  Future<List<Map<String, dynamic>>> myTrips(
      {DateTime? from, DateTime? to, int? limit}) async {
    tripCalls++;
    if (failTrips) throw StateError('sin red');
    var rows = trips.where((t) {
      final d = DateTime.parse(t['created_at'] as String);
      return (from == null || !d.isBefore(from)) &&
          (to == null || d.isBefore(to));
    }).toList();
    if (limit != null) rows = rows.take(limit).toList();
    return rows;
  }

  @override
  Future<List<Map<String, dynamic>>> myRideRequests(
          {DateTime? from, DateTime? to, int? limit}) async =>
      const [];

  @override
  Future<List<Map<String, dynamic>>> myDeliveries(
          {DateTime? from, DateTime? to, int? limit}) async =>
      const [];

  @override
  Future<List<Map<String, dynamic>>> marketplaceMyOrdersV2(
          {String? countryCode, int limit = 80}) async =>
      orders;

  @override
  Future<Map<String, dynamic>> marketplaceMerchantDetailV2(String id) async =>
      {'merchant': {'category_key': id == 'm-super' ? 'markets' : 'restaurants'}};
}

Map<String, dynamic> _trip(int i, {String status = 'completed'}) {
  final created = DateTime.now().subtract(Duration(hours: 30 + i * 3));
  return {
    'id': 'trip-$i',
    'passenger_id': 'yo',
    'status': status,
    'created_at': created.toUtc().toIso8601String(),
    'final_fare': 2500,
    'ride_requests': {
      'category': 'motorcycle',
      'destination_address': 'Destino $i',
      'pickup_address': 'Origen $i',
      'currency': 'CLP',
    },
  };
}

Future<void> _pump(WidgetTester tester, _FakeService service) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    home: ExpressHistoryPage(
      service: service,
      driver: false,
      activeServices: const {'ride', 'delivery', 'restaurants', 'markets'},
    ),
  ));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('muestra solo 10 al entrar y 10 más al bajar', (tester) async {
    final service = _FakeService(trips: [for (var i = 0; i < 25; i++) _trip(i)]);
    await _pump(tester, service);
    expect(find.text('Historial'), findsOneWidget);
    expect(find.text('Mototaxi'), findsNothing);
    expect(find.text('Moto Express'), findsWidgets);
    expect(find.text('Hoy'), findsNothing);
    expect(find.text('A Destino 0'), findsOneWidget);
    expect(find.text('A Destino 9'), findsOneWidget);
    expect(find.text('A Destino 10'), findsNothing);
    expect(find.text('\$ 2.500'), findsWidgets);
    await tester.drag(find.byType(ListView), const Offset(0, -2000));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView), const Offset(0, -2000));
    await tester.pumpAndSettle();
    expect(find.textContaining('Ya viste todo tu historial'), findsNothing);
    await tester.drag(find.byType(ListView), const Offset(0, -4000));
    await tester.pumpAndSettle();
    expect(find.text('Ya viste todo tu historial'), findsOneWidget);
  });

  testWidgets('vacío y hoja «¿Qué quieres ver?»', (tester) async {
    await _pump(tester, _FakeService());
    expect(find.text('Todavía no hay nada aquí'), findsOneWidget);
    expect(find.text('Lo que pidas aparecerá aquí.'),
        findsOneWidget);
    await tester.tap(find.byTooltip('Elegir servicio'));
    await tester.pumpAndSettle();
    expect(find.text('¿Qué quieres ver?'), findsOneWidget);
    for (final t in ['Todos los servicios', 'Viajes', 'Envíos', 'Restaurante', 'Súper']) {
      expect(find.text(t), findsOneWidget);
    }
    await tester.tap(find.text('Envíos'));
    await tester.pumpAndSettle();
    expect(find.text('¿Qué quieres ver?'), findsNothing);
    // Aparece el nombre con ✕ para volver a «Todos los servicios».
    expect(find.text('Envíos'), findsOneWidget);
    expect(find.byIcon(Icons.close_rounded), findsOneWidget);
    await tester.tap(find.text('Envíos'));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.close_rounded), findsNothing);
  });

  testWidgets('solo lista los servicios activos de la zona', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: ExpressHistoryPage(
        service: _FakeService(),
        driver: false,
        activeServices: const {'ride', 'markets'},
      ),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Elegir servicio'));
    await tester.pumpAndSettle();
    expect(find.text('Envíos'), findsNothing);
    expect(find.text('Restaurante'), findsNothing);
    expect(find.text('Súper'), findsOneWidget);
  });

  testWidgets('con un solo servicio activo no hay filtro; al activarse otro aparece',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final service = _FakeService();
    Widget page(Set<String> active) => MaterialApp(
          home: ExpressHistoryPage(
            service: service,
            driver: false,
            activeServices: active,
          ),
        );
    await tester.pumpWidget(page(const {'ride'}));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Elegir servicio'), findsNothing);
    await tester.pumpWidget(page(const {'ride', 'restaurants'}));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Elegir servicio'));
    await tester.pumpAndSettle();
    expect(find.text('Restaurante'), findsOneWidget);
    expect(find.text('Súper'), findsNothing);
  });

  testWidgets('error al entrar: mensaje y Reintentar', (tester) async {
    final service = _FakeService()..failTrips = true;
    await _pump(tester, service);
    expect(find.text('No pudimos cargar esta sección.'), findsOneWidget);
    service.failTrips = false;
    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();
    expect(find.text('No pudimos cargar esta sección.'), findsNothing);
    expect(find.text('Todavía no hay nada aquí'), findsOneWidget);
  });

  testWidgets('falla al bajar: conserva lo cargado y ofrece Reintentar',
      (tester) async {
    final service = _FakeService(trips: [for (var i = 0; i < 25; i++) _trip(i)]);
    await _pump(tester, service);
    // La segunda tanda sale de lo ya pedido; la tercera necesita red.
    await tester.drag(find.byType(ListView), const Offset(0, -4000));
    await tester.pumpAndSettle();
    service.failTrips = true;
    await tester.drag(find.byType(ListView), const Offset(0, -4000));
    await tester.pumpAndSettle();
    expect(find.text('No pudimos cargar más.'), findsOneWidget);
    expect(find.text('A Destino 20'), findsNothing);
    service.failTrips = false;
    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();
    expect(find.text('No pudimos cargar más.'), findsNothing);
  });

  testWidgets('un pedido de comida sale en Restaurante y de súper en Súper',
      (tester) async {
    final now = DateTime.now().subtract(const Duration(hours: 40));
    Map<String, dynamic> order(String id, String merchant, String name) => {
          'id': id,
          'merchant_id': merchant,
          'merchant_name': name,
          'status': 'delivered',
          'currency_code': 'CLP',
          'total_amount': 11900,
          'created_at': now.toUtc().toIso8601String(),
          'items': [
            {'quantity': 2},
          ],
        };
    final service = _FakeService(orders: [
      order('o1', 'm-rest', 'Sabores del Puerto'),
      order('o2', 'm-super', 'Súper Central'),
    ]);
    await _pump(tester, service);
    expect(find.text('Sabores del Puerto'), findsOneWidget);
    expect(find.text('Súper Central'), findsOneWidget);
    expect(find.text('2 productos'), findsNWidgets(2));
    await tester.tap(find.byTooltip('Elegir servicio'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Súper'));
    await tester.pumpAndSettle();
    expect(find.text('Súper Central'), findsOneWidget);
    expect(find.text('Sabores del Puerto'), findsNothing);
  });

  testWidgets('el detalle de un envío ofrece «Repetir envío»', (tester) async {
    for (final parcel in [true, false]) {
      final trip = _trip(0);
      if (parcel) (trip['ride_requests'] as Map)['service_mode'] = 'parcel';
      await tester.pumpWidget(const SizedBox());
      await _pump(tester, _FakeService(trips: [trip]));
      await tester.tap(find.text('A Destino 0'));
      await tester.pumpAndSettle();
      final label = find.text(parcel ? 'Repetir envío' : 'Repetir viaje');
      await tester.ensureVisible(label);
      expect(label, findsOneWidget);
      expect(find.text(parcel ? 'Repetir viaje' : 'Repetir envío'), findsNothing);
      expect(find.text('Ruta de regreso'), findsOneWidget);
    }
  });
}
