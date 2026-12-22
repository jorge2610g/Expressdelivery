import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final ads = File('lib/passenger_ads.dart').readAsStringSync();
  final connected = File('lib/connected_experience.dart').readAsStringSync();
  final driverHome = File('lib/video_style_home.dart').readAsStringSync();
  final migration = File(
    'supabase/migrations/20261212030000_fullscreen_service_banners.sql',
  ).readAsStringSync();

  test('el banner de pantalla completa se cierra solo tras el último', () {
    expect(ads, contains('Después del último banner el anuncio se oculta solo.'));
    expect(ads, contains('_index >= _ads.length - 1'));
    expect(ads, contains('secs.clamp(3, 60)'));
  });

  test('cada servicio del pasajero tiene su propio banner al entrar', () {
    expect(connected, contains("'ride' => 'popup_ride'"));
    expect(connected, contains("'delivery' => 'popup_parcel'"));
    expect(connected, contains("'market' => 'popup_market'"));
    // Inicio (viajes o envíos), Restaurante/Súper y zona solo con comida.
    expect(connected, contains("_showServiceEntryAd(target, zoneKey)"));
    expect(
      RegExp(r"_showServiceEntryAd\('market'").allMatches(connected).length,
      2,
    );
  });

  test('el conductor ve su banner al entrar, una vez', () {
    expect(driverHome, contains("placement: 'popup_driver'"));
    expect(driverHome, contains('_entryAdChecked'));
  });

  test('la migración admite las cuatro posiciones nuevas en todas las listas', () {
    for (final key in [
      'popup_ride',
      'popup_parcel',
      'popup_market',
      'popup_driver',
    ]) {
      expect(RegExp("'$key'").allMatches(migration).length,
          greaterThanOrEqualTo(4),
          reason: key);
    }
    expect(migration, contains('passenger_ads_v1'));
    expect(migration, contains('driver_ads_v1'));
    expect(migration, contains('record_express_ad_event_v1'));
    expect(migration, contains('admin_landing_banner_save_v3'));
  });
}
