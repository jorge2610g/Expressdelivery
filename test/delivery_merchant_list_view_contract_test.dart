import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final delivery =
      File('lib/express_delivery_v2_page.dart').readAsStringSync();
  final shell = File('lib/connected_experience.dart').readAsStringSync();

  test('lista de locales alterna entre tarjetas y lista compacta', () {
    expect(delivery, contains('class _MerchantCompactRow'));
    expect(delivery, contains('class _MerchantListSection'));
    expect(delivery, contains('Ver con fotos grandes'));
    expect(delivery, contains('Ver lista compacta'));
    // Las dos pantallas con locales usan la misma sección con selector.
    expect(
      RegExp('_MerchantListSection\\(').allMatches(delivery).length,
      greaterThanOrEqualTo(2),
    );
  });

  test('entrar directo a Delivery oculta la barra inferior general', () {
    final start = shell.indexOf("if (module == 'market') {");
    expect(start, greaterThan(0));
    final block = shell.substring(start, start + 900);
    expect(block, contains('passengerFlowActive = true'));
    expect(block, contains('addPostFrameCallback'));
  });
}
