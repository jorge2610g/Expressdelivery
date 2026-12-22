import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Regla del propietario (2026-12-22): lo que no está activo en la ciudad no se
/// nombra en ninguna pantalla hasta que se active.
void main() {
  test('la app nunca anuncia un servicio que no está activo', () {
    for (final path in [
      'lib/video_style_home.dart',
      'lib/passenger_route_card.dart',
      'lib/connected_experience.dart',
      'lib/driver_work_permissions_page.dart',
      'lib/driver_championship_page.dart',
      'lib/driver_withdrawal_card.dart',
      'lib/express_account_pages.dart',
    ]) {
      final code = File(path)
          .readAsLinesSync()
          .where((l) => !l.trimLeft().startsWith('//'))
          .join('\n');
      for (final hint in ['Muy pronto', 'muy pronto', 'róximamente']) {
        expect(code, isNot(contains(hint)), reason: '$path: $hint');
      }
    }
    final card = File('lib/passenger_route_card.dart').readAsStringSync();
    expect(card, contains("service['coming_soon'] != true"));
  });

  test('un servicio en pausa no cuenta como disponible al pedir', () {
    final home = File('lib/video_style_home.dart').readAsStringSync();
    expect(home, contains("service['coming_soon'] != true"));
  });
}
