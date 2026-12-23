import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Los avisos de la app de restaurantes van por su propio camino.
void main() {
  final sql = File('supabase/migrations/20261224150000_avisos_app_restaurante.sql').readAsStringSync();
  final edge = File('supabase/functions/merchant-push/index.ts').readAsStringSync();

  test('no toca los avisos de viajes ni los de pasajeros', () {
    expect(sql, isNot(contains('function public.dispatch_push_notification')));
    expect(sql, isNot(contains('on public.notifications')));
    expect(edge, isNot(contains('native_push_tokens')));
  });

  test('solo a cuentas del local, de su entorno y con la sesión abierta', () {
    expect(sql, contains('b.environment = p_channel'));
    expect(sql, contains('u.active and u.merchant_id = p_merchant_id'));
    expect(sql, contains('join auth.sessions s'));
    expect(sql, contains('enable row level security'));
  });

  test('un fallo de los avisos nunca frena un pedido', () {
    expect('exception when others then'.allMatches(sql).length, 3);
  });

  test('suena lo mismo que en el portal', () {
    final dart = File('lib/restaurant_order_alarm.dart').readAsStringSync();
    for (final status in ['awaiting_merchant', 'pending', 'confirmed', 'preparing', 'ready', 'searching_driver', 'driver_assigned']) {
      expect(sql, contains("'$status'"));
      expect(dart, contains("'$status'"));
    }
  });

  test('la función exige el secreto de la base', () {
    expect(edge, contains('timingSafeEqual(supplied, config.webhook_secret)'));
  });
}
