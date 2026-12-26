import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final sql = File(
    'supabase/migrations/20261231180000_ofertado_y_precio_fijo.sql',
  ).readAsStringSync();

  String body(String name) {
    final start = sql.indexOf('function public.$name(');
    expect(start, greaterThanOrEqualTo(0), reason: name);
    return sql.substring(start, sql.indexOf(r'$function$;', start));
  }

  test('encendido en Prueba, apagado en Producción', () {
    expect(sql, contains("('preview', true), ('production', false)"));
    expect(
      sql,
      contains("'stream_calls_enabled',\n    'driver_work_modes_enabled'"),
    );
  });

  test('las tablas quedan cerradas y lo interno no se llama desde la app', () {
    for (final table in [
      'driver_work_settings',
      'driver_work_modes',
      'driver_trip_commissions',
    ]) {
      expect(
        sql,
        contains('alter table public.$table enable row level security'),
      );
    }
    final internal = sql.substring(
      sql.indexOf(r'do $acl$'),
      sql.indexOf("' from public, anon, authenticated'"),
    );
    for (final fn in [
      'driver_ride_money_v1',
      'driver_ride_block_v1',
      'driver_commission_reserve_v1',
      'settle_trip_commission_for_payment',
      'driver_work_people_v1',
    ]) {
      expect(internal, contains(fn));
    }
  });

  test('una sola decisión para repartir, ofertar y conectarse', () {
    for (final fn in [
      'ride_dispatch_candidates',
      'queued_dispatch_candidates_v1',
      'available_ride_requests_for_driver',
      'notify_ride_offer',
      'expire_driver_subscriptions_offline_v1',
      'admin_drivers_board_v1',
    ]) {
      expect(sql, contains("patch_fn('$fn("));
    }
    expect(
      body('enforce_driver_subscription_offer'),
      contains('driver_ride_block_v1'),
    );
    expect(
      body('enforce_driver_subscription_online'),
      contains('driver_work_block_v1'),
    );
    final block = body('driver_ride_block_v1');
    expect(
      block.indexOf('driver_work_modes_on_v1'),
      lessThan(block.indexOf('from public.driver_work_modes')),
      reason: 'apagado se decide antes de mirar la elección',
    );
  });

  test('la comisión sale del valor completo y se cobra una sola vez', () {
    final money = body('driver_ride_money_v1');
    expect(money, contains('v_value := v_fare + v_coupon'));
    expect(money, contains('v_value * s.percent / 100'));
    expect(sql, contains('wallet_transactions_trip_commission_once'));
    final settle = body('settle_trip_commission_for_payment');
    expect(settle, contains("x.status = 'reserved'"));
    expect(settle, contains("'commission:trip:'"));
    expect(settle, contains('exception when others'));
    // Se ejecuta después de acreditar el cupón (orden alfabético).
    expect(
      'settle_trip_commission_for_payment'.compareTo(
        'settle_trip_benefits_for_payment',
      ),
      greaterThan(0),
    );
  });

  test('el dinero comprometido no se retira ni se gasta', () {
    expect(sql, contains("patch_fn('mixed_wallet_held_total_v1("));
    expect(
      sql,
      contains("patch_fn('pay_driver_subscription_with_country_wallet("),
    );
    expect(body('driver_commission_reserve_v1'), contains('for update'));
  });

  test('los ajustes tienen límites y solo los cambia el central', () {
    final save = body('admin_driver_work_save_v1');
    expect(save, contains('v_percent > 30'));
    expect(save, contains('admin_driver_work_guard_v1'));
    expect(save, contains('admin_log_action'));
  });
}
