import 'dart:io';

import 'package:expressdelivery/market_mp_payment_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Map<String, dynamic> order;
  late bool approved;
  late int opened, closed, done;

  Widget app({Map<String, dynamic>? pay, bool opens = true}) => MaterialApp(
    home: MarketMpPaymentPage(
      createPayment: () async =>
          pay ?? {'approved': false, 'checkout_url': 'https://mp.test/pagar'},
      verify: () async => {'approved': approved},
      readOrder: () async => {
        'order': order,
        'merchant': {'name': 'Pizza Tattu'},
      },
      onDone: (_) => done++,
      openTab: (_) async {
        opened++;
        return opens;
      },
      closeTab: () async => closed++,
    ),
  );

  setUp(() {
    order = {
      'payment_status': 'pending',
      'status': 'awaiting_payment',
      'total_amount': 1000,
      'currency_code': 'CLP',
    };
    approved = false;
    opened = closed = done = 0;
  });

  testWidgets('el webhook confirma: cierra la ventana y muestra pago recibido', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    await tester.pump();
    expect(opened, 1);
    await tester.pump(const Duration(seconds: 3));
    await tester.pump();
    expect(find.text('CLP 1.000'), findsOneWidget);
    expect(find.text('¡Pago recibido!'), findsNothing);

    order['payment_status'] = 'paid';
    await tester.pump(const Duration(seconds: 3));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(closed, 1);
    expect(find.text('¡Pago recibido!'), findsOneWidget);
    expect(find.text('Pagado con Mercado Pago'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    expect(done, 1);
  });

  testWidgets('sin webhook, la consulta también lo confirma', (tester) async {
    approved = true;
    await tester.pumpWidget(app());
    await tester.pump(const Duration(seconds: 6));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('¡Pago recibido!'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('con la ventana encima, el aviso espera a volver', (tester) async {
    await tester.pumpWidget(app());
    await tester.pump();
    for (final s in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
    order['payment_status'] = 'paid';
    await tester.pump(const Duration(seconds: 3));
    await tester.pump();
    expect(closed, 1);
    expect(done, 0);
    for (final s in [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('¡Pago recibido!'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('si el cliente vuelve atrás y ya pagó, sale como pagado', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    await tester.pump();
    for (final s in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
    approved = true;
    for (final s in [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('¡Pago recibido!'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('ya pagado: no vuelve a abrir el cobro', (tester) async {
    await tester.pumpWidget(app(pay: {'approved': true, 'checkout_url': null}));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(opened, 0);
    expect(find.text('¡Pago recibido!'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('si no abre lo dice, y se puede ir al pedido', (tester) async {
    await tester.pumpWidget(app(opens: false));
    await tester.pump();
    await tester.pump();
    expect(find.textContaining('No pudimos abrir'), findsOneWidget);
    await tester.tap(find.text('Ver mi pedido'));
    expect(done, 1);
    expect(find.text('¡Pago recibido!'), findsNothing);
  });

  test('Android declara la ventana del pago', () {
    final py =
        File('.github/scripts/apply_floating_overlay.py').readAsStringSync();
    expect(py, contains('.PaymentTabActivity'));
    expect(py, contains('Theme.Translucent.NoTitleBar'));
    final plugin = File(
      'android_overlay/kotlin/com/express/usuario1/FloatingOfferPlugin.kt',
    ).readAsStringSync();
    expect(plugin, contains('"openPaymentTab"'));
    expect(plugin, contains('"closePaymentTab"'));
  });
}
