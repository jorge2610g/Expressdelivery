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

  test('inicio y navegación de Delivery siguen la maqueta aprobada', () {
    for (final name in const [
      '_DHeroBanner',
      '_DServiceTile',
      '_DCategoryCircle',
      '_DPlusBanner',
      '_DMiniMerchantCard',
      '_DeliveryRestaurantsPage',
    ]) {
      expect(delivery, contains('class ' + name));
    }
    // «Restaurantes» abre su propia pantalla (sin barra inferior).
    expect(delivery, contains('_openRestaurants();'));
    expect(delivery, isNot(contains('class _DeliveryMarketsTab')));
    expect(delivery, contains("'Entregar en'"));
  });

  test('Delivery: botón para volver al inicio solo si hay otros servicios', () {
    final page = File('lib/express_delivery_v2_page.dart').readAsStringSync();
    final shell = File('lib/connected_experience.dart').readAsStringSync();
    expect(page, contains("tooltip: 'Volver al inicio'"));
    expect(page, contains('widget.onOpenServices == null'));
    expect(shell, contains('passengerLandingModuleCount <= 1'));
  });

  test('portal de restaurantes: el entorno lo resuelve la cuenta, no el canal por defecto', () {
    final src = File('lib/restaurant_portal_web.dart').readAsStringSync();
    expect(src, contains('resolveExpressRuntimeAccess()'));
    expect(src, isNot(contains("params: {'p_channel': requested}")));
  });
}
