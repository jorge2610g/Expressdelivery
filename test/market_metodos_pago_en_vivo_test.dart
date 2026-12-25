import 'dart:io';

import 'package:expressdelivery/market_payment_methods.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('el método apagado se cambia por el primero activo', () {
    final sinEfectivo = {
      'cash_enabled': false,
      'transfer_enabled': true,
      'mercado_pago_enabled': true,
    };
    expect(marketPaymentMethodFor(sinEfectivo, 'cash'), 'transfer');
    expect(marketPaymentMethodFor(sinEfectivo, 'mercado_pago'), 'mercado_pago');
    expect(
      marketPaymentMethodFor({
        'cash_enabled': false,
        'transfer_enabled': false,
        'mercado_pago_enabled': true,
      }, 'transfer'),
      'mercado_pago',
    );
  });

  test('sin métodos activos o sin cotización no queda ninguno', () {
    expect(
      marketPaymentMethodFor({
        'cash_enabled': false,
        'transfer_enabled': false,
      }, 'cash'),
      '',
    );
    expect(marketPaymentMethodsOf(null), isEmpty);
    expect(marketPaymentMethodsOf(const {}), isEmpty);
    expect(marketPaymentMethodFor(null, 'cash'), '');
  });

  test('la pantalla de pago escucha los cambios del local', () {
    final page = File('lib/express_delivery_v2_page.dart').readAsStringSync();
    expect(page, contains('MarketMerchantLive.changes.listen'));
    expect(page, contains('AppLifecycleListener(onResume: _requoteLive)'));
    final sql = File(
      'supabase/migrations/20261224040000_metodos_pago_en_vivo.sql',
    ).readAsStringSync();
    for (final table in [
      'marketplace_merchant_payment_settings',
      'marketplace_merchant_mp_credentials',
      'marketplace_zone_settings',
      'feature_switch_scopes',
    ]) {
      expect(sql, contains('on public.$table'));
    }
  });
}
