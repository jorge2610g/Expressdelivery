import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final sql = File('supabase/migrations/20261213100000_driver_onboarding_zone_registration_guard.sql').readAsStringSync();

  test('la función base exige el registro habilitado en zona y país', () {
    expect(sql, contains('create or replace function public.submit_driver_onboarding('));
    expect(sql, contains('v_zone.driver_registration_enabled = true'));
    expect(sql, contains('c.driver_registration_enabled = true'));
    expect(sql, contains("raise exception 'El registro de conductores no está habilitado en esta zona'"));
  });

  test('un conductor de la misma zona puede seguir editando su perfil', () {
    expect(sql, contains('where dp.id = v_uid and dp.zone_id = v_zone.id'));
  });

  test('la comprobación va antes de escribir el perfil', () {
    final guard = sql.indexOf("'El registro de conductores no está habilitado en esta zona'");
    final write = sql.indexOf('insert into public.driver_profiles(');
    expect(guard, greaterThan(0));
    expect(guard, lessThan(write));
  });
}
