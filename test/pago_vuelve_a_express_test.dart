import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final fn = File('supabase/functions/marketplace-payments/index.ts')
      .readAsStringSync();

  test('registrar el pago no depende de un usuario con sesión', () {
    final sql = File(
      'supabase/migrations/20261224080000_pago_mercado_pago_se_registra.sql',
    ).readAsStringSync();
    expect(sql, isNot(contains('public.marketplace_order_detail(')));
    expect(sql, contains("payment_status='paid'"));
  });

  test('Mercado Pago devuelve a Express', () {
    expect(fn, contains('body.back_urls'));
    expect(fn, contains("body.auto_return = 'approved'"));
    expect(fn, contains('https://expressviajes.online/pago/?o='));
    final page = File('web/pago/index.html').readAsStringSync();
    expect(page, contains('scheme=com.express.usuario1'));
  });

  test('antes de reabrir el cobro se verifica si ya está pagado', () {
    final create = fn.substring(
      fn.indexOf("action === 'order_create'"),
      fn.indexOf("action === 'order_verify'"),
    );
    expect(create.indexOf('checkOrderPayment(admin, order)'),
        lessThan(create.indexOf('reused:true')));
    final page =
        File('lib/express_delivery_v2_page.dart').readAsStringSync();
    expect(page, contains('AppLifecycleListener(onResume: _checkOnResume)'));
    expect(File('lib/market_mp_payment_page.dart').readAsStringSync(),
        contains("pay['approved'] == true"));
  });
}
