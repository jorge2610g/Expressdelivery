import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Los avisos de la app del panel no se cruzan con los de pasajeros, conductores ni locales.
void main() {
  final sql = File('supabase/migrations/20261225100000_avisos_app_admin.sql').readAsStringSync();
  final edge = File('supabase/functions/merchant-push/index.ts').readAsStringSync();

  test('no toca los avisos existentes', () {
    expect(sql, isNot(contains('dispatch_push_notification')));
    expect(sql, isNot(contains('on public.notifications')));
    expect(sql, isNot(contains('merchant_push_tokens')));
  });

  test('solo administradores activos, con su entorno, su zona y la sesión abierta', () {
    expect(sql, contains('a.user_id = t.user_id and a.active'));
    expect(sql, contains("when p_channel = 'preview' then a.allow_preview else a.allow_production"));
    expect(sql, contains('a.zone_id = p_zone_id and p_perm = any(a.allowed_permissions)'));
    expect(sql, contains('join auth.sessions s'));
    expect(sql, contains("admin_access_context() ->> 'allowed'"));
  });

  test('un fallo de los avisos nunca frena la operación', () {
    expect('exception when others then'.allMatches(sql).length, 3);
  });

  test('cada app usa su propio registro de teléfonos', () {
    expect(edge, contains('id: "com.expressdelivery.restaurante", tokens: "merchant_push_tokens"'));
    expect(edge, contains('id: "com.expressdelivery.admin", tokens: "admin_push_tokens"'));
    expect(edge, contains('name === "admin" ? APPS.admin : APPS.restaurante'));
  });
}
