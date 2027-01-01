import 'package:expressdelivery/driver_page_kit.dart';
import 'package:expressdelivery/driver_request_card.dart';
import 'package:expressdelivery/driver_work_modes.dart';
import 'package:expressdelivery/driver_zone_extras.dart';
import 'package:expressdelivery/driver_zone_extras_ui.dart';
import 'package:expressdelivery/express_account_pages.dart';
import 'package:expressdelivery/services/express_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// «Ofertado y precio fijo» en la app del conductor (maqueta, pantalla 13).
class FakeModes extends ExpressService {
  FakeModes({this.on = true});
  bool on;
  bool offered = true;
  bool fixed = true;
  double balance = 25;
  double debtLimit = 10;
  String currency = 'BOB';
  bool planRequired = true;
  bool planOk = true;
  int modeCalls = 0;
  int moneyCalls = 0;
  int saves = 0;
  final topups = <num>[];
  Map<String, dynamic> money = {};
  List<Map<String, dynamic>> payments = [];
  Map<String, dynamic>? zoneExtra;

  @override
  String get userId => 'yo';
  @override
  String get runtimeChannel => 'preview';
  @override
  Future<Map<String, dynamic>> appSettings({bool forceRefresh = false}) async =>
      {'driver_work_modes_enabled': on};

  // Como `my_driver_work_modes_v1`: valores efectivos. La comisión mínima
  // posible de la ciudad de prueba es la décima parte del límite.
  Map<String, dynamic> get _state {
    final paused = !planOk && balance + debtLimit < debtLimit / 10;
    return {
      'enabled': true,
      'offered': !planOk || offered,
      'fixed': !planOk || fixed,
      'can_choose': planOk,
      'percent': 10,
      'debt_limit': debtLimit,
      'min_balance': -debtLimit,
      'low_balance': -0.7 * debtLimit,
      'currency': currency,
      'balance': balance,
      'fixed_state': planOk
          ? (fixed ? 'ok' : 'off')
          : paused
          ? 'paused'
          : balance <= -0.7 * debtLimit
          ? 'low'
          : 'ok',
      'plan_required': planRequired,
      'plan_ok': planOk,
      'plan_until': planOk && planRequired ? '2026-12-28T12:00:00Z' : null,
      'block': paused ? 'saldo' : null,
    };
  }

  @override
  Future<Map<String, dynamic>> myDriverWorkModes() async {
    modeCalls++;
    return _state;
  }

  @override
  Future<Map<String, dynamic>> setMyDriverWorkModes(
    bool offered,
    bool fixed,
  ) async {
    saves++;
    this.offered = offered;
    this.fixed = fixed;
    return _state;
  }

  @override
  Future<Map<String, dynamic>> myDriverRideMoney(List<String> ids) async {
    moneyCalls++;
    return money;
  }

  @override
  Future<void> simulateDriverTopup(num amount) async {
    topups.add(amount);
    balance += amount;
  }

  @override
  Future<List<Map<String, dynamic>>> myPayments() async => payments;
  @override
  Future<Object?> driverZoneExtraTrip(String tripId) async => zoneExtra;
}

const _money = {
  'value': 7,
  'passenger_pays': 5,
  'coupon': 2,
  'percent': 10,
  'commission': 0.7,
  'extra': 1,
  'extra_name': 'Centro',
  'net': 7.3,
};

