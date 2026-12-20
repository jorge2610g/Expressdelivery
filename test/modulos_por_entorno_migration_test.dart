import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final sql = File('supabase/migrations/20261220060000_modulos_por_entorno.sql')
      .readAsStringSync();

  test('los disparadores de sincronización se quitan antes del demo', () {
    final drop = sql.indexOf('drop trigger if exists sync_shared_environment_visibility');
    final dropAvail =
        sql.indexOf('drop trigger if exists sync_shared_environment_availability');
    final demo = sql.indexOf("'Supermercado Express DEMO',");
    expect(drop, greaterThan(-1));
    expect(dropAvail, greaterThan(-1));
    expect(demo, greaterThan(drop));
    expect(demo, greaterThan(dropAvail));
    expect(sql.contains('create trigger sync_shared_environment'), isFalse);
  });

  test('el supermercado demo es solo de Prueba', () {
    expect(sql, contains('true, false, 4.8'));
    expect(sql, contains("'markets', 'Supermercado Express DEMO'"));
    expect(sql, contains("v_zone, 'preview', 'markets', 'active'"));
    expect(sql, contains("'SIN DINERO REAL'"));
  });

  test('delimitadores de funciones y bloques pares', () {
    expect(r'$mig$'.allMatches(sql).length % 2, 0);
    expect(r'$$'.allMatches(sql.replaceAll(r'$mig$', '')).length % 2, 0);
    expect(RegExp(r'\$function\$').allMatches(sql).length % 2, 0);
    expect(sql.contains(RegExp(r'^\s*(begin|commit);', multiLine: true)), isFalse);
  });

  test('RPC del panel y contexto del pasajero', () {
    expect(sql, contains('admin_zone_market_modules_v1'));
    expect(sql, contains('admin_set_zone_market_module_v1'));
    expect(sql, contains("''market_modules''"));
    expect(sql, contains('case when v_preview then m.preview_visible'));
  });
}
