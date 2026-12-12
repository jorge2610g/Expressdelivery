import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final sql = File(
          'supabase/migrations/20261212060000_integrity_notify_only_on_admin_confirm.sql')
      .readAsStringSync();
  final applyBody = sql.substring(
      sql.indexOf('function public.driver_integrity_apply'),
      sql.indexOf('function public.admin_trip_integrity_review'));
  final reviewBody = sql.substring(sql.indexOf('function public.admin_trip_integrity_review'));

  test('apply solo actúa cuando el administrador confirmó', () {
    expect(applyBody, contains("if f.review_status is distinct from 'confirmed' then return null; end if;"));
    expect(applyBody, isNot(contains("severity is distinct from 'high'")));
  });

  test('apply conserva los textos de notificación', () {
    expect(applyBody, contains("'Aviso ' || v_number"));
    expect(applyBody, contains("'Cuenta suspendida por un día'"));
    expect(applyBody, contains("'Tu cuenta está en revisión'"));
  });

  test('review aplica solo al confirmar con action_taken nulo', () {
    expect(
        reviewBody,
        contains("if p_decision = 'confirmed' and f.action_taken is null then\n"
            '    perform public.driver_integrity_apply(f.trip_id);'));
    expect('driver_integrity_apply(f.trip_id)'.allMatches(reviewBody).length, 1);
    expect(reviewBody, contains("'action', (select action_taken"));
  });

  test('apply es interna y review no cambia permisos', () {
    expect(sql, contains('revoke all on function public.driver_integrity_apply(uuid) from public, anon, authenticated;'));
    expect(sql, isNot(contains('on function public.admin_trip_integrity_review')));
  });

  test('review confirma antes de aplicar y las marcas antiguas quedan sin sanción', () {
    expect(reviewBody.indexOf('set review_status = p_decision'),
        lessThan(reviewBody.indexOf('driver_integrity_apply(f.trip_id)')));
    expect(sql, contains("set action_taken = 'none'\n where action_taken is null;"));
  });
}
