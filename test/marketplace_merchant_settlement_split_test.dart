import 'dart:io';

import 'package:expressdelivery/marketplace_settlement_cards.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final sql = File(
          'supabase/migrations/20261216160000_marketplace_merchant_settlement_split.sql')
      .readAsStringSync();

  test('cuenta de ejemplo: productos 10.000, envío 2.500, servicio 500, 10 %', () {
    const s = MarketplaceSettlementSplit(
      products: 10000,
      deliveryFee: 2500,
      serviceFee: 500,
      commissionPercent: 10,
    );
    expect(s.total, 13000);
    expect(s.driverCollects, 13000);
    expect(s.driverPaysMerchant, 10500);
    expect(s.commission, 1000);
    expect(s.merchantOwesExpress, 1500);
    expect(s.merchantPaysDriver, 2500);
  });

  test('comisión 0 y propina: el repartidor se queda envío + propina', () {
    const s = MarketplaceSettlementSplit(
      products: 10000,
      deliveryFee: 2500,
      tip: 500,
      commissionPercent: 0,
    );
    expect(s.driverTake, 3000);
    expect(s.driverPaysMerchant, 10000);
    expect(s.merchantOwesExpress, 0);
  });

  test('sin interruptor nuevo: reutiliza el de pagos del local', () {
    expect(sql, isNot(contains('feature_switch_scoped_keys_v1')));
    expect(sql, isNot(contains('feature_switch_scopes')));
    expect(sql, contains('marketplace_merchant_payments_switch_on'));
  });

  test('tabla de comisión: default 10, rango 0..100, RLS y sin acceso directo', () {
    expect(sql, contains('marketplace_merchant_commission_settings'));
    expect(sql, contains('commission_percent numeric(5,2) not null default 10'));
    expect(sql, contains('check (commission_percent between 0 and 100)'));
    expect(
        sql,
        contains(
            'alter table public.marketplace_merchant_commission_settings enable row level security'));
    expect(sql, contains('from anon, authenticated;'));
  });

  test('columnas nuevas nulas e idempotentes', () {
    expect(sql,
        contains('add column if not exists express_commission_percent numeric(5,2)'));
    expect(sql,
        contains('add column if not exists express_commission_amount numeric(12,2)'));
  });

  test('triggers con nombre posterior a los de Mercado Pago', () {
    expect('marketplace_orders_settlement_split'
            .compareTo('marketplace_orders_prepare_merchant_mp') >
        0, isTrue);
    expect('marketplace_order_financials_settlement_split'
            .compareTo('marketplace_order_financials_merchant_mp') >
        0, isTrue);
    expect(sql, contains('create trigger marketplace_orders_settlement_split'));
    expect(sql,
        contains('create trigger marketplace_order_financials_settlement_split'));
    expect(sql, contains('create trigger trg_marketplace_settlement_details'));
    expect(sql, contains('if new.marketplace_order_id is null then'));
  });

  test('corte semanal incluye efectivo solo con la regla nueva y es idempotente', () {
    expect(sql, contains("o.collector=''driver'' and o.express_commission_percent is not null"));
    expect(sql, contains('ya aplicado'));
    expect(sql, contains('raise exception'));
  });

  test('RPC: revoke a anon y grant a authenticated', () {
    for (final f in [
      'marketplace_driver_settlement_check(uuid, text, boolean)',
      'marketplace_order_settlement_view(uuid)',
      'admin_marketplace_merchant_commission_get(uuid)',
      'admin_marketplace_merchant_commission_set(uuid, numeric)',
    ]) {
      expect(sql, contains('revoke all on function public.$f from public, anon;'),
          reason: f);
      expect(sql, contains('grant execute on function public.$f to authenticated;'),
          reason: f);
    }
    expect(sql, contains('public.admin_log_action('));
    expect(sql, contains("public.admin_access_context() ->> 'zone_id'"));
  });

  test('toda función security definer fija search_path', () {
    final defs = RegExp(r'security definer\s*\nset search_path to').allMatches(sql).length;
    expect(defs, greaterThanOrEqualTo(8));
  });
}
