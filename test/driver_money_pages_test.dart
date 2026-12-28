import 'package:expressdelivery/driver_page_kit.dart';
import 'package:expressdelivery/express_account_pages.dart';
import 'package:expressdelivery/driver_withdrawal_card.dart';
import 'package:expressdelivery/services/express_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeMoney implements ExpressService {
  FakeMoney({this.active = const {'ride', 'parcel', 'market'}});
  final Set<String>? active;
  List<Map<String, dynamic>> trips = [];
  List<Map<String, dynamic>> deliveries = [];
  List<Map<String, dynamic>> payments = [];
  List<Map<String, dynamic>> movements = [];
  Map<String, dynamic> wallet = {'balance': 12450, 'currency': 'CLP'};
  Map<String, dynamic> withdrawal = {'enabled': false};
  Map<String, dynamic> debts = {'total': 0};
  Map<String, dynamic> adjustments = {'total': 0};
  String zoneCurrency = 'CLP';
  bool fail = false;
  bool failDeliveries = false;
  int tripQueries = 0;

  @override
  String get userId => 'yo';
  @override
  String get runtimeChannel => 'preview';

  List<Map<String, dynamic>> _page(
      List<Map<String, dynamic>> all, DateTime? from, DateTime? to, int? limit) {
    final rows = [
      for (final r in all)
        if ((from == null ||
                !DateTime.parse(r['created_at']).isBefore(from)) &&
            (to == null || !DateTime.parse(r['created_at']).isAfter(to)))
          r,
    ]..sort((a, b) => b['created_at'].compareTo(a['created_at']));
    return rows.take(limit ?? 9999).toList();
  }

  @override
  Future<List<Map<String, dynamic>>> myTrips(
      {DateTime? from, DateTime? to, int? limit}) async {
    tripQueries++;
    if (fail) throw Exception('sin red');
    return _page(trips, from, to, limit);
  }

  @override
  Future<List<Map<String, dynamic>>> myDeliveries(
      {DateTime? from, DateTime? to, int? limit}) async {
    if (failDeliveries) throw Exception('sin red');
    return _page(deliveries, from, to, limit);
  }

  @override
  Future<Map<String, String>> deliveryMerchantCategories(
          List<String> ids) async =>
      {
        for (final d in deliveries)
          if (d['category'] != null) d['id'].toString(): d['category'],
      };
  @override
  Future<Map<String, Map<String, dynamic>>> restaurantOrderInfo(
          List<String> ids) async =>
      {
        for (final d in deliveries)
          d['id'].toString(): {'merchant_name': d['local']},
      };
  @override
  Future<Map<String, String>> userNames(List<String> ids) async =>
      {for (final id in ids) id: id};
  @override
  Future<Set<String>?> driverActiveServices() async => active;
  @override
  Future<List<Map<String, dynamic>>> myPayments() async => payments;
  @override
  Future<Map<String, dynamic>> myWallet() async => wallet;
  @override
  Future<List<Map<String, dynamic>>> walletTransactions() async => movements;
  @override
  Future<List<Map<String, dynamic>>> walletTopupRequests() async => [];
  @override
  Future<Map<String, dynamic>> appSettings({    bool forceRefresh = false,  }) async => {};
  @override
  Future<Map<String, dynamic>> driverSubscriptionCatalog() async => {
        'enabled': true,
        'zone': {'name': 'Iquique', 'currency_code': zoneCurrency},
      };
  @override
  Future<Map<String, dynamic>> driverSubscriptionState() async => {
        'usable': true,
        'plan_name': 'Mensual',
        'expires_at': '2027-01-08T12:00:00Z',
      };
  @override
  Future<Map<String, dynamic>> myCancellationFeeDebts() async => debts;
  @override
  Future<Map<String, dynamic>> myAdminWalletAdjustmentDebts() async =>
      adjustments;
  @override
  Future<Map<String, dynamic>> driverWithdrawalStatus() async => withdrawal;
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

