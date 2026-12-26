import 'package:expressdelivery/driver_page_kit.dart';
import 'package:expressdelivery/driver_request_card.dart';
import 'package:expressdelivery/driver_work_modes.dart';
import 'package:expressdelivery/driver_zone_extras.dart';
import 'package:expressdelivery/driver_zone_extras_ui.dart';
import 'package:expressdelivery/express_account_pages.dart';
import 'package:expressdelivery/services/express_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// «Ofertado y precio fijo» en la app del conductor (maqueta, pantalla 13).
class FakeModes extends ExpressService {
  FakeModes({this.on = true});
  bool on;
  bool offered = true;
  bool fixed = true;
  double balance = 25;
  double minBalance = 5;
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

  Map<String, dynamic> get _state => {
    'enabled': true,
    'offered': offered,
    'fixed': fixed,
    'percent': 10,
    'min_balance': minBalance,
    'low_balance': minBalance * 2,
    'currency': currency,
    'balance': balance,
    'fixed_state': !fixed
        ? 'off'
        : balance < minBalance
        ? 'paused'
        : balance < minBalance * 2
        ? 'low'
        : 'ok',
    'plan_required': planRequired,
    'plan_ok': planOk,
    'plan_until': planOk ? '2026-12-28T12:00:00Z' : null,
    'block': null,
  };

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
    SharedPreferences.setMockInitialValues({});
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
    expect(driverStartAmounts(5), [5, 10, 20]);
    expect(driverStartAmounts(700), [700, 1400, 2800]);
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

  testWidgets('las dos tarjetas, con plan y saldo', (tester) async {
    await show(tester, DriverWorkModesPage(service: FakeModes()));
    for (final text in [
      'Qué viajes recibo',
      'Ofertado',
      'Pagas tu plan. Sin beneficios.',
      'Plan activo',
      'Hasta el 28/12',
      'Precio fijo',
      'Pagas 10 % por viaje, de tu saldo. Con cupones y adicionales.',
      'Saldo Bs 25',
      'Recargar',
    ]) {
      expect(find.text(text), findsOneWidget, reason: text);
    }
    expect(find.text('Precio fijo en pausa'), findsNothing);
  });

  testWidgets('no deja apagar los dos', (tester) async {
    final service = FakeModes()..fixed = false;
    await show(tester, DriverWorkModesPage(service: service));
    await tester.tap(find.byKey(const ValueKey('work-mode-offered')));
    await tester.pumpAndSettle();
    expect(find.text('Elige al menos uno'), findsOneWidget);
    expect(service.saves, 0);
    expect(service.offered, isTrue);
  });

  testWidgets('sin saldo: pide recargar y no enciende precio fijo', (
    tester,
  ) async {
    final service = FakeModes()
      ..fixed = false
      ..balance = 0;
    await show(tester, DriverWorkModesPage(service: service));
    await tester.tap(find.byKey(const ValueKey('work-mode-fixed')));
    await tester.pumpAndSettle();
    expect(find.text('Recarga para empezar'), findsOneWidget);
    expect(
      find.text('Mínimo Bs 5. De tu saldo sale el 10 % de cada viaje.'),
      findsOneWidget,
    );
    for (final amount in ['Bs 5', 'Bs 10', 'Bs 20']) {
      expect(find.text(amount), findsOneWidget);
    }
    await tester.tap(find.text('Ahora no'));
    await tester.pumpAndSettle();
    expect(service.saves, 0);
    expect(service.fixed, isFalse);
  });

