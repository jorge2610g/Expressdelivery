import 'package:expressdelivery/express_delivery_v2_page.dart';
import 'package:expressdelivery/marketplace_merchant_page.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Los valores que admite la base en `marketplace_orders.payment_status`.
  const states = [
    'pending', 'qr_pending', 'awaiting_merchant', 'awaiting_receipt', 'under_review',
    'paid', 'rejected', 'refunded', 'cancelled', 'expired', 'disabled',
  ];

  test('ningún estado del pago llega en inglés', () {
    for (final state in states) {
      final raw = state.replaceAll('_', ' ');
      expect(marketplacePaymentStatusLabel(state), isNot(raw), reason: 'local: $state');
      expect(deliveryPaymentStatusLabel(state), isNot(raw), reason: 'cliente: $state');
    }
    expect(marketplacePaymentStatusLabel('awaiting_merchant'), 'Por aceptar');
  });
}
