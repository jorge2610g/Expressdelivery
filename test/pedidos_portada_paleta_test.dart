import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final fuente = File('lib/express_delivery_v2_page.dart').readAsStringSync();

  test('la portada tiene campana opcional, carrito y barra «Ver carrito»', () {
    expect(fuente, contains('final Widget? bell;'));
    expect(fuente, contains("'Ver carrito · \$count · \${_dMoney(total, currency)}'"));
    expect(fuente, contains("isMarket ? 'Súper' : 'Restaurante'"));
    expect(fuente, contains('widget.bell ??'));
  });

  test('al agregar de otro local se pregunta antes de vaciar el carrito', () {
    expect(fuente, contains('¿Vaciar el carrito?'));
    expect(fuente, contains('typedef DeliveryAddItem'));
  });

  test('un cupón que no sirve muestra aviso al tocar Aplicar', () {
    expect(fuente, contains('Cupón no válido.'));
    expect(fuente, contains('_requote(notifyCoupon: true)'));
  });

  test('los colores del pedido salen de la paleta única', () {
    for (final nombre in const [
      'express_delivery_v2_page',
      'marketplace_checkout_page',
      'marketplace_category_page',
      'market_store_page',
    ]) {
      final texto = File('lib/$nombre.dart').readAsStringSync();
      expect(texto, isNot(contains('0xFF1769E0')), reason: nombre);
      expect(texto, isNot(contains('0xFF01339E')), reason: nombre);
    }
  });
}
