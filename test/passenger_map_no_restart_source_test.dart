import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('la tarjeta de fidelidad solo sale en el Inicio de Viajes (no flotante)', () {
    final src = File('lib/video_style_home.dart').readAsStringSync();
    expect(src, isNot(contains('_LoyaltyHomeBar(floating: true)')));
    final i = src.indexOf('class _RideHomeView');
    expect(i, greaterThan(0));
    expect(src.substring(i), contains('const _LoyaltyHomeBar()'));
    expect(src, contains("final newRideHome = homeTopBanner && serviceType == 'ride';"));
  });
  _driverMapContract();
  _entryParentContract();
  test('la llave del mapa del pasajero no incluye el módulo', () {
    final src = File('lib/connected_experience.dart').readAsStringSync();
    expect(src, contains("ValueKey('passenger-home-\$passengerHomeEpoch')"));
    expect(src, isNot(contains("passengerHomeEpoch.toString() +")));
  });

  test('PassengerMapHome cambia de servicio en didUpdateWidget', () {
    final src = File('lib/video_style_home.dart').readAsStringSync();
    expect(
      src,
      contains('oldWidget.initialServiceType != widget.initialServiceType'),
    );
    expect(src, contains('void _setServiceType(String value'));
    expect(src, contains('onType: _setServiceType'));
  });

  test('el mapa nace con el último interruptor vectorial y con fondo', () {
    final main = File('lib/mobile_main.dart').readAsStringSync();
    final web = File('lib/web_main.dart').readAsStringSync();
    expect(main, contains('primeVectorMapFlag'));
    expect(web, contains('primeVectorMapFlag'));
    final home = File('lib/video_style_home.dart').readAsStringSync();
    expect(home, contains('ExpressMapProvider.mapBackground('));
  });
}

void _driverMapContract() {
  test('el mapa del conductor no se recrea ni queda en blanco', () {
    final src = File('lib/video_style_home.dart').readAsStringSync();
    expect(src, contains("ValueKey('driver-flutter-map')"));
    expect(src, contains('onFailed: () {'));
    expect(src, isNot(contains('const Color(0xFFE0E0E0)')));
    final web = File('lib/vector_basemap_web.dart').readAsStringSync();
    expect(web, contains('Timer(const Duration(seconds: 12), _fail)'));
    final native = File(
      'lib/mapbox_native_basemap_native.dart',
    ).readAsStringSync();
    expect(native, contains('Timer(const Duration(seconds: 12), _fail)'));
  });
}

void _entryParentContract() {
  test('el mapa conserva padre al cambiar de módulo y no pinta la barra clásica en espera', () {
    final src = File('lib/connected_experience.dart').readAsStringSync();
    final start = src.indexOf('Widget _passengerEntryPage()');
    final end = src.indexOf('void _startTripFromHistory');
    final body = src.substring(start, end);
    // Sin retorno directo previo al FutureBuilder: mismo padre en el árbol.
    final fb = body.indexOf('FutureBuilder<Map<String, dynamic>>');
    final direct = body.indexOf('return _passengerModulePage(selected)');
    expect(fb, greaterThanOrEqualTo(0));
    expect(direct, greaterThan(fb));
    expect(src, contains('serviceBarOn == null ||'));
  });
}
