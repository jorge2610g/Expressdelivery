import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final sql = File('supabase/migrations/20261207130000_admin_driver_challenge_history_merge_cycles.sql')
      .readAsStringSync();

  test('sigue siendo solo lectura, solo para administradores centrales y del entorno correcto', () {
    expect(sql, contains('stable security definer'));
    expect(sql, contains('if auth.uid() is null or not public.is_admin()'));
    expect(sql, contains('public.admin_environment_allowed(p_channel)'));
    expect(sql, contains("in ('super_admin', 'zone_monitor')"));
    expect(sql, contains('revoke all on function public.admin_driver_challenge_history_v1(uuid, text) from public, anon;'));
    expect(sql, contains('grant execute on function public.admin_driver_challenge_history_v1(uuid, text) to authenticated;'));
    final lower = sql.toLowerCase();
    expect(lower, isNot(contains('insert into')));
    expect(lower, isNot(contains('update public.')));
    expect(lower, isNot(contains('delete from')));
  });

  test('junta las inscripciones de una misma semana y cuenta desde la primera', () {
    expect(sql, contains('admin_challenge_period_key_v1'));
    expect(sql, contains('min(en.enrolled_at)'));
    expect(sql, contains('greatest(g.gs, e.enrolled_at)'));
    expect(sql, contains("interval '1 day'"));
  });

  test('cuenta igual que el progreso: pagados, completados y sin envíos', () {
    expect(sql, contains("t.status = 'completed' and t.payment_status = 'paid'"));
    expect(sql, contains("r.service_mode <> 'parcel'"));
  });
}
