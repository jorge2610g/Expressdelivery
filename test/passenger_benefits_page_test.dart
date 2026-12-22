import 'dart:io';

import 'package:expressdelivery/passenger_benefits_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

final _now = DateTime(2026, 12, 22, 10);

Map<String, dynamic> _data({bool ready = false, bool empty = false}) => {
      'currency': 'CLP',
      'free_trip': empty
          ? null
          : {
              'threshold': 5,
              'progress': ready ? 0 : 3,
              'free_trip_cap': 2000,
              'currency': 'CLP',
              'service_type': 'moto',
              'ends_at': DateTime(2027, 1, 1).toUtc().toIso8601String(),
              if (ready) 'code': 'EX-GRATIS',
            },
      'coupons': empty
          ? []
          : [
              {
                'code': 'EXP-4H8T-2WPC',
                'name': 'Regalo de Navidad',
                'discount_type': 'fixed',
                'value': 1000,
                'expires_at': DateTime(2027, 1, 1).toUtc().toIso8601String(),
              },
            ],
      'history': empty
          ? []
          : [
              {
                'name': 'Viaje gratis',
                'amount': 1800,
                'currency': 'CLP',
                'created_at': DateTime(2026, 12, 12, 9).toIso8601String(),
              },
            ],
    };

final _food = [
  {
    'code': 'SABOR2000',
    'title': 'Regalo para comer',
    'discount_type': 'fixed',
    'discount_value': 2000,
    'currency_code': 'CLP',
    'ends_at': DateTime(2026, 12, 24).toUtc().toIso8601String(),
    'status': 'available',
  },
  {'code': 'VIEJO', 'title': 'Vencido', 'status': 'expired'},
];

class _Result {
  String? ride;
  bool food = false;
}

Future<_Result> _open(
  WidgetTester tester, {
  Future<Map<String, dynamic>> Function()? load,
  Future<Map<String, dynamic>> Function(String)? claim,
  Future<Map<String, dynamic>> Function(String)? save,
  Size size = const Size(390, 1500),
  double text = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final result = _Result();
  await tester.pumpWidget(MaterialApp(
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context)
          .copyWith(textScaler: TextScaler.linear(text)),
      child: child!,
    ),
    home: Builder(
      builder: (context) => TextButton(
        onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => PassengerBenefitsPage(
            source: PassengerBenefitsSource(
              load: load ?? () async => _data(),
              foodCoupons: () async => _food,
              claimGift: claim ?? (_) async => {'status': 'claimed'},
              saveFood: save ?? (_) async => {'ok': true},
            ),
            onUseRide: (code) => result.ride = code,
            onUseFood: () => result.food = true,
            now: () => _now,
          ),
        )),
        child: const Text('abrir'),
      ),
    ),
  ));
  await tester.tap(find.text('abrir'));
  await tester.pumpAndSettle();
  return result;
}

