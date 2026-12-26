import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Propietario, 2026-12-26: Express acredita al conductor el cupón completo,
/// aunque sea mayor que lo que paga el pasajero.
void main() {
  test('el crédito del cupón se limita al precio original del viaje', () {
    final sql = File(
      'supabase/migrations/20261231220000_cupon_grande_credito_completo.sql',
    ).readAsStringSync();
    expect(sql, contains("'quote_trip_benefit_amounts()'"));
    expect(sql, contains("'settle_trip_benefits_for_payment()'"));
    expect(
      sql,
      contains('benefit_discount_amount,0),0),v_request.benefit_original_fare)'),
    );
  });
}
