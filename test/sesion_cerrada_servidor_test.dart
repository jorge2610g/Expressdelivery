import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final sql = File(
    'supabase/migrations/20261231110000_sesion_cerrada_deja_de_servir.sql',
  ).readAsStringSync();
  final zego =
      File('supabase/functions/zego-call/index.ts').readAsStringSync();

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

  test('zego-call avisa sesión cerrada, pero no por una caída del servicio', () {
    expect(zego, contains("code: 'session_closed'"));
    expect(zego, contains('error.status >= 500'));
  });
}
