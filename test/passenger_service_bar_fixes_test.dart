import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final connected = File('lib/connected_experience.dart').readAsStringSync();
  final home = File('lib/video_style_home.dart').readAsStringSync();
  final delivery = File('lib/express_delivery_v2_page.dart').readAsStringSync();

  test('mientras carga la zona se ve una espera neutra, sin barra vieja', () {
    expect(connected, contains('return const _PassengerNeutralLoading();'));
    expect(connected, isNot(contains('PassengerServiceBar(')));
  });

  test('el mapa queda montado bajo Restaurante/Supermercado', () {
    expect(connected, contains('? _passengerMapHome(_lastMapModule)'));
    expect(connected, contains('children: [mapHome, const SizedBox.shrink()]'));
  });

  test('los pedidos de comida y súper van en el historial único', () {
    final profile = File('lib/passenger_profile_part.dart').readAsStringSync();
    final history = File('lib/passenger_history_part.dart').readAsStringSync();
    expect(profile, isNot(contains("title: 'Mis pedidos")));
    expect(history, contains('marketplaceMyOrdersV2'));
    expect(delivery, contains('String marketOrderStatusLabel('));
  });

  test('Envíos pregunta a dónde se envía', () {
    final picker = File('lib/location_picker.dart').readAsStringSync();
    expect(picker, contains('parcelWhereTo()'));
    // La frase por país está en parcel_wording («¿A dónde lo llevamos?» en Panamá).
    expect(File('lib/parcel_wording.dart').readAsStringSync(),
        contains("'¿A dónde enviamos?'"));
    expect(home, contains("title: serviceType == 'delivery'"));
  });
}
