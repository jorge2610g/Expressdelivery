import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final sql = File('supabase/migrations/20261207090000_admin_driver_challenge_history.sql').readAsStringSync();

  test('solo lectura, solo para administradores centrales y del entorno correcto', () {
    expect(sql, contains('stable security definer'));
    expect(sql, contains('if auth.uid() is null or not public.is_admin()'));
    expect(sql, contains('public.admin_environment_allowed(p_channel)'));
    expect(sql, contains("in ('super_admin', 'zone_monitor')"));
    expect(sql, contains("'Zona administrativa no autorizada'"));
    expect(sql, contains('revoke all on function public.admin_driver_challenge_history_v1(uuid, text) from public, anon;'));
    expect(sql, contains('grant execute on function public.admin_driver_challenge_history_v1(uuid, text) to authenticated;'));
  });

  test('no escribe datos', () {
    final lower = sql.toLowerCase();
    expect(lower, isNot(contains('insert into')));
    expect(lower, isNot(contains('update public.')));
    expect(lower, isNot(contains('delete from')));
  });

  test('cuenta igual que el progreso: pagados, completados, desde la inscripción y sin envíos', () {
    expect(sql, contains("t.status = 'completed' and t.payment_status = 'paid'"));
    expect(sql, contains('greatest(cs.cs, e.enrolled_at)'));
    expect(sql, contains("r.service_mode <> 'parcel'"));
    expect(sql, contains('benefit_driver_challenge_awards'));
  });
}
