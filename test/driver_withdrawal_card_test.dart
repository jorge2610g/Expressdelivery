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

  test('número de cuenta: solo dígitos, entre 5 y 20, acepta espacios y guiones', () {
    expect(cleanAccountNumber('1000 123-456'), '1000123456');
    expect(cleanAccountNumber('12ab'), isNull);
    expect(cleanAccountNumber('1234'), isNull);
    expect(cleanAccountNumber('1' * 21), isNull);
  });

  test('efectivo queda visible pero apagado y se pide QR con imagen', () {
    final card = File('lib/driver_withdrawal_card.dart').readAsStringSync();
    expect(card, contains("value: 'cash', label: Text('Efectivo'), enabled: false"));
    expect(card, contains('uploadWithdrawalQr'));
    expect(boliviaBanks, contains('Banco Unión'));
  });
}