  testWidgets('en Prueba la recarga es simulada y enciende precio fijo', (
    tester,
  ) async {
    final service = FakeModes()
      ..fixed = false
      ..balance = 0;
    await show(tester, DriverWorkModesPage(service: service));
    await tester.tap(find.byKey(const ValueKey('work-mode-fixed')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Recargar').last);
    await tester.pumpAndSettle();
    expect(service.topups, [20]);
    expect(
      find.text('Recarga simulada en Prueba; no hubo cobro real.'),
      findsOneWidget,
    );
    expect(service.fixed, isTrue);
    expect(find.text('Saldo Bs 20'), findsOneWidget);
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

  test('al entrar la recarga, precio fijo se enciende solo', () async {
    final service = FakeModes()
      ..fixed = false
      ..balance = 0;
    await setDriverFixedPending(service, true);
    final modes = DriverWorkModesController(service);
    await modes.refresh();
    expect(service.saves, 0);
    service.balance = 20;
    await modes.refresh();
    expect(service.saves, 1);
    expect(modes.data.fixed, isTrue);
    await modes.refresh();
    expect(service.saves, 1);
    modes.dispose();
  });

  testWidgets('en pausa y sin plan', (tester) async {
    final service = FakeModes()
      ..balance = 3
      ..planOk = false;
    await show(tester, DriverWorkModesPage(service: service));
    expect(find.text('Precio fijo en pausa'), findsOneWidget);
    expect(find.text('Recarga Bs 5 o más'), findsOneWidget);
    expect(find.text('Sin plan vigente'), findsOneWidget);
    expect(find.text('Elige un plan para recibir ofertados'), findsOneWidget);
    expect(find.text('Ver planes'), findsOneWidget);
  });

  bool isOn(WidgetTester tester, String mode) => tester
      .widget<Switch>(
        find.descendant(
          of: find.byKey(ValueKey('work-mode-$mode')),
          matching: find.byType(Switch),
        ),
      )
      .value;

  testWidgets('sin plan ni saldo los interruptores salen apagados', (
    tester,
  ) async {
    final service = FakeModes()
      ..balance = 0
      ..planOk = false;
    await show(tester, DriverWorkModesPage(service: service));
    expect(isOn(tester, 'offered'), isFalse);
    expect(isOn(tester, 'fixed'), isFalse);
    expect(
      DriverWorkModes.parse(await service.myDriverWorkModes()).label,
      'Elige qué viajes recibir',
    );
    // Precio fijo pide la recarga; al entrar el saldo se enciende.
    await tester.tap(find.byKey(const ValueKey('work-mode-fixed')));
    await tester.pumpAndSettle();
    expect(find.text('Recarga para empezar'), findsOneWidget);
    await tester.tap(find.text('Recargar').last);
    await tester.pumpAndSettle();
    expect(isOn(tester, 'fixed'), isTrue);
    expect(isOn(tester, 'offered'), isFalse);
    // Es lo único que recibe: no se puede apagar.
    await tester.tap(find.byKey(const ValueKey('work-mode-fixed')));
    await tester.pumpAndSettle();
    expect(find.text('Elige al menos uno'), findsOneWidget);
    expect(service.saves, 0);
  });

  testWidgets('sin plan, Ofertado lleva a los planes y no se enciende', (
    tester,
  ) async {
    final service = FakeModes()
      ..offered = false
      ..planOk = false;
    await show(
      tester,
      DriverWorkModesPage(
        service: service,
        plansPage: (_) => const Text('Los planes'),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('work-mode-offered')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Los planes'), findsOneWidget);
    expect(service.offered, isTrue);
    // Con el plan pagado ya sale encendido.
    service.planOk = true;
    tester.state<NavigatorState>(find.byType(Navigator).last).pop();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(isOn(tester, 'offered'), isTrue);
  });

  testWidgets('en pausa se puede apagar precio fijo', (tester) async {
    final service = FakeModes()..balance = 0;
    await show(tester, DriverWorkModesPage(service: service));
    await tester.tap(find.text('Apagar precio fijo'));
    await tester.pumpAndSettle();
    expect(service.saves, 1);
    expect(service.offered, isTrue);
    expect(service.fixed, isFalse);
    expect(find.text('Precio fijo en pausa'), findsNothing);
    expect(find.text('Apagar precio fijo'), findsNothing);
  });

  testWidgets('sin plan se puede apagar ofertado', (tester) async {
    final service = FakeModes()..planOk = false;
    await show(tester, DriverWorkModesPage(service: service));
    await tester.tap(find.text('Apagar ofertado'));
    await tester.pumpAndSettle();
    expect(service.saves, 1);
    expect(service.offered, isFalse);
    expect(service.fixed, isTrue);
    expect(find.text('Elige un plan para recibir ofertados'), findsNothing);
    expect(find.text('Apagar ofertado'), findsNothing);
  });

  testWidgets('si el otro no está elegido, no sale el botón de apagar', (
    tester,
  ) async {
    final onlyFixed = FakeModes()
      ..offered = false
      ..balance = 0;
    await show(tester, DriverWorkModesPage(service: onlyFixed));
    expect(find.text('Precio fijo en pausa'), findsOneWidget);
    expect(find.text('Apagar precio fijo'), findsNothing);

    await tester.pumpWidget(const SizedBox());
    final onlyOffered = FakeModes()
      ..fixed = false
      ..planOk = false;
    await show(tester, DriverWorkModesPage(service: onlyOffered));
    expect(find.text('Elige un plan para recibir ofertados'), findsOneWidget);
    expect(find.text('Apagar ofertado'), findsNothing);
  });

  testWidgets('sin plan obligatorio no se pide plan', (tester) async {
    final service = FakeModes()
      ..planRequired = false
      ..planOk = false;
    await show(tester, DriverWorkModesPage(service: service));
    expect(find.text('Sin plan vigente'), findsNothing);
    expect(find.text('Ver planes'), findsNothing);
  });

  for (final dark in [false, true]) {
    testWidgets('320 px y letra grande sin desbordes (oscuro: $dark)', (
      tester,
    ) async {
      final service = FakeModes()
        ..currency = 'CLP'
        ..minBalance = 700
        ..balance = 100
        ..planOk = false;
      await show(
        tester,
        DriverWorkModesPage(service: service),
        size: const Size(320, 1800),
        dark: dark,
        scale: 1.5,
      );
      expect(find.text('Recarga \$ 700 o más'), findsOneWidget);
      expect(find.text('Ver planes'), findsOneWidget);
      expect(find.text('Apagar ofertado'), findsOneWidget);
      expect(find.text('Apagar precio fijo'), findsOneWidget);
      expect(tester.takeException(), isNull);

      for (final balance in [100.0, 900.0]) {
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
        expect(
          find.text(
            balance < 700
                ? 'Precio fijo en pausa'
                : 'Te quedan \$ 900 para comisiones',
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
      route: {'benefit_original_fare': 7, 'benefit_discount_amount': 2},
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
}

class _ExtrasService extends ExpressService {
  @override
  Future<Map<String, dynamic>> driverZoneExtrasForRequests(
    List<String> ids,
  ) async => {for (final id in ids) id: 1};
}
