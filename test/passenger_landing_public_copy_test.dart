import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('sin cobertura se ve el inicio actual, no una portada aparte', () {
    final shell = File('lib/connected_experience.dart').readAsStringSync();
    final outside =
        File('lib/passenger_outside_coverage.dart').readAsStringSync();
    expect(shell, contains('return _coverageHome();'));
    expect(shell, isNot(contains('_PassengerLandingPage')));
    expect(shell, isNot(contains('_coverageUnavailableModules')));
    expect(outside, contains('return PassengerHomeView('));
    expect(outside, contains('services: const []'));
    expect(outside, contains('Aún no llegamos a esta zona'));
    expect(outside, contains('Aún no hay servicios aquí'));
    // Ni publicidad, ni tarifas, ni conductores cerca.
    for (final banned in [
      'PassengerAdSlot',
      'showPassengerPopupAds',
      'NearbyDriversController',
      'quote',
    ]) {
      expect(outside, isNot(contains(banned)), reason: banned);
    }
  });

  test('ya no queda el inicio del diseño antiguo', () {
    final sources = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((file) => file.path.endsWith('.dart'))
        .map((file) => file.readAsStringSync())
        .join('\n');
    expect(sources, isNot(contains('Explora Express')));
    expect(sources, isNot(contains('ExpressLandingArtwork')));
  });

  test('no user-visible administrative instructions remain in known screens', () {
    const banned = <String>[
      'El administrador tiene habilitado',
      'métodos habilitados por administración',
      'El administrador debe aprobar tu perfil',
      'Un administrador revisará tu información',
      'Un administrador revisará tu fotografía',
      'Solo el administrador puede aprobarlos',
      'Solicitud enviada al administrador',
      'Administración todavía no habilitó',
      'Administración tiene las suscripciones',
      'El administrador puede mantener',
      'Pago verificado por administración',
    ];
    final sources = <String>[
      'lib/connected_experience.dart',
      'lib/passenger_outside_coverage.dart',
      'lib/video_style_home.dart',
      'lib/express_account_pages.dart',
      'lib/driver_setup.dart',
      'lib/driver_manual_identity_capture.dart',
      'lib/driver_subscription_page.dart',
      'lib/driver_work_permissions_page.dart',
      'lib/driver_championship_page.dart',
      'lib/marketplace_merchant_catalogue.dart',
      'lib/marketplace_merchant_settlements.dart',
      'lib/marketplace_checkout_page.dart',
    ].map((path) => File(path).readAsStringSync()).join('\n');
    for (final message in banned) {
      expect(sources, isNot(contains(message)), reason: message);
    }
  });
}
