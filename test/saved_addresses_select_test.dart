import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final page = File('lib/saved_addresses_page.dart').readAsStringSync();
  final home = File('lib/video_style_home.dart').readAsStringSync();

  test('Mis direcciones permite elegir una dirección como destino', () {
    expect(page, contains('final bool selectable;'));
    expect(page, contains('onTap: has\n                      ? (_canGo ? () => choose(row) : null)'));
    expect(page, contains('Navigator.pop(context, row)'));
    // Una dirección sin coordenadas avisa en vez de fallar en silencio.
    expect(page, contains('no tiene ubicación en el mapa'));
  });

  test('Casa, Trabajo e «Ir a este lugar» abren la ruta con ese destino', () {
    expect(home, contains('void _applySavedPlace(Map<String, dynamic> row)'));
    final start = home.indexOf('void _applySavedPlace');
    final body = home.substring(start, start + 900);
    expect(body, contains('routeConfirmed = false'));
    expect(body, contains('_openRoute()'));
    final connected = File('lib/connected_experience.dart').readAsStringSync();
    expect(connected, contains('onGo: (place) {'));
    expect(connected, contains('savedPlaceRoute = place;'));
  });
  menuYQr();
}

void menuYQr() {
  test('el menú lateral no repite opciones que ya están en Perfil', () {
    final home = File('lib/video_style_home.dart').readAsStringSync();
    // El pasajero ya no tiene menú lateral: todo está en Perfil.
    expect(home, isNot(contains('void _showPassengerMenu()')));
    final profile = File('lib/passenger_profile_part.dart').readAsStringSync();
    for (final opcion in [
      'Lugares guardados',
      'Contactos de confianza',
      'Cupones y beneficios',
      'Historial',
      'Avisos',
    ]) {
      expect(profile, contains("title: '$opcion'"), reason: opcion);
    }
    final driver = File('lib/driver_home_pieces.dart').readAsStringSync();
    expect(driver, contains('DriverCenterMenuRow('));
  });

  test('Mi QR de pago solo aparece para conductores de Bolivia', () {
    final src = File('lib/driver_profile_part.dart').readAsStringSync();
    expect(src, contains("final bolivia = country == 'BO';"));
    expect(
        src,
        matches(RegExp(
            r"if \(bolivia\)\s+row\(Icons\.qr_code_2_rounded, 'Mi QR de pago'")));
  });
}
