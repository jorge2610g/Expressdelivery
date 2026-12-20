import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('migración de tiempo real del local', () {
    final sql = File(
      'supabase/migrations/20261220010000_market_pedido_en_vivo_local.sql',
    ).readAsStringSync();
    expect(sql, contains('marketplace_is_merchant_member'));
    expect(sql, contains('security definer'));
    expect(sql, contains('create policy marketplace_order_live_read'));
    expect(sql, contains('public.marketplace_is_merchant_member(merchant_id)'));
    expect(sql, contains('on public.delivery_requests'));
    expect(sql, contains('zz_marketplace_order_live'));
  });

  test('la página del local recarga una vez más si llegó un evento en curso', () {
    final src = File('lib/marketplace_merchant_page.dart').readAsStringSync();
    expect(src, contains('_reloadPending'));
    expect(src, contains('_refreshPending'));
  });
}