void main() {
  testWidgets('muestra el viaje gratis, los cupones y los usados',
      (tester) async {
    await _open(tester);
    expect(find.text('Te faltan 2 viajes para uno gratis'), findsOneWidget);
    expect(find.text('Haz 5 viajes pagados y el sexto es gratis.'),
        findsOneWidget);
    expect(find.text('En mototaxi · hasta \$ 2.000 · válido hasta el 31 dic'),
        findsOneWidget);
    expect(find.text('Usar mi viaje gratis'), findsNothing);
    expect(find.text('Tus cupones (2)'), findsOneWidget);
    expect(find.text('\$ 1.000'), findsOneWidget);
    expect(find.text('Vence en 9 días'), findsOneWidget);
    expect(find.text('Vence mañana'), findsOneWidget);
    expect(find.text('Ahorraste \$ 1.800'), findsNothing);
    await tester.tap(find.text('Cupones usados'));
    await tester.pump();
    expect(find.text('Ahorraste \$ 1.800'), findsOneWidget);
    expect(find.text('12 dic 2026'), findsOneWidget);
  });

  testWidgets('«Usar» lleva el código al viaje o abre los restaurantes',
      (tester) async {
    var result = await _open(tester);
    await tester.tap(find.text('Usar').first);
    await tester.pumpAndSettle();
    expect(result.ride, 'EXP-4H8T-2WPC');
    expect(find.byType(PassengerBenefitsPage), findsNothing);

    result = await _open(tester);
    await tester.tap(find.text('Usar').last);
    await tester.pumpAndSettle();
    expect(result.food, isTrue);
  });

  testWidgets('el viaje gratis ganado se usa con su código', (tester) async {
    final result =
        await _open(tester, load: () async => _data(ready: true));
    expect(find.text('¡Tu próximo viaje es gratis!'), findsOneWidget);
    await tester.tap(find.text('Usar mi viaje gratis'));
    await tester.pumpAndSettle();
    expect(result.ride, 'EX-GRATIS');
  });

  testWidgets('el detalle dice dónde vale y cuándo vence', (tester) async {
    final result = await _open(tester);
    await tester.tap(find.text('Regalo de Navidad'));
    await tester.pumpAndSettle();
    expect(find.text('\$ 1.000 en tu viaje'), findsOneWidget);
    expect(find.text('31 de diciembre de 2026'), findsOneWidget);
    await tester.tap(find.text('Usar en un viaje'));
    await tester.pumpAndSettle();
    expect(result.ride, 'EXP-4H8T-2WPC');
  });

  testWidgets('un código malo deja el mensaje del servidor bajo el campo',
      (tester) async {
    await _open(tester,
        claim: (code) async => {
              'status': 'taken',
              'message': 'Este cupón ya fue cargado en otra cuenta.',
            });
    await tester.enterText(find.byKey(const ValueKey('benefits-code')), 'abc');
    await tester.pump();
    await tester.tap(find.text('Agregar'));
    await tester.pumpAndSettle();
    expect(find.text('Este cupón ya fue cargado en otra cuenta.'),
        findsOneWidget);
    expect(find.text('ABC'), findsOneWidget);
  });

  testWidgets('si no es un regalo se prueba como cupón de comida',
      (tester) async {
    String? saved;
    await _open(tester, claim: (_) async => {'status': 'not_gift'},
        save: (code) async {
      saved = code;
      return {'ok': true};
    });
    await tester.enterText(
        find.byKey(const ValueKey('benefits-code')), 'sabor10');
    await tester.pump();
    await tester.tap(find.text('Agregar'));
    await tester.pumpAndSettle();
    expect(saved, 'SABOR10');
    expect(find.text('Cupón de comida guardado en tu cuenta.'), findsOneWidget);
  });

  testWidgets('vacío y error con Reintentar', (tester) async {
    var fail = true;
    await _open(tester, load: () async {
      if (fail) throw StateError('sin red');
      return _data(empty: true);
    });
    expect(find.text('No se pudieron cargar tus beneficios.'), findsOneWidget);
    fail = false;
    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('benefits-free-trip')), findsNothing);
    expect(find.text('Tus cupones (1)'), findsOneWidget); // el de comida
  });

  testWidgets('entra a 320 de ancho con letra grande', (tester) async {
    await _open(tester,
        size: const Size(320, 2600),
        text: 1.6,
        load: () async => _data(ready: true));
    expect(tester.takeException(), isNull);
  });

  test('cupones de porcentaje y viaje de regalo', () {
    final free = PassengerCoupon.ride(const {
      'code': 'A', 'discount_type': 'percent', 'value': 100,
      'max_discount': 10, 'service_type': 'moto', //
    }, 'BOB');
    expect(free.big, 'GRATIS');
    expect(free.small, 'hasta Bs 10');
    expect(free.where, 'Mototaxi con precio fijo');
    expect(free.endText(_now), 'No vence');
    final percent = PassengerCoupon.ride(const {
      'code': 'B', 'discount_type': 'percent', 'value': 30, 'max_discount': 10,
    }, 'BOB');
    expect(percent.big, '30 %');
    expect(percent.what, '30 % en tu viaje, hasta Bs 10');
  });

  test('el conductor sigue con su página y el pasajero ya no la usa', () {
    final home = File('lib/video_style_home.dart').readAsStringSync();
    expect(home, contains('BenefitsPage(driver: true'));
    expect(home, isNot(contains('const BenefitsPage())')));
    final shell = File('lib/connected_experience.dart').readAsStringSync();
    expect(shell, contains('onBenefits: _openBenefits'));
    expect(shell, contains('initialRideCoupon: coupon'));
  });
}
