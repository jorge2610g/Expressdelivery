import 'package:expressdelivery/market_qr_payment_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('pedido QR pendiente va a la pantalla de pago; pagado, al seguimiento', () {
    final pending = {
      'payment_method': 'global_qr',
      'status': 'awaiting_payment',
      'payment_status': 'qr_pending',
    };
    expect(marketOrderNeedsQrPayment(pending), isTrue);
    expect(marketQrOutcome(pending), MarketQrOutcome.pending);

    final paid = {
      'payment_method': 'global_qr',
      'status': 'pending',
      'payment_status': 'paid',
    };
    expect(marketOrderNeedsQrPayment(paid), isFalse);
    expect(marketQrOutcome(paid), MarketQrOutcome.paid);

    expect(
      marketOrderNeedsQrPayment({
        'payment_method': 'cash',
        'status': 'pending',
        'payment_status': 'pending',
      }),
      isFalse,
    );
    expect(marketOrderNeedsQrPayment(null), isFalse);
    expect(marketQrOutcome({'payment_status': 'expired'}), MarketQrOutcome.expired);
    expect(marketQrOutcome({'payment_status': 'disabled'}), MarketQrOutcome.cancelled);
    expect(marketQrOutcome({'status': 'cancelled'}), MarketQrOutcome.cancelled);
  });

  test('cuenta regresiva mm:ss', () {
    final now = DateTime.utc(2026, 1, 1, 12);
    expect(marketQrTimeLeft(now.add(const Duration(seconds: 125)), now), '02:05');
    expect(marketQrTimeLeft(now.subtract(const Duration(seconds: 5)), now), '00:00');
    expect(marketQrTimeLeft(null, now), '—');
  });

  testWidgets('pantalla de vencido y de cancelado', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: MarketQrFailedPage(cancelled: false)),
    );
    expect(find.text('El QR venció'), findsWidgets);
    expect(find.textContaining('No se te cobró nada'), findsOneWidget);
    expect(find.text('Volver a intentar'), findsOneWidget);
    expect(find.text('Cambiar forma de pago'), findsOneWidget);

    await tester.pumpWidget(
      const MaterialApp(home: MarketQrFailedPage(cancelled: true)),
    );
    expect(find.text('Pago cancelado'), findsWidgets);
  });

  testWidgets('pago recibido abre el seguimiento a los 3 s o al tocar', (
    tester,
  ) async {
    var opened = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: MarketQrPaidPage(
          merchantName: 'Pizzería Sol',
          amountText: 'Bs 45',
          onContinue: (_) => opened++,
        ),
      ),
    );
    expect(find.text('¡Pago recibido!'), findsOneWidget);
    expect(
      find.textContaining('Tu pedido ya se envió a Pizzería Sol'),
      findsOneWidget,
    );
    expect(find.text('Pagado con QR Veripagos'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    expect(opened, 0);
    await tester.pump(const Duration(seconds: 2));
    expect(opened, 1);

    await tester.tap(find.text('Ver mi pedido'));
    await tester.pump();
    expect(opened, 1); // no se abre dos veces
  });

  test('texto de cancelado según lo que confirmó el servidor', () {
    expect(
      marketQrFailedMessage(unverified: false),
      contains('No se te cobró nada'),
    );
    final dudoso = marketQrFailedMessage(unverified: true);
    expect(dudoso, isNot(contains('No se te cobró nada')));
    expect(dudoso, contains('escríbenos por soporte'));
  });

  testWidgets('fallo sin verificar y fuera del checkout', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: MarketQrFailedPage(
          cancelled: true,
          unverified: true,
          fromCheckout: false,
        ),
      ),
    );
    expect(find.textContaining('escríbenos por soporte'), findsOneWidget);
    expect(find.textContaining('No se te cobró nada'), findsNothing);
    expect(find.text('Volver al Market'), findsOneWidget);
    expect(find.text('Volver a intentar'), findsNothing);
  });
}
