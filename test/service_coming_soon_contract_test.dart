import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('la app lee la lista coming_soon de la zona y no la deja pedir', () {
    final home = File('lib/video_style_home.dart').readAsStringSync();
    expect(home, contains("context['coming_soon']"));
    expect(home, contains("'coming_soon': true"));
    // Un servicio «Muy pronto» no cuenta como disponible al pedir el viaje.
    expect(home, contains("service['coming_soon'] != true"));
    // En el carrusel avisa y no se puede elegir.
    final card = File('lib/passenger_route_card.dart').readAsStringSync();
    expect(card, contains('llega muy pronto'));
    // Ya no depende de los interruptores sueltos auto/motocar.
    expect(home, isNot(contains("p.settings['auto_coming_soon_enabled']")));
    expect(home, isNot(contains("p.settings['motocar_coming_soon_enabled']")));
  });

  test('las tarjetas de inicio marcadas salen apagadas con Muy pronto', () {
    final landing = File('lib/connected_experience.dart').readAsStringSync();
    expect(landing, contains("module['coming_soon'] == true"));
    expect(landing, contains("'Muy pronto'"));
    expect(landing, contains('AbsorbPointer'));
  });
}
