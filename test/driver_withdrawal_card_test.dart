import 'dart:io';

import 'package:expressdelivery/driver_withdrawal_card.dart';
import 'package:expressdelivery/express_account_pages.dart';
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

  test('la billetera solo ofrece retirar si el servidor lo activa', () {
    final view = File('lib/driver_wallet_part.dart').readAsStringSync();
    expect(view, contains("final withdrawals = w['enabled'] == true;"));
    expect(view, contains("onPressed: canWithdraw ? onWithdraw : null"));
    final page = File('lib/express_account_pages.dart').readAsStringSync();
    expect(page, contains('driverWithdrawalStatus()'));
    expect(page, contains('openDriverWithdrawal('));
  });

  test('el saldo disponible no cuenta un retiro en revisión', () {
    expect(driverAvailableBalance(6281, 3022), 3259);
    expect(driverAvailableBalance(6281, 0), 6281);
    expect(driverAvailableBalance(-500, 0), -500);
    final view = File('lib/driver_wallet_part.dart').readAsStringSync();
    expect(view, contains('driverAvailableBalance(balance, reserved)'));
  });

  test('el plan no se paga con dinero apartado para un retiro', () {
    final sql = File(
      'supabase/migrations/20261231234500_plan_no_usa_dinero_de_retiro.sql',
    ).readAsStringSync();
    expect(sql, contains('pay_driver_subscription_with_country_wallet(bigint)'));
    expect(sql, contains('pay_driver_subscription_with_wallet(bigint)'));
    final page = File('lib/driver_subscription_page.dart').readAsStringSync();
    expect(page, contains('driverAvailableBalance('));
  });

  test('número de cuenta: solo dígitos, entre 5 y 20, acepta espacios y guiones', () {
    expect(cleanAccountNumber('1000 123-456'), '1000123456');
    expect(cleanAccountNumber('12ab'), isNull);
    expect(cleanAccountNumber('1234'), isNull);
    expect(cleanAccountNumber('1' * 21), isNull);
  });

  test('efectivo, que no está activo, no se nombra y se pide QR con imagen', () {
    final card = File('lib/driver_withdrawal_card.dart').readAsStringSync();
    expect(card, isNot(contains('Efectivo')));
    expect(card, contains('uploadWithdrawalQr'));
    expect(boliviaBanks, contains('Banco Unión'));
  });
}
