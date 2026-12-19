import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('seguimiento del cliente: datos bancarios, comprobante y tiempo real', () {
    final src = File('lib/express_delivery_v2_page.dart').readAsStringSync();
    expect(src, contains('Subir foto del comprobante'));
    expect(src, contains("messageType: 'receipt'"));
    expect(src, contains('MarketplaceBankDetailsCard'));
    expect(src, contains("table: 'marketplace_order_live'"));
    expect(src, contains('Todavía no transfieras'));
  });

  test('panel del local: tarjeta por pasos y tiempo real', () {
    final src = File('lib/marketplace_merchant_page.dart').readAsStringSync();
    expect(src, contains('Paso 1 de 3'));
    expect(src, contains('Paso 2 de 3'));
    expect(src, contains('Paso 3 de 3'));
    expect(src, contains('Sí, recibí el pago'));
    expect(src, contains('No llegó · pedir otro comprobante'));
    expect(src, contains("column: 'merchant_id'"));
    expect(src, contains("column: 'order_id'"));
    // El comprobante ya no depende del interruptor de Pagos.
    expect(src, isNot(contains('_payOn && transferReview')));
  });
}