void main() {
  setUp(() {
    driverWorkModesRevision.value = 0;
  });

  Future<void> show(
    WidgetTester tester,
    Widget page, {
    Size size = const Size(390, 1600),
    bool dark = false,
    double scale = 1,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(brightness: dark ? Brightness.dark : Brightness.light),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: page,
      ),
    );
    await tester.pumpAndSettle();
  }

  test('apagado: no se llama a ninguna función nueva', () async {
    final service = FakeModes(on: false);
    final modes = DriverWorkModesController(service);
    await modes.refresh();
    await modes.ensureRides([
      {'id': 'r1', 'pricing_mode': 'fixed'},
    ]);
    expect(modes.data.enabled, isFalse);
    expect(modes.data.showsBenefits, isTrue);
    expect(service.modeCalls, 0);
    expect(service.moneyCalls, 0);
    expect(DriverWorkModesNotice.visible(modes.data), isFalse);
    modes.dispose();
  });

  test('apagado: los movimientos se llaman como antes', () {
    Map<String, dynamic> row(String reference) => {
      'type': 'earning',
      'reference': reference,
    };
    expect(
      driverMovementText(row('zone_extra:Centro')).label,
      'Adicional de zona',
    );
    expect(
      driverMovementText(row('benefit:coupon:1')).label,
      'Cupón Express acreditado',
    );
    expect(
      driverMovementText(row('zone_extra:Centro'), workModes: true).label,
      'Adicional Centro',
    );
    expect(
      driverMovementText(row('benefit:coupon:1'), workModes: true).label,
      'Cupón de Express',
    );
    final commission = driverMovementText({
      'type': 'commission',
      'reference': 'commission:trip:abc',
    }, workModes: true);
    expect(commission.label, 'Comisión Express');
    expect(commission.note, isNull);
  });

  test('montos de la oferta, con y sin cupón, en BOB y CLP', () {
    final bob = DriverRideMoney.parse(_money)!;
    expect(
      bob.couponLine('BOB'),
      'El pasajero te paga Bs 5 · Express te pone Bs 2',
    );
    expect(bob.extraLabel('BOB'), '+ Bs 1 adicional Centro');
    expect(bob.commissionLine('BOB'), 'Comisión Bs 0.70 · Te quedan Bs 7.30');

    final clp = DriverRideMoney.parse({
      'value': 2500,
      'passenger_pays': 2500,
      'coupon': 0,
      'commission': 250,
      'extra': 0,
      'net': 2250,
    })!;
    expect(clp.couponLine('CLP'), isNull);
    expect(clp.extraLabel('CLP'), isNull);
    expect(clp.commissionLine('CLP'), 'Comisión \$ 250 · Te quedan \$ 2.250');
    expect(DriverRideMoney.parse(null), isNull);
  });

  test('sin comisión solo se dice lo que queda con cupón o adicional', () {
    DriverRideMoney money(num coupon, num extra) => DriverRideMoney.parse({
      'value': 20,
      'passenger_pays': 20 - coupon,
      'coupon': coupon,
      'commission': 0,
      'extra': extra,
      'net': 20 + extra,
    })!;
    expect(money(0, 0).commissionLine('BOB'), isNull);
    expect(money(2, 0).commissionLine('BOB'), 'Te quedan Bs 20');
    expect(money(0, 1).commissionLine('BOB'), 'Te quedan Bs 21');
  });

  test('solo se piden montos de precio fijo y con el modo encendido', () async {
    final service = FakeModes()..money = {'r1': _money};
    final modes = DriverWorkModesController(service);
    await modes.ensureRides([
      {'id': 'r1', 'pricing_mode': 'fixed'},
      {'id': 'r2', 'pricing_mode': 'offer'},
    ]);
    expect(service.moneyCalls, 0, reason: 'aún no se sabe si está encendido');
    await modes.refresh();
    expect(service.moneyCalls, 1);
    expect(modes.moneyFor({'id': 'r1'})?.commission, 0.7);
    expect(modes.moneyFor({'id': 'r2'}), isNull);
    modes.dispose();
  });

  test('con precio fijo apagado, el ofertado no anuncia adicional', () async {
    final service = _ExtrasService();
    final extras = DriverZoneExtrasController(service)
      ..apply(const ZoneExtras(enabled: true, fixedOnly: true));
    final offer = {
      'id': 'r1',
      'pricing_mode': 'offer',
      'proposed_fare': 7,
      'currency': 'BOB',
    };
    await extras.ensureRequests([offer]);
    expect(extras.requestNote(offer), isNull);
    expect(extras.requestNote({...offer, 'pricing_mode': 'fixed'}), isNotNull);
    expect(zoneExtraCardText(extras.data).$2, 'Ahora · Precio fijo');
    extras.dispose();
  });

  test('ofertado sin plan: comisión sobre el monto que se ofrece', () {
    const noPlan = DriverWorkModes(
      enabled: true,
      fixed: true,
      canChoose: false,
      percent: 10,
    );
    Map<String, dynamic> ride(
      String mode, [
      Map<String, dynamic> extra = const {},
    ]) => {'pricing_mode': mode, 'currency': 'BOB', ...extra};
    String? line(
      Map<String, dynamic> r,
      num? amount, [
      DriverWorkModes modes = noPlan,
    ]) => driverOfferCommissionLine(modes, r, amount);

    expect(line(ride('offer'), 7), 'Comisión Bs 0.70 · Te quedan Bs 6.30');
    expect(
      line(ride('driver_offer'), 12.5),
      'Comisión Bs 1.25 · Te quedan Bs 11.25',
    );
    expect(
      line(ride('offer', {'currency': 'CLP'}), 2555),
      'Comisión \$ 256 · Te quedan \$ 2.299',
    );
    for (final other in [
      ride('fixed'),
      ride('agreed'),
      ride('offer', {'service_mode': 'parcel'}),
      ride('offer', {'_express_delivery': true}),
      ride('offer', {'marketplace_order_id': 'm1'}),
    ]) {
      expect(line(other, 7), isNull, reason: '$other');
    }
    expect(line(ride('offer'), null), isNull);
    expect(line(ride('offer'), 0), isNull);
    expect(line(ride('offer'), 7, DriverWorkModes.off), isNull);
    expect(
      line(
        ride('offer'),
        7,
        const DriverWorkModes(enabled: true, percent: 10),
      ),
      isNull,
      reason: 'con plan no paga',
    );
  });

  testWidgets('la comisión sigue al monto elegido en la solicitud', (
    tester,
  ) async {
    await show(
      tester,
      DriverRequestView(
        title: 'Solicitud de viaje',
        ring: const SizedBox(width: 56, height: 56),
        name: 'Camila R.',
        subtitle: '',
        priceLabel: 'Ofrece',
        price: 'Bs 10',
        fixed: false,
        from: 'A',
        to: 'B',
        pickupDistance: '350 m',
        tripDistance: '1,0 km',
        payment: 'Efectivo',
        fare: 10,
        steps: const [1, 2, 3],
        money: (v) => driverMoney(v, 'BOB'),
        offerNote: (amount) =>
            'Comisión sobre ${driverMoney(amount, 'BOB')}',
        onClose: () {},
        onAccept: () {},
        onQuickOffer: (_) {},
      ),
      size: const Size(390, 900),
    );
    expect(find.text('Comisión sobre Bs 10'), findsOneWidget);
    await tester.tap(find.text('+ Bs 2'));
    await tester.pumpAndSettle();
    expect(find.text('Comisión sobre Bs 12'), findsOneWidget);
  });

  bool isOn(WidgetTester tester, String mode) => tester
      .widget<Switch>(
        find.descendant(
          of: find.byKey(ValueKey('work-mode-$mode')),
          matching: find.byType(Switch),
        ),
      )
      .value;

  double top(WidgetTester tester, String mode) =>
      tester.getTopLeft(find.byKey(ValueKey('work-mode-$mode'))).dy;

  Future<void> tapMode(WidgetTester tester, String mode) async {
    await tester.tap(find.byKey(ValueKey('work-mode-$mode')));
    await tester.pumpAndSettle();
  }

  testWidgets('con plan: los dos, sin comisión y sin saldo', (tester) async {
    await show(tester, DriverWorkModesPage(service: FakeModes()));
    for (final text in [
      'Qué viajes recibo',
      'Ofertado',
      'Con tu plan. Sin beneficios.',
      'Plan activo',
      'Hasta el 28/12',
      'Precio fijo',
      'Sin comisión con tu plan. Con cupones y adicionales.',
    ]) {
      expect(find.text(text), findsOneWidget, reason: text);
    }
    expect(find.text('Recargar'), findsNothing);
    expect(find.textContaining('Saldo'), findsNothing);
    expect(top(tester, 'offered'), lessThan(top(tester, 'fixed')));
  });

  testWidgets('con plan: se apaga y enciende, pero queda al menos uno', (
    tester,
  ) async {
    final service = FakeModes()..balance = 0;
    await show(tester, DriverWorkModesPage(service: service));
    await tapMode(tester, 'offered');
    expect(service.saves, 1);
    expect(isOn(tester, 'offered'), isFalse);
    await tapMode(tester, 'fixed');
    expect(find.text('Elige al menos uno'), findsOneWidget);
    expect(service.saves, 1);
    await tapMode(tester, 'offered');
    await tapMode(tester, 'fixed');
    expect(service.saves, 3);
    expect(isOn(tester, 'offered'), isTrue);
    expect(isOn(tester, 'fixed'), isFalse);
  });

  testWidgets('con plan y deuda: fila para recargar', (tester) async {
    final service = FakeModes()..balance = -4;
    await show(tester, DriverWorkModesPage(service: service));
    expect(find.text('Debes Bs 4'), findsOneWidget);
    expect(find.text('Recargar'), findsOneWidget);
    expect(find.textContaining('Puedes deber'), findsNothing);
  });

  testWidgets('sin plan: recibe los dos, sin poder apagarlos', (tester) async {
    final service = FakeModes()
      ..planOk = false
      ..balance = 0;
    await show(tester, DriverWorkModesPage(service: service));
    for (final text in [
      'Pagas 10 % por viaje. Con cupones y adicionales.',
      'Saldo Bs 0',
      'Puedes deber hasta Bs 10',
      'Recargar',
      'Pagas 10 % por viaje. Sin cupones ni adicionales.',
      'Sin plan vigente',
      'Ver planes',
    ]) {
      expect(find.text(text), findsOneWidget, reason: text);
    }
    expect(find.textContaining('En pausa'), findsNothing);
    expect(isOn(tester, 'fixed'), isTrue);
    expect(isOn(tester, 'offered'), isTrue);
    expect(top(tester, 'fixed'), lessThan(top(tester, 'offered')));
    for (final mode in ['fixed', 'offered']) {
      await tapMode(tester, mode);
      expect(
        find.text(
          'Sin plan recibes todos los viajes. Con un plan eliges y no pagas comisión.',
        ),
        findsOneWidget,
      );
      // El aviso ofrece la salida: hay un «Ver planes» más, dentro de él.
      expect(
        find.widgetWithText(SnackBarAction, 'Ver planes'),
        findsOneWidget,
      );
      ScaffoldMessenger.of(
        tester.element(find.byKey(ValueKey('work-mode-$mode'))),
      ).removeCurrentSnackBar();
      await tester.pumpAndSettle();
    }
    expect(service.saves, 0);
  });

  testWidgets('el aviso de Precio fijo sin plan abre los planes', (
    tester,
  ) async {
    final service = FakeModes()..planOk = false;
    await show(
      tester,
      DriverWorkModesPage(
        service: service,
        plansPage: (_) => const Text('Los planes'),
      ),
    );
    await tapMode(tester, 'fixed');
    await tester.tap(find.widgetWithText(SnackBarAction, 'Ver planes'));
    await tester.pumpAndSettle();
    expect(find.text('Los planes'), findsOneWidget);
  });

  for (final mode in ['fixed', 'offered']) {
    testWidgets('en pausa, tocar $mode abre la recarga', (tester) async {
      final service = FakeModes()
        ..planOk = false
        ..balance = -10;
      await show(tester, DriverWorkModesPage(service: service));
      expect(isOn(tester, 'offered'), isFalse);
      expect(isOn(tester, 'fixed'), isFalse);
      await tapMode(tester, mode);
      expect(find.text('Continuar al pago'), findsOneWidget);
      expect(service.saves, 0);
    });
  }

  testWidgets('en Prueba la recarga es simulada y baja la deuda', (
    tester,
  ) async {
    final service = FakeModes()
      ..planOk = false
      ..balance = -10;
    await show(tester, DriverWorkModesPage(service: service));
    expect(find.text('Debes Bs 10'), findsOneWidget);
    // Una sola fila: la deuda y la pausa no se repiten en otro aviso.
    expect(find.text('En pausa hasta que recargues'), findsOneWidget);
    expect(find.text('Recargar'), findsOneWidget);
    expect(isOn(tester, 'fixed'), isFalse);
    await tester.tap(find.text('Recargar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bs 20'));
    await tester.pump();
    await tester.tap(find.text('Continuar al pago'));
    await tester.pumpAndSettle();
    expect(service.topups, [20]);
    expect(
      find.text('Recarga simulada en Prueba; no hubo cobro real.'),
      findsOneWidget,
    );
    expect(find.text('Saldo Bs 10'), findsOneWidget);
    expect(find.textContaining('En pausa'), findsNothing);
    expect(isOn(tester, 'fixed'), isTrue);
  });

  testWidgets('sin plan, la fila Ver planes abre los planes', (tester) async {
    final service = FakeModes()..planOk = false;
    await show(
      tester,
      DriverWorkModesPage(
        service: service,
        plansPage: (_) => const Text('Los planes'),
      ),
    );
    await tester.tap(find.text('Ver planes'));
    await tester.pumpAndSettle();
    expect(find.text('Los planes'), findsOneWidget);
    // Al volver con el plan pagado se refresca.
    service.planOk = true;
    tester.state<NavigatorState>(find.byType(Navigator).last).pop();
    await tester.pumpAndSettle();
    expect(isOn(tester, 'offered'), isTrue);
    expect(find.text('Plan activo'), findsOneWidget);
    expect(service.saves, 0);
  });

  testWidgets('sin plan obligatorio no se muestra la fila del plan', (
    tester,
  ) async {
    final service = FakeModes()..planRequired = false;
    await show(tester, DriverWorkModesPage(service: service));
    expect(find.text('Plan activo'), findsNothing);
    expect(find.text('Ver planes'), findsNothing);
  });

  test('en pausa, la etiqueta del inicio lo dice', () async {
    final service = FakeModes()
      ..planOk = false
      ..balance = -10;
    final modes = DriverWorkModes.parse(await service.myDriverWorkModes());
    expect(modes.label, 'Viajes en pausa');
    expect(modes.offeredOn, isFalse);
    service.balance = -7;
    final low = DriverWorkModes.parse(await service.myDriverWorkModes());
    expect(low.label, 'Ofertado y precio fijo');
    expect(low.lowBalanceNow, isTrue);
  });

  testWidgets('etiqueta del inicio: dice el modo y se puede tocar', (
    tester,
  ) async {
    var taps = 0;
    for (final (offered, fixed, label) in [
      (true, true, 'Ofertado y precio fijo'),
      (true, false, 'Ofertado'),
      (false, true, 'Precio fijo'),
    ]) {
      await show(
        tester,
        FittedBox(
          fit: BoxFit.scaleDown,
          child: DriverWorkModesPill(
            modes: DriverWorkModes(
              enabled: true,
              offered: offered,
              fixed: fixed,
            ),
            onTap: () => taps++,
          ),
        ),
        size: const Size(320, 600),
      );
      await tester.tap(find.text(label));
    }
    expect(taps, 3);
  });

  for (final dark in [false, true]) {
    testWidgets('320 px y letra grande sin desbordes (oscuro: $dark)', (
      tester,
    ) async {
      final service = FakeModes()
        ..currency = 'CLP'
        ..debtLimit = 1400
        ..balance = -1400
        ..planOk = false;
      await show(
        tester,
        DriverWorkModesPage(service: service),
        size: const Size(320, 1800),
        dark: dark,
        scale: 1.5,
      );
      expect(find.text('Debes \$ 1.400'), findsOneWidget);
      expect(find.text('En pausa hasta que recargues'), findsOneWidget);
      expect(find.text('Ver planes'), findsOneWidget);
      expect(tester.takeException(), isNull);

      for (final balance in [-1400.0, -1000.0]) {
        service.balance = balance;
        await show(
          tester,
          Scaffold(
            body: DriverWorkModesNotice(
              modes: DriverWorkModes.parse(await service.myDriverWorkModes()),
              onRecharge: () {},
            ),
          ),
          size: const Size(320, 700),
          dark: dark,
          scale: 1.5,
        );
        final paused = balance == -1400;
        expect(
          find.text(
            paused ? 'Viajes en pausa' : 'Debes \$ 1.000 de comisiones',
          ),
          findsOneWidget,
        );
        expect(
          find.text(
            paused
                ? 'Recarga o compra un plan'
                : 'Al llegar a \$ 1.400 se pausa',
          ),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      }

      await show(
        tester,
        DriverRequestView(
          title: 'Solicitud de viaje',
          ring: const SizedBox(width: 56, height: 56),
          name: 'Camila R.',
          subtitle: '4.9 (37)',
          priceLabel: 'Viaje',
          price: 'Bs 7',
          fixed: true,
          category: 'Mototaxi',
          headline: 'El pasajero te paga Bs 5 · Express te pone Bs 2',
          tags: const [
            (label: 'Precio fijo', strong: false),
            (
              label: '+ Bs 1 adicional Barrio Veinticinco de Mayo',
              strong: true,
            ),
          ],
          notes: const [
            DriverRequestNote(
              icon: Icons.percent_rounded,
              text: 'Comisión Bs 0.70 · Te quedan Bs 7.30',
            ),
          ],
          from: '18 de Septiembre con Sotomayor',
          to: 'Vivar con Serrano',
          pickupDistance: '350 m',
          tripDistance: '1,0 km',
          payment: 'Efectivo',
          fare: 7,
          steps: const [1, 2, 3],
          money: (v) => driverMoney(v, 'BOB'),
          onClose: () {},
          onAccept: () {},
          onQuickOffer: (_) {},
        ),
        size: const Size(320, 780),
        dark: dark,
      );
      expect(find.text('Aceptar · Bs 7'), findsOneWidget);
      expect(find.text('+ Bs 1'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('viaje terminado: desglose y billetera', (tester) async {
    final service = FakeModes()
      ..payments = [
        {
          'trip_id': 't1',
          'commission_amount': 0.7,
          'commission_percent': 10,
          'driver_net_amount': 4.3,
          'currency': 'BOB',
          'method': 'cash',
        },
      ]
      ..zoneExtra = {
        'amount': 1,
        'status': 'paid',
        'zone_name': 'Centro',
        'currency': 'BOB',
      };
    final record = DriverRecord(
      service: 'ride',
      data: {
        'id': 't1',
        'status': 'completed',
        'final_fare': 5,
        'promotion_credit_amount': 2,
      },
      route: {
        'pricing_mode': 'fixed',
        'benefit_original_fare': 7,
        'benefit_discount_amount': 2,
      },
      trip: true,
      created: DateTime.now(),
      when: DateTime.now(),
      amount: 7,
      currency: 'BOB',
    );
    await show(
      tester,
      DriverRecordDetailPage(service: service, record: record, finished: true),
      size: const Size(320, 1800),
    );
    for (final text in [
      'Viaje terminado',
      'Valor del viaje',
      'El pasajero te paga',
      'Express te pone',
      'Adicional Centro',
      'Comisión Express 10 %',
      'Te queda',
      'Bs 7.30',
      'Ver mi billetera',
    ]) {
      expect(find.text(text), findsOneWidget, reason: text);
    }
    expect(find.textContaining('· Precio fijo'), findsOneWidget);
    expect(find.text('Soporte'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  for (final (mode, suffix) in [('offer', ' · Ofertado'), (null, null)]) {
    testWidgets('viaje terminado con comisión, modo $mode', (tester) async {
      final service = FakeModes()
        ..payments = [
          {'trip_id': 't1', 'commission_amount': 0.7, 'currency': 'BOB'},
        ];
      final record = DriverRecord(
        service: 'ride',
        data: {'id': 't1', 'status': 'completed', 'final_fare': 7},
        route: {'pricing_mode': ?mode},
        trip: true,
        created: DateTime.now(),
        when: DateTime.now(),
        amount: 7,
        currency: 'BOB',
      );
      await show(
        tester,
        DriverRecordDetailPage(service: service, record: record),
      );
      expect(find.text('Comisión Express'), findsOneWidget);
      expect(find.textContaining('· Precio fijo'), findsNothing);
      if (suffix != null) {
        expect(find.textContaining(suffix), findsOneWidget);
      }
    });
  }
}

class _ExtrasService extends ExpressService {
  @override
  Future<Map<String, dynamic>> driverZoneExtrasForRequests(
    List<String> ids,
  ) async => {for (final id in ids) id: 1};
}