Map<String, dynamic> trip(
  String id,
  DateTime when, {
  num fare = 1500,
  String status = 'completed',
  String passenger = 'Camila R.',
  String mode = 'ride',
  String currency = 'CLP',
  Map<String, dynamic> extra = const {},
}) =>
    {
      'id': id,
      'driver_id': 'yo',
      'passenger_id': passenger,
      'status': status,
      'final_fare': fare,
      'created_at': when.toUtc().toIso8601String(),
      'completed_at': when.toUtc().toIso8601String(),
      'ride_requests': {
        'service_mode': mode,
        'category': 'motorcycle',
        'currency': currency,
        'pickup_address': '18 de Septiembre con Sotomayor',
        'destination_address': 'Vivar con Serrano',
        'payment_method': 'cash',
        'route_distance_km': 1.8,
        'route_duration_minutes': 7,
        if (mode == 'parcel') 'parcel_sender_name': passenger,
      },
      ...extra,
    };

Map<String, dynamic> order(
  String id,
  DateTime when, {
  num fare = 2400,
  String category = 'restaurants',
  String local = 'La Caleta',
  String status = 'delivered',
}) =>
    {
      'id': id,
      'courier_id': 'yo',
      'channel': 'preview',
      'marketplace_order_id': 'm$id',
      'status': status,
      'proposed_fare': fare,
      'currency': 'CLP',
      'created_at': when.toUtc().toIso8601String(),
      'completed_at': when.toUtc().toIso8601String(),
      'pickup_address': local,
      'dropoff_address': 'Obispo Labbé con Serrano',
      'category': category,
      'local': local,
    };

Future<void> open(WidgetTester t, Widget page, {double scale = 1}) async {
  t.view.physicalSize = const Size(390, 1600);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(
    builder: (c, w) => MediaQuery(
      data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)),
      child: w!,
    ),
    home: page,
  ));
  await settle(t);
}

Future<void> settle(WidgetTester t) async {
  for (var i = 0; i < 10; i++) {
    await t.pump(const Duration(milliseconds: 120));
  }
}

