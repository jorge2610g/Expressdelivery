import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Mercado Pago solo pasa con la cuenta propia del local', () {
    final sql = File(
      'supabase/migrations/20261224030000_mercado_pago_del_local_permitido.sql',
    ).readAsStringSync();
    expect(sql, contains('marketplace_merchant_payments_switch_on('));
    expect(sql, contains('marketplace_merchant_mp_connected(new.merchant_id)'));
    expect(sql, contains('reservado para suscripciones y recargas'));
  });
}
