import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final sql = File('supabase/migrations/20261213090000_admin_driver_email_change.sql').readAsStringSync();

  test('funciones SECURITY DEFINER sin search_path abierto', () {
    expect(RegExp('security definer').allMatches(sql).length, 2);
    expect(RegExp(r"set search_path = ''").allMatches(sql).length, 2);
  });

  test('solo service_role puede ejecutarlas', () {
    for (final sig in ['admin_driver_email_change_check(uuid, text)', 'admin_driver_email_change_finalize(uuid, text, text, uuid, text)']) {
      expect(sql, contains('revoke all on function public.$sig from public, anon, authenticated;'));
      expect(sql, contains('grant execute on function public.$sig to service_role;'));
    }
    expect(sql, isNot(contains('to authenticated;')));
  });

  test('borra identidades externas del correo viejo y cierra sesiones', () {
    expect(sql, contains("i.provider <> 'email'"));
    expect(sql, contains("lower(i.identity_data ->> 'email') = lower(p_old_email)"));
    expect(sql, contains('delete from auth.sessions'));
    expect(sql, contains("'driver_email_change'"));
    expect(sql, contains("p_stage text default 'post'"));
    expect(sql, contains("'stage', p_stage"));
  });
}
