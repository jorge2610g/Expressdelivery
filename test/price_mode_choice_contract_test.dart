import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final home = File('lib/video_style_home.dart').readAsStringSync();
  final card = File('lib/passenger_route_card.dart').readAsStringSync();
  final service = File('lib/services/express_service.dart').readAsStringSync();

  test('con ambos precios se cotizan los dos y se dibuja una sola fila', () {
    expect(home, contains("quote['price_mode']?.toString() == 'both'"));
    expect(home, contains("priceMode: 'fixed'"));
    expect(card, contains("ValueKey('route-card-offer')"));
    expect(card, contains("ValueKey('route-card-fixed')"));
    expect(card, contains("'Tú eliges tu precio'"));
    expect(card, contains("'Precio fijo'"));
    expect(card, contains('offerSelected ? offerRow : fixedRow,'));
  });

  test('en viajes el precio fijo sale solo de un motivo, en cada setState', () {
    expect(home, contains('void _applyRidePriceMode() {'));
    expect(
        home,
        contains('void setState(VoidCallback fn) => super.setState(() {\n'
            '        fn();\n'
            '        _applyRidePriceMode();'));
    // No queda elección a mano; los envíos van siempre a precio fijo.
    expect(home, isNot(contains('_choosePriceMode')));
    expect(home,
        contains("final mode = serviceType == 'delivery'\n        ? 'fixed'"));
  });

  test('la fila elegida se resalta con borde y se anuncia como elegida', () {
    expect(card, contains('selected: selected'));
    expect(card, contains('PassengerPalette.blueBorder'));
  });

  test('los cupones son solo para precio fijo', () {
    expect(home, isNot(contains('_couponInOfferAllowed')));
    expect(home, contains("couponsAllowed: _couponAllowed"));
    expect(card, contains("if (!parcel && p.couponsAllowed)"));
    expect(card, isNot(contains("'Cupones solo con precio fijo'")));
    expect(home, contains('!_fixedChosen) {\n      return null;'));
    expect(home, contains("'Con un cupón, el viaje va a precio fijo.'"));
  });

  test('la billetera cubre solo lo que falta después del cupón', () {
    expect(card, contains('_walletFree.clamp(0, _fixedAfterCoupon(p))'));
    expect(card, isNot(contains('fare: p.fare,')));
  });

  test('el viaje se crea con el precio fijo solo si la tarjeta lo muestra', () {
    // También en envíos (orden del propietario, 2026-12-22).
    expect(home, contains("pricingMode: _fixedChosen ? 'fixed' : null,"));
    expect(service, contains("if (pricingMode == 'fixed') 'pricing_mode': 'fixed'"));
    expect(service, contains("if (priceMode == 'fixed') 'p_price_mode': 'fixed'"));
  });
}
