import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:expressdelivery/marketplace_merchant_settlements.dart';

void main() {
  final cut = {
    'id': 'c1', 'week_start': '2026-12-14', 'week_end': '2026-12-21',
    'status': 'pending', 'amount': 8000, 'currency_code': 'CLP', 'orders': 7,
  };
  Future<void> open(WidgetTester tester, Map<String, dynamic>? account) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: MarketplaceMerchantSettlementsPage(
        merchantId: 'm', merchantName: 'Pizza Tattu',
        debugCuts: [cut], debugAccount: account),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('el local ve la cuenta y no envía sin comprobante', (tester) async {
    await open(tester, {
      'bank_name': 'Banco de prueba', 'account_type': 'Cuenta corriente',
      'account_number': '000123456', 'holder_name': 'Express',
    });
    expect(find.text('000123456'), findsOneWidget);
    expect(find.text('RUT / CI / NIT'), findsNothing);
    final pay = find.text('Pagar y subir comprobante');
    await tester.ensureVisible(pay);
    await tester.pumpAndSettle();
    await tester.tap(pay);
    await tester.pumpAndSettle();
    expect(find.text('1. Transfiere a esta cuenta'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, 'TRX-1234');
    await tester.pump();
    final send = tester.widget<FilledButton>(find.ancestor(
        of: find.text('Enviar aviso'), matching: find.byType(FilledButton)));
    expect(send.onPressed, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('sin cuenta publicada se avisa antes de transferir', (tester) async {
    await open(tester, null);
    expect(find.textContaining('todavía no publicó su cuenta'), findsOneWidget);
  });

  testWidgets('en Bolivia el local sube su QR y ve lo que recibe', (tester) async {
    tester.view.physicalSize = const Size(360, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(
      home: MarketplaceMerchantSettlementsPage(
        merchantId: 'm', merchantName: 'Antojos', debugCuts: [],
        debugPayouts: {
          'mode': 'express_pays', 'currency': 'BOB', 'can_edit': true, 'qr': {},
          'open': [
            {'collected': 40, 'commission': 5, 'carried_in': 0, 'amount': 35, 'orders': 2}
          ],
          'payouts': [
            {
              'id': 'p', 'week_start': '2026-12-14', 'week_end': '2026-12-20',
              'collected': 90, 'commission': 20, 'carried_in': -15, 'amount': 55,
              'status': 'pending', 'orders': [{'id': 'a'}],
            },
          ],
        }),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Subir mi QR'), findsOneWidget);
    expect(find.text('Saldo de la semana anterior'), findsOneWidget);
    expect(find.text('Pagar y subir comprobante'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
