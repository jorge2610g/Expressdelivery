import 'package:expressdelivery/coupon_payment_policy.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  String reload(String? preferred, String current, {bool wallet = true}) =>
      passengerPaymentOnReload(
        preferred: preferred,
        current: current,
        allowed: const ['cash', 'driver_qr', 'wallet'],
        walletAllowed: wallet,
      );

  test('al entrar se pone el pago preferido', () {
    expect(reload('wallet', 'cash'), 'wallet');
    expect(reload('driver_qr', 'cash'), 'driver_qr');
  });

  test('con oferta o cupón la billetera preferida no vuelve sola', () {
    expect(reload('wallet', 'cash', wallet: false), 'cash');
    expect(reload('driver_qr', 'cash', wallet: false), 'driver_qr');
  });

  test('sin preferido se conserva el pago si la zona lo admite', () {
    expect(reload(null, 'driver_qr'), 'driver_qr');
    expect(reload('tarjeta', 'otro'), 'cash');
  });
}
