import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final migration = File(
    'supabase/migrations/20261215090000_driver_payment_methods_enforced_everywhere.sql',
  ).readAsStringSync();

  test('un solo criterio de método de cobro para todo el envío', () {
    expect(migration,
        contains('create or replace function public.driver_accepts_ride_payment_v1('));
    expect(migration,
        contains('p_request.payment_method = any(d.accepted_payment_methods)'));
    // Sin selección guardada se acepta todo; viajes extra exentos.
    expect(migration, contains('cardinality(d.accepted_payment_methods) = 0'));
    expect(migration, contains('coalesce(p_request.extra_trip, false)'));
  });

  test('precio fijo, cola, avisos y lista usan el filtro', () {
    expect(migration,
        contains('public.driver_accepts_ride_payment_v1(dp.id, p_request)'));
    expect(migration,
        contains('public.driver_accepts_ride_payment_v1(dp.id, p_ride)'));
    expect(migration,
        contains('public.driver_accepts_ride_payment_v1(v_uid, r)'));
  });

  test('la Billetera Express ya no pasa siempre en la lista', () {
    expect(migration, isNot(contains("x.item->>'payment_method'='wallet'")));
  });

  test('el servidor rechaza ofertas con un método no aceptado', () {
    expect(migration,
        contains('before insert on public.driver_offers'));
    expect(migration, contains('No aceptas este método de pago.'));
  });
}
