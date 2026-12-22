import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final src = File('lib/video_style_home.dart').readAsStringSync();

  test('las solicitudes de precio fijo no se listan, solo llegan como ventana', () {
    // Ni precio fijo ni pedidos: solo lo ofertado, viaje o envío.
    expect(src, contains("job['dispatch_style'] != 'sequential' &&"));
    expect(src, contains("job['pricing_mode'] != 'fixed' &&"));
    expect(src, contains("job['marketplace_order_id'] == null;"));
    expect(src, contains('deliveries.where(_isBiddingRequest)'));
    expect(src, contains('_listableRides(data.rides)'));
    // La ventana automática sigue saliendo de la lista completa del estado.
    expect(src, contains('final candidates = data.rides.where((ride) {'));
  });

  test('la ventana de precio fijo se cierra sola al terminar el turno', () {
    // El aviso al llegar a 0 se comprueba en driver_request_card_test.dart.
    expect(src, contains('onExpired: onExpired,'));
    expect(src, contains("driverPopupRide['dispatch_style'] == 'sequential'"));
  });
}
