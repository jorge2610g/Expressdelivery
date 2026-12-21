import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:expressdelivery/driver_floating_offer_data.dart';

/// Pedidos de restaurante a precio fijo, de un repartidor a la vez (2026-12-19).
void main() {
  const order = <String, dynamic>{
    'id': 'd1',
    '_express_delivery': true,
    'marketplace_order_id': 'o1',
    'proposed_fare': 3000,
    'currency': 'CLP',
  };

  test('la tarjeta de un pedido de restaurante nunca muestra «Pedir más»', () {
    final broadcast = driverCounterOfferRules(order);
    expect(broadcast.showCounter, isFalse);
    expect(broadcast.allowed, isFalse);
    final sequential =
        driverCounterOfferRules({...order, 'dispatch_style': 'sequential'});
    expect(sequential.showCounter, isFalse);
    expect(sequential.sequentialFixed, isTrue);
    // Un viaje ofertado normal conserva «Pedir más».
    expect(driverCounterOfferRules({
      'id': 'r1',
      'proposed_fare': 3000,
      'currency': 'CLP',
    }).showCounter, isTrue);
  });

  test('ventana del pedido: precio fijo, turno del servidor y rechazo', () {
    final home = File('lib/video_style_home.dart').readAsStringSync();
    expect(home, contains('final marketplaceOrder = counterRules.marketplaceDelivery;'));
    expect(home, contains(
        'showCounter: !fixedCoupon && !couponFree && !sequentialFixed && !marketplaceOrder'));
    expect(home, contains("'TARIFA DEL PEDIDO'"));
    expect(home, contains('pasa al siguiente repartidor.'));
    expect(home, contains("delivery['fixed_attempt_expires_at']"));
    expect(home, contains('.declineDeliveryFixedDispatch('));
    expect(home, contains('_deliveryViewKey(delivery)'));
  });

  test('los pedidos uno a uno no quedan en «Solicitudes»', () {
    final home = File('lib/video_style_home.dart').readAsStringSync();
    expect(home, contains('List<Map<String, dynamic>> _listableDeliveries('));
    expect(home, contains('_listableDeliveries(data.deliveries).length'));
    expect(home, contains('_listableDeliveries(next.deliveries).length'));
    expect(home, contains("'delivery_request',"));
  });

  test('servicio y migración del reparto uno a uno', () {
    final service = File('lib/services/express_service.dart').readAsStringSync();
    expect(service, contains('my_delivery_fixed_attempts_v1'));
    expect(service, contains('driver_decline_delivery_fixed_dispatch_v1'));
    final sql = File(
            'supabase/migrations/20261219200000_market_pedidos_precio_fijo_uno_a_uno.sql')
        .readAsStringSync();
    expect(sql, contains("'marketplace_fixed_dispatch_enabled'"));
    expect(sql, contains("values ('marketplace_fixed_dispatch_enabled','preview',true)"));
    expect(sql, contains('create table if not exists public.delivery_dispatch_attempts'));
    expect(sql, contains('fixed_dispatch_seconds'));
    expect(sql, contains("raise exception 'Se acabó el tiempo para aceptar este pedido'"));
    expect(sql, contains("d.dispatch_style is distinct from 'sequential' or exists("));
    expect(sql, contains("cron.schedule('delivery-fixed-dispatch-tick', '5 seconds'"));
  });
}
