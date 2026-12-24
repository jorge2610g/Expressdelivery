import 'dart:io';

import 'package:expressdelivery/express_delivery_v2_page.dart';
import 'package:flutter_test/flutter_test.dart';

String _read(String path) => File(path).readAsStringSync();

void main() {
  test('compra mínima: dice cuánto falta sobre los productos', () {
    expect(
      marketMinimumMissing(3000, 5000, 'CLP'),
      'Te faltan \$ 2.000 para la compra mínima',
    );
    expect(
      marketMinimumMissing(12.5, '20', 'BOB'),
      'Te faltan Bs 7.50 para la compra mínima',
    );
    expect(marketMinimumMissing(5000, 5000, 'CLP'), isNull);
    expect(marketMinimumMissing(10, 0, 'CLP'), isNull);
    expect(marketMinimumMissing(10, null, 'CLP'), isNull);
  });

  test('el cliente cancela solo antes de que el local acepte', () {
    Map<String, dynamic> order([Map<String, dynamic> extra = const {}]) => {
          'status': 'pending',
          'payment_status': 'pending',
          'accepted_at': null,
          ...extra,
        };
    expect(marketOrderCustomerCanCancel(order()), isTrue);
    expect(
      marketOrderCustomerCanCancel(order({'status': 'awaiting_merchant'})),
      isTrue,
    );
    for (final no in <Map<String, dynamic>>[
      {'accepted_at': '2026-12-26T10:00:00Z'},
      {'status': 'preparing'},
      {'status': 'awaiting_transfer'},
      {'status': 'cancelled'},
      {'payment_status': 'paid'},
      {'payment_status': 'under_review'},
      {'transfer_submitted_at': '2026-12-26T10:00:00Z'},
    ]) {
      expect(marketOrderCustomerCanCancel(order(no)), isFalse, reason: '$no');
    }
  });

  test('el servidor rechaza bajo el mínimo y cancela sin revivir ni perder pagos',
      () {
    final minimum = _read(
        'supabase/migrations/20261226020000_compra_minima_pedidos.sql');
    expect(minimum, contains('before insert on public.marketplace_orders'));
    expect(minimum, contains('new.subtotal'));
    expect(minimum, contains('La compra mínima en este local es %.'));

    final cancel = _read(
        'supabase/migrations/20261226030000_cliente_cancela_pedido.sql');
    expect(cancel, contains('marketplace_customer_cancel_order_v1'));
    expect(cancel, contains("cancelled_by = 'customer'"));
    expect(
      cancel,
      contains(
          'Este pedido ya está pagado. Escríbele al local para cancelarlo.'),
    );
    expect(cancel, contains('delete from public.marketplace_coupon_redemptions'));
    expect(cancel, contains('a9_marketplace_order_stays_cancelled'));
    expect(cancel, contains('marketplace_order_refunds'));
  });

  test('la app pide confirmación y muestra que la cancelaste', () {
    final page = _read('lib/express_delivery_v2_page.dart');
    expect(page, contains("'Cancelar pedido'"));
    expect(page, contains("'Cancelaste el pedido'"));
    expect(page, contains("order['cancelled_by'] == 'customer'"));
  });
}
