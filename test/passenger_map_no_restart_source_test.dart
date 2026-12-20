import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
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
    expect(home, contains('backgroundColor: _riderHomeDark(context)'));
  });
}
