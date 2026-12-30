import 'dart:io';

import 'package:expressdelivery/platform_support.dart';
import 'package:expressdelivery/restaurant_courier_page.dart' show courierShareText;
import 'package:expressdelivery/shipping_data.dart' show shipmentShareText;
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  String read(String path) => File(path).readAsStringSync();

  tearDown(() => debugDefaultTargetPlatformOverride = null);

  test('en iPhone solo se enlaza la App Store', () {
    expect(expressAppStoreUri('https://apps.apple.com/app/id1')?.host, 'apps.apple.com');
    expect(expressAppStoreUri(null), isNull);
    expect(expressAppStoreUri(''), isNull);
    expect(
      expressAppStoreUri('https://play.google.com/store/apps/details?id=com.express.usuario1'),
      isNull,
    );
  });

  test('los mensajes compartidos no llevan Google Play en iPhone', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    final courier = courierShareText({'status': 'in_progress'}, 'abc');
    final shipment = shipmentShareText('Luis', 'abc');
    for (final text in [courier, shipment]) {
      expect(text, isNot(contains('play.google.com')));
      expect(text, isNot(contains('Descarga la app')));
      expect(text, contains('trip_share=abc'));
    }

    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    expect(shipmentShareText('Luis', 'abc'),
        contains('Descarga la app: https://play.google.com/'));
  });

  test('el aviso de versión consulta la plataforma iOS', () {
    expect(read('lib/mobile_update_gate.dart'), contains("expressIsIOS ? 'ios' : 'android'"));
    expect(read('lib/app_update_push.dart'), contains("{'p_platform': 'ios'}"));
  });

  test('el GPS en segundo plano de iPhone es solo del conductor', () {
    final location = read('lib/location_service.dart');
    expect(location, contains('allowBackgroundLocationUpdates: driverBackgroundTracking'));
    expect(location, contains('showBackgroundLocationIndicator: driverBackgroundTracking'));
    expect(location, contains('pauseLocationUpdatesAutomatically: false'));
    expect(location, contains('ActivityType.automotiveNavigation'));
    // Nunca se pide el permiso «siempre».
    expect(read('lib/driver_background_location.dart'),
        isNot(contains('requestPermission(LocationPermission.always')));
  });

  test('en iPhone no se ofrece la ventana flotante', () {
    for (final path in const [
      'lib/driver_permissions_page.dart',
      'lib/driver_home_pieces.dart',
    ]) {
      expect(read(path), contains('if (!expressIsIOS)'), reason: path);
    }
    // Al aceptar un viaje, en iPhone solo se pide el permiso de avisos.
    expect(read('lib/call_overlay_sync.dart'),
        contains('defaultTargetPlatform == TargetPlatform.iOS) driver = false;'));
  });
}
