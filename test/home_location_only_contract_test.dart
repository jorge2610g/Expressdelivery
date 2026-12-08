import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Contrato del inicio del pasajero y de «Permisos y servicios».
void main() {
  late String home;
  late String permissions;

  setUpAll(() {
    home = File('lib/video_style_home.dart').readAsStringSync();
    permissions = File('lib/driver_permissions_page.dart').readAsStringSync();
  });

  test('el inicio solo muestra tu ubicación: el punto A exige ruta, precio o viaje', () {
    final i = home.indexOf('(destination != null ||\n                  data?.openRide != null');
    expect(i, greaterThan(0));
    final block = home.substring(i, i + 260);
    expect(block, contains('data?.activeTrip != null'));
    expect(block, contains('data?.activeDelivery != null'));
  });

  test('volver atrás de la solicitud siempre descarta el origen elegido a mano', () {
    final start = home.indexOf('void _backFromPassengerSetup()');
    final end = home.indexOf('void _backFromPassengerFlow()', start);
    final body = home.substring(start, end);
    expect(body, contains('_pickupFromGps = point != null;'));
    expect(body, contains("label: 'Mi ubicación actual'"));
    expect(home, isNot(contains('shouldKeepPickupOnBack')));
  });

  test('ya no se pide «Sin restricciones» de batería ni «Permitir siempre»', () {
    expect(permissions, isNot(contains('ignoreBatteryOptimizations')));
    expect(permissions, isNot(contains('Sin restricciones')));
    expect(home, isNot(contains('showDriverBatteryNoticeOnce')));
    expect(File('lib/driver_battery_notice.dart').existsSync(), isFalse);
  });
}
