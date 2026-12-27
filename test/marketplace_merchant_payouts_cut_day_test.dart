import 'package:expressdelivery/marketplace_merchant_payouts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> pump(WidgetTester tester, Map<String, dynamic> schedule) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: MarketplaceMerchantPayouts(
            merchantId: 'local-de-prueba',
            data: {
              'currency': 'BOB',
              'payouts': const [],
              'open': const [
                {'collected': 100, 'commission': 10, 'amount': 90}
              ],
              ...schedule,
            },
            onChanged: () {},
          ),
        ),
      ),
    ));
  }

  testWidgets('el día del corte sale de los datos', (tester) async {
    await pump(tester, {
      'schedule': {'weekday': 3, 'next_cut': '2030-01-02'}
    });
    expect(find.text('El corte se cierra cada miércoles.'), findsOneWidget);
    expect(find.text('Se cierra el miércoles.'), findsOneWidget);
    expect(find.textContaining('Aparecen el miércoles'), findsOneWidget);
    expect(find.textContaining('lunes'), findsNothing);
  });

  testWidgets('sin día en los datos es lunes', (tester) async {
    await pump(tester, const {});
    expect(find.text('El corte se cierra cada lunes.'), findsOneWidget);
    expect(find.text('Se cierra el lunes.'), findsOneWidget);
    expect(find.textContaining('Aparecen el lunes'), findsOneWidget);
  });
}
