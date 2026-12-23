import 'dart:io';

import 'package:expressdelivery/zone_services_live.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  ZoneServicesMove move(String? viewing, List<String> after, [bool busy = false]) =>
      zoneServicesMove(
        viewing: viewing,
        after: after,
        serviceInProgress: busy,
      );

  test('si se apaga lo que se está viendo, vuelve al inicio', () {
    expect(move('restaurants', ['ride']), ZoneServicesMove.leave);
    expect(move('markets', ['restaurants']), ZoneServicesMove.leave);
    expect(move('ride', ['restaurants']), ZoneServicesMove.leave);
    expect(move('delivery', const []), ZoneServicesMove.leave);
  });

  test('si se apaga otro servicio, no lo mueve', () {
    expect(move('restaurants', ['restaurants']), ZoneServicesMove.stay);
    expect(move('ride', ['ride']), ZoneServicesMove.stay);
    expect(move(null, ['restaurants']), ZoneServicesMove.stay);
  });

  test('un viaje en curso nunca se corta', () {
    expect(move('ride', ['restaurants'], true), ZoneServicesMove.keepService);
    expect(move(null, const [], true), ZoneServicesMove.keepService);
    // Mirando Restaurante con un viaje en curso: el viaje sigue detrás.
    expect(move('restaurants', ['ride'], true), ZoneServicesMove.leave);
  });

  test('pasajero y conductor escuchan el mismo aviso', () {
    final home = File('lib/video_style_home.dart').readAsStringSync();
    expect(home, contains("table: 'zone_services_live'"));
    expect(home, contains('ZoneServicesLive.changes'));
    expect(home, isNot(contains("table: 'zone_service_catalog_base'")));
    final shell = File('lib/connected_experience.dart').readAsStringSync();
    expect(shell, contains('ZoneServicesLive.changes.listen'));
  });

  test('el servidor avisa y frena lo apagado sin tocar lo que está en curso', () {
    final sql = File(
      'supabase/migrations/20261224060000_servicios_en_vivo.sql',
    ).readAsStringSync();
    expect(sql, contains('add table public.zone_services_live'));
    expect(sql, contains('before insert on public.ride_requests'));
    expect(sql, contains('before insert on public.marketplace_orders'));
    expect(sql, contains('coalesce(new.merchant_courier,false)'));
  });
}
