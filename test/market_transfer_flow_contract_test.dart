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
    expect(src, contains('Asignación automática: 15 min desde que empezó a prepararse.'));
    expect(src, contains('Asignación manual: toca «Pedido listo»'));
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
    expect(src, contains('_road.request(routeStage, routeFrom, routeTo)'));
    expect(File('lib/road_route.dart').readAsStringSync(),
        contains('.as(LengthUnit.Meter, _askedFrom!, from) < 80'));
    // Botón de pantalla completa y panel inferior montado como el taxi
    // (Align abajo, sin hoja deslizable que le robe el gesto a la tarjeta).
    expect(src, contains('Icons.fullscreen_rounded'));
    expect(src, contains('Mapa a pantalla completa'));
    expect(src, contains('ExpressTripPanel('));
    expect(src, isNot(contains('DraggableScrollableSheet(')));
    expect(src, contains('extraDetails: orderInfo'));
  });

  test('llamada del pedido: misma llamada del taxi, cliente <-> repartidor', () {
    final src = File('lib/express_delivery_v2_page.dart').readAsStringSync();
    final voice = File('lib/private_voice_call.dart').readAsStringSync();
    final options = File('lib/trip_contact_options.dart').readAsStringSync();
    final home = File('lib/video_style_home.dart').readAsStringSync();
    final edge = File('supabase/functions/zego-call/index.ts').readAsStringSync();
    final sql = File(
      'supabase/migrations/20261219190000_llamada_y_datos_repartidor_pedidos.sql',
    ).readAsStringSync();
    // Cliente: el botón Llamar usa el flujo del taxi y ya no abre `tel:` directo.
    expect(src, contains('openDeliveryContact('));
    expect(src, isNot(contains("launchUrl(Uri.parse('tel:\$phone'))")));
    // Repartidor: «Llamar» al cliente (tarjeta del taxi, etapas de entrega) usa lo mismo.
    expect('_callCustomer'.allMatches(home).length, greaterThanOrEqualTo(2));
    expect(home, contains('openDeliveryContact('));
    expect(home, isNot(contains("widget.customer?['phone']?.toString())),")));
    // Reutiliza startTripCall con ZEGO y plan B de llamada normal.
    expect(options, contains('Future<void> openDeliveryContact('));
    expect(options, contains('voice.startTripCall('));
    expect(voice, contains("'delivery_counterpart_phone'"));
    expect(voice, contains("'deliveryId': tripID"));
    // Backend: ruta, teléfono y Edge aceptan un pedido activo.
    expect(sql, contains('function public.call_route_for_counterpart'));
    expect(sql, contains('delivery_requests d'));
    expect(sql, contains('function public.delivery_counterpart_phone'));
    expect(edge, contains('resolveActiveDelivery('));
    expect(edge, contains('deliveryId'));
    expect(edge, contains("'delivery_id'"));
  });

  test('seguimiento del cliente: nombre real y ubicación del repartidor en vivo', () {
    final src = File('lib/express_delivery_v2_page.dart').readAsStringSync();
    final sql = File(
      'supabase/migrations/20261219190000_llamada_y_datos_repartidor_pedidos.sql',
    ).readAsStringSync();
    // Nombre: la RPC lo entrega solo con servicio activo con ese conductor.
    expect(sql, contains("'full_name',case when v_name"));
    expect(sql, contains("d.status not in ('delivered','cancelled')"));
    expect(src, contains("driver['full_name']"));
    // Posición en vivo: se vuelve a leer el perfil cada pocos segundos y la
    // ruta se recalcula con el umbral de 80 m ya existente.
    expect(src, contains('Timer.periodic(\n      const Duration(seconds: 4)'));
    expect(src, contains('_pollDriver'));
    expect(src, contains('_driverLive ?? data'));
    expect(src, contains('_road.request(routeStage, routeFrom, routeTo)'));
    expect(File('lib/road_route.dart').readAsStringSync(),
        contains('.as(LengthUnit.Meter, _askedFrom!, from) < 80'));
    // La lectura de ubicación ya cubría al cliente de un envío activo: no se amplía.
    expect(sql, isNot(contains('create or replace function public.can_read_driver_profile')));
  });
}
