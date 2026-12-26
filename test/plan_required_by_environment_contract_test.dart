import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Propietario, 2026-12-26: en Iquique el plan es obligatorio solo en Prueba.
void main() {
  test('el plan obligatorio de Prueba no cambia el de Producción', () {
    final sql = File(
      'supabase/migrations/20261231230000_plan_obligatorio_por_entorno.sql',
    ).readAsStringSync();
    expect(sql, contains("admin_user_runtime_environment(p_driver) = 'preview'"));
    expect(sql, contains('else f.enforce_access end'));
    expect(sql, contains('set enforce_access_preview = true'));
    expect(sql, isNot(contains('set enforce_access =')));
    expect(sql, contains("b.environment = 'preview'"));
  });
}
