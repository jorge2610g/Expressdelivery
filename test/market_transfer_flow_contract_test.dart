import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('seguimiento del cliente: datos bancarios, comprobante y tiempo real', () {
    final src = File('lib/express_delivery_v2_page.dart').readAsStringSync();
    expect(src, contains('Subir foto del comprobante'));
    expect(src, contains("messageType: 'receipt'"));
    expect(src, contains('MarketplaceBankDetailsCard'));
    expect(src, contains("table: 'marketplace_order_live'"));
    expect(src, contains('Todavía no transfieras'));
  });

  test('panel del local: tarjeta por pasos y tiempo real', () {
    final src = File('lib/marketplace_merchant_page.dart').readAsStringSync();
    expect(src, contains('Paso 1 de 3'));
    expect(src, contains('Paso 2 de 3'));
    expect(src, contains('Paso 3 de 3'));
    expect(src, contains('Sí, recibí el pago'));
    expect(src, contains('No llegó · pedir otro comprobante'));
    expect(src, contains("column: 'merchant_id'"));
    expect(src, contains("column: 'order_id'"));
    // El comprobante ya no depende del interruptor de Pagos.
    expect(src, isNot(contains('_payOn && transferReview')));
  });

  test('panel del local: sin chat, estado del pedido y búsqueda automática', () {
    final src = File('lib/marketplace_merchant_page.dart').readAsStringSync();
    expect(src, isNot(contains('Chat con el cliente')));
    expect(src, isNot(contains('Adjuntar imagen al chat')));
    expect(src, contains('Estado del pedido'));
    expect(src, contains('a los 15 min de empezar a preparar'));
    expect(src, contains("order['preparing_at']"));
  });

  test('seguimiento del cliente usa la misma tarjeta que el viaje de taxi', () {
    final src = File('lib/express_delivery_v2_page.dart').readAsStringSync();
    final home = File('lib/video_style_home.dart').readAsStringSync();
    expect(File('lib/widgets/express_trip_card.dart').existsSync(), isTrue);
    // La tarjeta del taxi y la del pedido comparten el mismo widget visual.
    expect(src, contains('ExpressTripCard('));
    expect(home, contains('return ExpressTripCard('));
    expect(src, isNot(contains('ExpressActiveCard(')));
    expect(src, contains('Esperando al local'));
    expect(src, contains('El local está preparando tu pedido'));
    expect(src, contains('Buscando repartidor'));
    expect(src, contains('Repartidor camino al local'));
    expect(src, contains('Pedido en camino'));
    expect(src, contains('Pedido entregado'));
    // Etapas dentro de la tarjeta, código y chat/llamada como el taxi.
    expect(src, contains('belowActions:'));
    expect(src, contains('_orderStagesStrip(context, status)'));
    expect(src, contains('onTap: _showDeliveryCode'));
    expect(src, contains('ServiceChatPage('));
    expect(src, contains("deliveryId: deliveryId"));
    // Sin botón de mapa (Waze) para el cliente.
    expect(src, isNot(contains('_openMapsTo')));
    expect(home, isNot(contains('class _ActiveCard')));
  });

  test('seguimiento del cliente: mapa completo con ruta por calles', () {
    final src = File('lib/express_delivery_v2_page.dart').readAsStringSync();
    // Mismo proveedor de ruta por calles que el taxi (_expressRoadRoute).
    expect(src, contains('ExpressMapProvider.drivingRoute('));
    expect(src, contains("route.provider == 'direct'"));
    expect(src, contains("routeStage = 'to_store'"));
    expect(src, contains("routeStage = 'to_customer'"));
    expect(src, contains('moved < 0.08'));
    // Botón de pantalla completa y hoja inferior como el taxi.
    expect(src, contains('Icons.fullscreen_rounded'));
    expect(src, contains('Mapa a pantalla completa'));
    expect(src, contains('DraggableScrollableSheet('));
  });
}
