import 'dart:io';

import 'package:expressdelivery/driver_withdrawal_card.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('la comisión replica el cálculo del servidor', () {
    expect(withdrawalFee(50, {'fee_enabled': false, 'fee_value': 5}), 0);
    expect(
      withdrawalFee(50, {
        'fee_enabled': true,
        'fee_type': 'fixed',
        'fee_value': 0,
      }),
      0,
    );
    expect(
      withdrawalFee(50, {
        'fee_enabled': true,
        'fee_type': 'fixed',
        'fee_value': 2,
      }),
      2,
    );
    expect(
      withdrawalFee(6, {
        'fee_enabled': true,
        'fee_type': 'percent',
        'fee_value': 10,
      }),
      0.6,
    );
    // Nunca deja el neto en cero o negativo.
    expect(
      withdrawalFee(1, {
        'fee_enabled': true,
        'fee_type': 'fixed',
        'fee_value': 5,
      }),
      closeTo(0.99, 1e-9),
    );
  });

  test('la billetera del conductor muestra la tarjeta de retiro', () {
    final src = File('lib/express_account_pages.dart').readAsStringSync();
    expect(src, contains('DriverWithdrawalCard('));
    final card = File('lib/driver_withdrawal_card.dart').readAsStringSync();
    expect(card, contains("driverWithdrawalStatus()"));
    expect(card, contains("enabled'] != true"));
  });
}
