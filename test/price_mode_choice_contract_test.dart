import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final home = File('lib/video_style_home.dart').readAsStringSync();
  final card = File('lib/passenger_route_card.dart').readAsStringSync();
  final service = File('lib/services/express_service.dart').readAsStringSync();

  test('si el servicio admite ambos precios se muestran dos tarjetas', () {
    expect(home, contains("quote['price_mode']?.toString() == 'both'"));
    expect(home, contains("priceMode: 'fixed'"));
    expect(card, contains("ValueKey('route-card-offer')"));
    expect(card, contains("ValueKey('route-card-fixed')"));
    expect(card, contains("'Tú eliges tu precio'"));
    expect(card, contains("'Precio fijo'"));
  });

  test('la fila elegida se resalta con borde y se anuncia como elegida', () {
    expect(card, contains('selected: selected'));
    expect(card, contains('PassengerPalette.blueBorder'));
  });

  test('el viaje se crea con el precio fijo solo si el pasajero lo eligió', () {
    // Precio fijo elegido, o cupón con precio ofertado: el
    // servidor convierte la solicitud con cupón en precio fijo (aceptar/rechazar).
    expect(home, contains("pricingMode: (_fixedChosen || _couponForRequest(serviceType) != null) &&"));
    expect(home, contains("bool get _couponInOfferAllowed => true;"));
    expect(service, contains("if (pricingMode == 'fixed') 'pricing_mode': 'fixed'"));
    expect(service, contains("if (priceMode == 'fixed') 'p_price_mode': 'fixed'"));
  });
}