void main() {
  final now = DateTime.now();
  DateTime ago(int days) => DateTime(now.year, now.month, now.day - days);

  Widget history(FakeMoney s, [DriverHistoryFilter? f]) =>
      ExpressHistoryPage(service: s, driver: true, driverFilter: f);
  Widget wallet(FakeMoney s) => ExpressWalletPage(service: s, driver: true);

  group('ganancia de un viaje', () {
    test('sin cupón es la tarifa', () {
      expect(driverTripEarned(trip('a', now)), 1500);
    });
    test('cupón parcial suma lo que acredita Express', () {
      expect(
        driverTripEarned(trip('a', now, fare: 4.5, extra: {
          'passenger_due_amount': 4.5,
          'promotion_credit_amount': 2,
        })),
        6.5,
      );
    });
    test('viaje gratis no se cuenta dos veces', () {
      expect(
        driverTripEarned(trip('a', now, fare: 1255, extra: {
          'passenger_due_amount': 0,
          'promotion_credit_amount': 1255,
        })),
        1255,
      );
    });
    test('parte pagada con billetera no se suma aparte', () {
      expect(
        driverTripEarned(trip('a', now, fare: 1504, extra: {
          'passenger_due_amount': 280,
          'promotion_credit_amount': 0,
          'wallet_paid_amount': 1224,
        })),
        1504,
      );
    });
  });

  test('solo entran servicios propios y terminados', () {
    expect(DriverRecord.fromTrip(trip('a', now), 'otro'), isNull);
    expect(
        DriverRecord.fromTrip(trip('a', now, status: 'in_progress'), 'yo'),
        isNull);
    expect(
        DriverRecord.fromDelivery(
            order('a', now, status: 'in_transit'), 'yo'),
        isNull);
    final parcel = DriverRecord.fromDelivery(
        order('a', now)..['marketplace_order_id'] = null, 'yo')!;
    expect(parcel.service, 'parcel');
    expect(parcel.data['status'], 'completed');
    expect(parcel.route['destination_address'], 'Obispo Labbé con Serrano');
  });

  test('las barras reparten todo el total y marcan el momento actual', () {
    final at = DateTime(2026, 12, 22, 14, 10);
    final rows = [
      (DateTime(2026, 12, 22, 0, 30), 10.0),
      (DateTime(2026, 12, 22, 14), 5.0),
    ];
    final today = driverEarningsBars('today', rows, at);
    expect(today.bars.first.label, '0');
    expect(today.bars[today.current].name, '14 a 16 h');
    expect(today.bars.fold(0.0, (t, b) => t + b.amount), 15);
    expect(driverEarningsBars('week', rows, at).bars[1].name, 'Martes 22');
    final month = driverEarningsBars('month', rows, at);
    expect([for (final b in month.bars) b.label],
        ['1-6', '7-13', '14-20', '21-27', '28-31']);
    expect(month.current, 3);
    final all = driverEarningsBars('all', rows, at);
    expect(all.bars.length, 6);
    expect(all.bars.last.label, 'Dic');
  });

  testWidgets('el historial carga de 10 en 10 hasta el final', (t) async {
    final s = FakeMoney()
      ..trips = [for (var i = 0; i < 25; i++) trip('t$i', ago(i))];
    t.view.physicalSize = const Size(390, 700);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(home: history(s)));
    await settle(t);
    expect(find.text('No hay más servicios.'), findsNothing);
    for (var i = 0; i < 8; i++) {
      await t.drag(find.byType(ListView), const Offset(0, -1500));
      await settle(t);
    }
    expect(find.text('No hay más servicios.'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('el historial junta viajes y pedidos y agrupa por día',
      (t) async {
    final s = FakeMoney()
      ..trips = [trip('a', ago(0)), trip('b', ago(1), status: 'cancelled')]
      ..deliveries = [order('o', ago(0))];
    await open(t, history(s));
    expect(find.text('Viaje · Camila R.'), findsNWidgets(2));
    expect(find.text('Restaurante · La Caleta'), findsOneWidget);
    expect(find.text('Hoy'), findsOneWidget);
    expect(find.text('Ayer'), findsOneWidget);
    // El cancelado no muestra un precio que no se cobró.
    expect(find.text('Cancelado'), findsOneWidget);
    expect(find.text(r'$ 1.500'), findsOneWidget);
  });

  testWidgets('lo que no está activo en la ciudad no se nombra', (t) async {
    final s = FakeMoney(active: {'ride'})
      ..trips = [trip('a', ago(0)), trip('p', ago(0), mode: 'parcel')]
      ..deliveries = [order('o', ago(0))];
    await open(t, history(s));
    expect(find.text('Viaje · Camila R.'), findsOneWidget);
    expect(find.textContaining('Envío'), findsNothing);
    expect(find.textContaining('Restaurante'), findsNothing);
    await t.tap(find.byTooltip('Filtrar'));
    await settle(t);
    expect(find.text('Servicio'), findsNothing);
    expect(find.text('Estado'), findsOneWidget);
  });

  testWidgets('un fallo en las entregas no esconde los viajes', (t) async {
    final s = FakeMoney()
      ..trips = [trip('a', ago(0))]
      ..failDeliveries = true;
    await open(t, history(s));
    expect(find.text('Viaje · Camila R.'), findsOneWidget);
  });

  testWidgets('filtrar, y quitar el filtro', (t) async {
    final s = FakeMoney()
      ..trips = [trip('a', ago(0)), trip('b', ago(0), status: 'cancelled')];
    await open(t, history(s));
    await t.tap(find.byTooltip('Filtrar'));
    await settle(t);
    await t.tap(find.text('Cancelados'));
    await t.pump();
    await t.tap(find.text('Ver servicios'));
    await settle(t);
    expect(find.text('1 servicio con tu filtro'), findsOneWidget);
    expect(find.text(r'$ 1.500'), findsNothing);
    await t.tap(find.text('Quitar filtro'));
    await settle(t);
    expect(find.text(r'$ 1.500'), findsOneWidget);
  });

  testWidgets('si falla la carga se puede reintentar', (t) async {
    final s = FakeMoney()
      ..trips = [trip('a', ago(0))]
      ..fail = true;
    await open(t, history(s));
    expect(find.text('No se pudo cargar tu historial'), findsOneWidget);
    s.fail = false;
    await t.tap(find.text('Reintentar'));
    await settle(t);
    expect(find.text('Viaje · Camila R.'), findsOneWidget);
  });

  testWidgets('el detalle con cupón muestra lo cobrado y lo acreditado',
      (t) async {
    final s = FakeMoney()
      ..trips = [
        trip('a', ago(0), fare: 2500, extra: {
          'passenger_due_amount': 2500,
          'promotion_credit_amount': 500,
        })
      ]
      ..payments = [
        {
          'trip_id': 'a',
          'commission_amount': 0,
          'driver_net_amount': 2500,
          'method': 'cash',
        }
      ];
    await open(t, history(s));
    await t.tap(find.text('Viaje · Camila R.'));
    await settle(t);
    expect(find.text('Detalle del viaje'), findsOneWidget);
    expect(find.text('Cobrado al pasajero'), findsOneWidget);
    expect(find.text(r'+ $ 500'), findsOneWidget);
    expect(find.text('Ganancia total'), findsOneWidget);
    expect(find.text(r'$ 3.000'), findsNWidgets(2));
    expect(find.text('Soporte'), findsOneWidget);
  });

  testWidgets('ganancias suma sin mezclar monedas y sin comisión inventada',
      (t) async {
    final s = FakeMoney()
      ..trips = [
        trip('a', ago(0)),
        trip('b', ago(0), fare: 12, currency: 'BOB'),
        trip('c', ago(0), status: 'cancelled', fare: 9000),
      ]
      ..deliveries = [order('o', ago(0))];
    DriverHistoryFilter? asked;
    await open(
      t,
      DriverEarningsPage(
          service: s, revision: 0, onHistory: (f) => asked = f),
    );
    expect(find.text(r'$ 3.900'), findsWidgets);
    expect(find.textContaining('Bs 12'), findsWidgets);
    expect(find.text('Comisión Express'), findsNothing);
    await t.tap(find.text('Restaurante'));
    expect(asked!.service, 'restaurants');
    expect(asked!.period, 'today');
    expect(asked!.status, 'completed');
  });

  testWidgets('la comisión aparece cuando el pago la tiene', (t) async {
    final s = FakeMoney()
      ..trips = [trip('a', ago(0))]
      ..payments = [
        {'trip_id': 'a', 'commission_amount': 75}
      ];
    await open(
        t, DriverEarningsPage(service: s, revision: 0, onHistory: (_) {}));
    expect(find.text('Comisión Express'), findsOneWidget);
    expect(find.text(r'$ 1.425'), findsOneWidget);
  });

  testWidgets('con los retiros apagados no se nombra retirar', (t) async {
    await open(t, wallet(FakeMoney()));
    expect(find.text('Recargar'), findsOneWidget);
    expect(find.textContaining('etirar'), findsNothing);
  });

  testWidgets('un retiro bloqueado dice por qué y no se puede abrir',
      (t) async {
    final s = FakeMoney()
      ..withdrawal = {
        'enabled': true,
        'currency': 'CLP',
        'retirable': 100,
        'non_retirable': 12350,
        'can_request': false,
        'blocked_reason': 'Necesitas al menos CLP 1000 retirables.',
      };
    await open(t, wallet(s));
    expect(find.textContaining('Necesitas al menos'), findsOneWidget);
    await t.tap(find.text('Retirar'));
    await settle(t);
    expect(find.text('Retirar saldo'), findsNothing);
  });

  testWidgets('otra moneda bloquea la recarga', (t) async {
    final s = FakeMoney()..wallet = {'balance': 120, 'currency': 'BOB'};
    await open(t, wallet(s));
    expect(find.text('Tu saldo está en otra moneda'), findsOneWidget);
    expect(find.text('Recargar'), findsNothing);
  });

  testWidgets('deuda y ajuste avisan, y en Prueba solo se simulan',
      (t) async {
    final s = FakeMoney()
      ..debts = {'total': 1000}
      ..adjustments = {
        'total': 2800,
        'debts': [
          {'reason': 'Diferencia de caja'}
        ],
      };
    await open(t, wallet(s));
    expect(find.text(r'Deuda por cancelación: $ 1.000'), findsOneWidget);
    expect(find.text(r'Ajuste pendiente: $ 2.800'), findsOneWidget);
    expect(find.textContaining('Diferencia de caja'), findsOneWidget);
    expect(find.text('Simular pago'), findsNWidgets(2));
    expect(find.text('Pagar deuda'), findsNothing);
  });

  testWidgets('la recarga en pesos va de 1.000 a 100.000', (t) async {
    num? result;
    await open(
      t,
      Scaffold(
        body: Builder(
          builder: (c) => TextButton(
            onPressed: () async => result = await Navigator.push<num>(
              c,
              MaterialPageRoute(
                builder: (_) => const Scaffold(
                    body: DriverTopupForm(currency: 'CLP')),
              ),
            ),
            child: const Text('abrir'),
          ),
        ),
      ),
    );
    await t.tap(find.text('abrir'));
    await settle(t);
    await t.enterText(find.byType(TextField), '100001');
    await t.pump();
    await t.tap(find.text('Continuar al pago'));
    await settle(t);
    expect(result, isNull);
    expect(find.textContaining('El máximo por recarga'), findsOneWidget);
    await t.enterText(find.byType(TextField), '999');
    await t.pump();
    await t.tap(find.text('Continuar al pago'));
    await settle(t);
    expect(result, isNull);
    expect(find.textContaining('El mínimo por recarga'), findsOneWidget);
    // En pesos el punto separa miles.
    await t.enterText(find.byType(TextField), '3.000');
    await t.pump();
    await t.tap(find.text('Continuar al pago'));
    await settle(t);
    expect(result, 3000);
  });

  testWidgets('el retiro avisa el monto fuera de rango', (t) async {
    await open(
      t,
      Scaffold(
        body: Builder(
          builder: (c) => TextButton(
            onPressed: () => openDriverWithdrawal(c, FakeMoney(), const {
              'currency': 'BOB',
              'retirable': 50,
              'min_amount': 10,
            }),
            child: const Text('abrir'),
          ),
        ),
      ),
    );
    await t.tap(find.text('abrir'));
    await settle(t);
    await t.enterText(
        find.descendant(
            of: find.byKey(const ValueKey('driver-withdrawal-amount')),
            matching: find.byType(TextField)),
        '80');
    await t.pump();
    expect(find.textContaining('Solo puedes retirar hasta'), findsOneWidget);
    expect(find.textContaining('Efectivo'), findsNothing);
  });

  test('las referencias internas no se muestran', () {
    final coupon = driverMovementText({
      'type': 'adjustment',
      'reference': 'benefit:coupon:7d1f0a52-1111-4222-8333-944455556666',
    });
    expect(coupon.label, 'Cupón Express acreditado');
    expect(coupon.note, isNull);
    expect(driverMoney(-1500, 'CLP'), r'− $ 1.500');
  });

  for (final (name, page) in <(String, Widget Function(FakeMoney))>[
    ('historial', history),
    ('billetera', wallet),
    (
      'ganancias',
      (s) => DriverEarningsPage(service: s, revision: 0, onHistory: (_) {})
    ),
  ]) {
    testWidgets('$name no se desborda con letra grande', (t) async {
      final s = FakeMoney()
        ..trips = [trip('a', ago(0)), trip('b', ago(0), status: 'cancelled')]
        ..deliveries = [order('o', ago(0))]
        ..withdrawal = {
          'enabled': true,
          'currency': 'CLP',
          'retirable': 6500,
          'non_retirable': 5950,
          'can_request': true,
        };
      await open(t, page(s), scale: 1.8);
      expect(t.takeException(), isNull);
    });
  }
}
