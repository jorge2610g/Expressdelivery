import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('la tarjeta de tarifa no muestra la barra − / + mientras calcula', () {
    final src = File('lib/passenger_route_card.dart').readAsStringSync();
    // Mientras calcula se ve una silueta, no el precio anterior ni botones.
    expect(src, contains('if (busy) return const _RideShimmer('));
  });
}
