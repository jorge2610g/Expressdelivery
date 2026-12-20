import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final connected = File('lib/connected_experience.dart').readAsStringSync();
  final home = File('lib/video_style_home.dart').readAsStringSync();
  final delivery = File('lib/express_delivery_v2_page.dart').readAsStringSync();

  test('el último valor de la barra se guarda y se usa desde el primer cuadro',
      () {
    expect(connected, contains("'passenger_service_bar_last_v1'"));
    expect(connected, contains('LocalJsonCache.peek(_serviceBarLastKey)'));
    expect(connected, contains('const _PassengerNeutralLoading()'));
    expect(connected, contains('serviceBarOn != false'));
  });

  test('el mapa queda montado bajo Restaurante/Supermercado', () {
    expect(connected, contains('_passengerMapHome(_lastMapModule), marketPage'));
    expect(connected, contains('children: [mapHome, const SizedBox.shrink()]'));
  });

  test('Mis pedidos abre pantalla propia sin barra antigua', () {
    expect(connected, contains('MyMarketOrdersPage('));
    final start = connected.indexOf('void _openMyMarketOrders()');
    final end = connected.indexOf('Future<void> _restoreTrackedMarketOrder');
    expect(connected.substring(start, end),
        isNot(contains('ExpressDeliveryV2Page')));
    expect(delivery, contains('class MyMarketOrdersPage'));
    expect(delivery, contains("title: const Text('Mis pedidos')"));
  });

  test('el panel cambia el título y el buscador en Envíos', () {
    expect(home, contains("'¿Qué envías hoy?'"));
    expect(home, contains("'¿Dónde te lo entregamos?'"));
    expect(home, contains('serviceType: serviceType,\n              onTap: onDestination'));
    expect(home, isNot(contains("serviceType: 'ride',\n              onTap: onDestination")));
  });
}
