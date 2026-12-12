import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final migration = File(
    'supabase/migrations/20261212050000_finish_trip_never_blocked_by_online_guards.sql',
  ).readAsStringSync();
  final home = File('lib/video_style_home.dart').readAsStringSync();

  const functions = [
    'enforce_driver_subscription_online',
    'enforce_driver_active_coverage_on_online',
    'guard_driver_online_adjustment_debt',
    'driver_expiration_online_guard',
    'guard_driver_online_requires_driver_mode',
  ];

  String body(String name) {
    final start = migration.indexOf(
      'create or replace function public.$name()',
    );
    expect(start, greaterThanOrEqualTo(0), reason: name);
    final end = migration.indexOf(r'$function$;', start);
    return migration.substring(start, end);
  }

  test('las 5 funciones existen y degradan busy a offline', () {
    for (final f in functions) {
      final b = body(f);
      expect(b, contains("'busy'"), reason: f);
      expect(
        b,
        contains(RegExp(r"new\.online_status\s*:=\s*'offline'")),
        reason: f,
      );
    }
    expect(
      RegExp('create or replace function').allMatches(migration).length,
      5,
    );
  });

  test('offline->online sigue bloqueando', () {
    expect(
      migration,
      contains("raise exception 'Tu suscripción no está activa'"),
    );
    expect(
      migration,
      contains("raise exception 'Activa el GPS antes de conectarte'"),
    );
    expect(migration, contains('Paga desde Pagos y billetera'));
    expect(migration, contains('Tienes un documento vencido'));
    expect(
      body('guard_driver_online_requires_driver_mode'),
      contains("tg_op = 'UPDATE'"),
    );
    expect(
      body('guard_driver_online_requires_driver_mode'),
      contains('No puedes ponerte en línea mientras tienes un servicio activo'),
    );
  });

  test('la app avisa de la suscripción tras completar el viaje', () {
    final i = home.indexOf("advanceTrip(trip['id'].toString(), 'completed')");
    expect(i, greaterThanOrEqualTo(0));
    final tail = home.substring(i, i + 3500);
    expect(tail, contains('_noticeSubscriptionAfterTrip'));
    expect(home, contains('driverSubscriptionAllowsDispatch()'));
    expect(home, contains('await _showSubscriptionExpiredDialog();'));
  });
}
