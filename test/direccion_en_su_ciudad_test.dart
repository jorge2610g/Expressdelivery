import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('la ciudad de una dirección sale de su punto', () {
    final sql = File(
      'supabase/migrations/20261224050000_direccion_en_su_ciudad.sql',
    ).readAsStringSync();
    expect(sql, contains('saved_address_set_zone_v1'));
    expect(
      sql,
      contains('v_zone_id:=public.service_zone_id_for_point(p_lat,p_lng);'),
    );
    expect(sql, contains('fuera de nuestra zona de entrega'));
    expect(sql, contains('a2_marketplace_order_same_city'));
  });

  test('al volver a la app se revisa la ciudad del GPS sin cortar un viaje', () {
    final shell = File('lib/connected_experience.dart').readAsStringSync();
    expect(shell, contains('onResume: () => unawaited(_followGpsCity())'));
    final start = shell.indexOf('Future<void> _followGpsCity()');
    final body = shell.substring(start, shell.indexOf('void _reloadPassengerLanding'));
    for (final guard in [
      'passengerLandingIsManual',
      'passengerServiceBusy',
      'passengerFlowActive',
      'isCurrent != true',
    ]) {
      expect(body, contains(guard));
    }
  });
}
