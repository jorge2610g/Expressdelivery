import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('la hoja de recarga usa una sola descripción corta', () {
    final source = File('lib/driver_wallet_part.dart').readAsStringSync();
    final start = source.indexOf('class DriverTopupForm');
    final end = source.length;

    expect(start, greaterThanOrEqualTo(0));
    expect(end, greaterThan(start));
    final dialog = source.substring(start, end);

    expect(
      dialog,
      contains('Ingresa el monto que deseas agregar a tu billetera.'),
    );
    expect(dialog, isNot(contains('Preview')));
    expect(dialog, isNot(contains('VeriPagos')));
    expect(dialog, isNot(contains('Mercado Pago')));
  });
}
