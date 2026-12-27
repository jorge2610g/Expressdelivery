import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final sql = File(
    'supabase/migrations/20261231110000_sesion_cerrada_deja_de_servir.sql',
  ).readAsStringSync();

  test('cada petición comprueba que la sesión siga abierta', () {
    expect(sql, contains("pgrst.db_pre_request = 'public.reject_closed_session_v1'"));
    expect(sql, contains("raise sqlstate 'PT401'"));
    expect(sql, contains("message = 'session_closed'"));
    expect(sql, contains('to anon, authenticated, service_role'));
  });

  test('un fallo al comprobar deja pasar y no tumba la API', () {
    expect(sql, contains('exception when others then\n    v_closed := false;'));
  });

  test('la app puede preguntar si su sesión sigue viva', () {
    expect(sql, contains('function public.session_alive_v1()'));
    expect(sql, contains('session_alive_v1() to authenticated'));
  });

  group('una cuenta, un teléfono', () {
    final one = File(
      'supabase/migrations/20270123000000_una_cuenta_un_telefono.sql',
    ).readAsStringSync();

    test('solo Producción, sin administradores, comercios ni asesores', () {
      expect(one, contains("is distinct from 'production'"));
      for (final table in [
        'admin_users',
        'marketplace_merchant_users',
        'sales_advisors',
      ]) {
        expect(one, contains('public.$table'));
      }
    });

    test('un fallo nunca impide entrar y el control sigue dejando pasar', () {
      expect(one, contains("raise warning 'one_device_per_account_v1"));
      expect(one, contains('exception when others then\n    v_closed := false;'));
    });
  });
}
