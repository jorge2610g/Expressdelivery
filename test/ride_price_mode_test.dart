import 'package:expressdelivery/ride_price_mode.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  String mode({
    bool coupon = false,
    bool wallet = false,
    bool scheduledFixed = false,
    bool motoPlus = false,
  }) =>
      ridePriceMode(
        coupon: coupon,
        wallet: wallet,
        scheduledFixed: scheduledFixed,
        motoPlus: motoPlus,
      );

  test('sin motivo el viaje es «Tú eliges tu precio»', () {
    expect(mode(), 'offer');
  });

  test('cada motivo pasa el viaje a precio fijo', () {
    expect(mode(coupon: true), 'fixed');
    expect(mode(wallet: true), 'fixed');
    expect(mode(scheduledFixed: true), 'fixed');
    expect(mode(motoPlus: true), 'fixed');
  });

  test('quitar un motivo no vuelve a la oferta mientras quede otro', () {
    expect(mode(coupon: true, wallet: true), 'fixed');
    expect(mode(wallet: true), 'fixed');
    expect(mode(), 'offer');
  });

  test('lo más bajo que se ofrece es un paso de la moneda', () {
    expect(rideFareStep('CLP'), 100);
    expect(rideFareStep('BOB'), .5);
  });

  test('solo una solicitud sin precio espera el del conductor', () {
    bool waits(String? mode, num? fare) => rideAwaitsDriverPrice(
        {'pricing_mode': mode, 'proposed_fare': fare});
    expect(waits(driverOfferPricingMode, null), isTrue);
    expect(waits(driverOfferPricingMode, 1800), isFalse);
    expect(waits('offer', null), isFalse);
    expect(waits('fixed', 2000), isFalse);
  });
}
