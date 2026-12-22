import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Cada cuenta paga el plan con la billetera de su entorno.
void main() {
  final page = File('lib/driver_subscription_page.dart').readAsStringSync();
  final sql = File('supabase/migrations/'
          '20261223110000_plan_con_billetera_de_prueba.sql')
      .readAsStringSync();

  test('la app consulta la billetera del entorno de la cuenta', () {
    expect(page, contains("{'p_channel': ExpressRuntimeChannel.name}"));
    expect(page, isNot(contains("'p_channel': 'production'")));
  });

  test('el servidor decide el entorno y no toca la billetera de otro', () {
    expect(sql,
        contains('v_channel := public.admin_user_runtime_environment(v_uid);'));
    expect(sql, contains('and channel = v_channel'));
    expect(sql, contains("if v_channel = 'production' then"));
    expect(sql, isNot(contains("'channel', 'production'")));
  });
}
