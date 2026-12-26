import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final sql = File('supabase/migrations/20270101000000_liberar_correo_de_cuenta_vacia.sql').readAsStringSync();

  test('funciones SECURITY DEFINER sin search_path abierto', () {
    expect(RegExp(r'^security definer$', multiLine: true).allMatches(sql).length, 2);
    expect(RegExp(r"^set search_path = ''$", multiLine: true).allMatches(sql).length, 2);
  });

  test('solo service_role puede ejecutarlas', () {
    for (final sig in ['admin_email_holder_status(uuid, text)', 'admin_release_empty_account(uuid, text, uuid)']) {
      expect(sql, contains('revoke all on function public.$sig from public, anon, authenticated;'));
      expect(sql, contains('grant execute on function public.$sig to service_role;'));
    }
    expect(sql, isNot(contains('to authenticated;')));
  });

  test('revisa las claves foráneas y solo perdona las tablas inofensivas', () {
    expect(sql, contains('pg_catalog.pg_constraint'));
    expect(sql, contains("c.contype = 'f'"));
    final list = RegExp(r'r\.name in \(([^)]*)\)\s*or \(r\.name').firstMatch(sql)!.group(1)!;
    expect(RegExp("'([a-z_]+)'").allMatches(list).map((m) => m.group(1)).toSet(), {
      'account_runtime_bindings', 'notifications', 'native_push_tokens', 'push_subscriptions',
      'app_error_logs', 'user_call_preferences', 'announcement_reads', 'driver_trip_view_presence',
      'map_provider_usage_report_guard', 'express_ad_events', 'audit_test_group_members',
      'whatsapp_verification_codes', 'whatsapp_verification_events',
    });
    expect(sql, contains("'other_phone'"));
    expect(sql, contains('balance is distinct from 0'));
    expect(sql, contains("('wallet_transactions', 'user_id')"));
  });

  test('bloquea, vuelve a revisar y solo entonces borra y audita', () {
    final release = sql.substring(sql.indexOf('create or replace function public.admin_release_empty_account'));
    final lock = release.indexOf('for update');
    final recheck = release.indexOf('v_status := public.admin_email_holder_status');
    final delete = release.indexOf('delete from auth.users');
    expect(lock, greaterThan(0));
    expect(recheck, greaterThan(lock));
    expect(delete, greaterThan(recheck));
    expect(release, contains('raise exception'));
    expect(release.indexOf("'empty_account_released'"), greaterThan(delete));
  });
}
