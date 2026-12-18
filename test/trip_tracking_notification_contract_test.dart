import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Contratos de código fuente de la notificación fija de seguimiento del viaje.
/// El comportamiento real (FCM, Doze, canales) requiere QA en teléfono.
void main() {
  late String notifier;
  late String service;
  late String migration;
  late String edge;

  setUpAll(() {
    notifier = File(
      'android_overlay/kotlin/com/express/usuario1/TripTrackingNotifier.kt',
    ).readAsStringSync();
    service = File(
      'android_overlay/kotlin/com/express/usuario1/ExpressMessagingService.kt',
    ).readAsStringSync();
    migration = File(
      'supabase/migrations/20261218090000_passenger_trip_tracking_push.sql',
    ).readAsStringSync();
    edge = File('supabase/functions/express-push-dispatch/index.ts')
        .readAsStringSync();
  });

  test('el notificador es una sola notificación fija y silenciosa', () {
    expect(notifier, contains('setOngoing('));
    expect(notifier, contains('setOnlyAlertOnce('));
    expect(notifier, contains('"express_trip:"'));
    expect(notifier, contains('"express_trip_live"'));
    expect(notifier, contains('IMPORTANCE_LOW'));
    expect(notifier, contains('"express_urgent"'));
    expect(notifier, contains('setProgress('));
    expect(notifier, contains('setUsesChronometer(true)'));
    expect(notifier, contains('R.drawable.ic_stat_express'));
    expect(notifier, contains('FLAG_IMMUTABLE'));
  });

  test('el notificador no llama al servidor', () {
    expect(notifier, isNot(contains('HttpURLConnection')));
    expect(notifier, isNot(contains('supabase')));
    expect(notifier, isNot(contains('okhttp')));
  });

  test('las acciones abren Express con trip_action y trip_id', () {
    for (final action in ['contact', 'share', 'sos', 'coming', 'rate']) {
      expect(notifier, contains('"$action"'));
    }
    expect(notifier, contains('trip_action'));
  });

  test('ExpressMessagingService enruta trip_tracking aunque la app esté abierta', () {
    final route = service.indexOf('"trip_tracking"');
    expect(route, greaterThan(-1));
    expect(service, contains('TripTrackingNotifier.handle'));
    expect(route, lessThan(service.indexOf('isAppVisible()) return')));
  });

  test('la migración arma el aviso en servidor sin tocar notifications', () {
    expect(migration, contains('trip_tracking_push_state'));
    expect(migration, contains('enable row level security'));
    expect(migration, contains('trip_tracking_payload'));
    expect(migration, contains('send_trip_tracking_push'));
    expect(migration, contains("'trip_tracking'"));
    expect(migration, contains('x-express-push-secret'));
    expect(migration, contains('exception when others then'));
    expect(migration, contains('revoke all on function'));
    expect(migration, isNot(contains('insert into public.notifications')));
  });

  test('la edge function corta por app_build >= 203 y no manda a web', () {
    expect(edge, contains('tripTrackingMinBuild = 203'));
    expect(edge, contains('app_build'));
    expect(edge, contains('type === "trip_tracking"'));
    expect(edge, contains('ttl: "60s"'));
  });
}
