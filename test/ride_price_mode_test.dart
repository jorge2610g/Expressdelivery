import 'package:expressdelivery/ride_price_mode.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  String mode({
    bool coupon = false,
    bool wallet = false,
    bool scheduledFixed = false,
    bool motoPlus = false,
    String? picked,
  }) =>
      ridePriceMode(
        coupon: coupon,
        wallet: wallet,
        scheduledFixed: scheduledFixed,
        motoPlus: motoPlus,
        picked: picked,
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

  test('la fila que toca el pasajero vale mientras no haya un motivo', () {
    expect(mode(picked: 'fixed'), 'fixed');
    expect(mode(picked: 'offer'), 'offer');
    expect(mode(picked: 'offer', coupon: true), 'fixed');
    expect(mode(picked: 'offer', wallet: true), 'fixed');
    expect(mode(picked: 'offer', scheduledFixed: true), 'fixed');
    expect(mode(picked: 'offer', motoPlus: true), 'fixed');
  });

  test('las dos filas solo con el fijo estrictamente más barato', () {
    bool both(double? fixed, double? offer) =>
        showBothRidePrices(fixedAmount: fixed, offerAmount: offer);
    expect(both(2000, 2500), isTrue);
    expect(both(2500, 2500), isFalse);
    expect(both(3000, 2500), isFalse);
    expect(both(null, 2500), isFalse);
    expect(both(2000, null), isFalse);
    expect(both(0, 2500), isFalse);
  });
}
