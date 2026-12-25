import 'dart:io';

import 'package:expressdelivery/delivery_photo_card.dart';
import 'package:expressdelivery/marketplace_merchant_page.dart';
import 'package:expressdelivery/restaurant_courier_page.dart' show DeliveryProof;
import 'package:expressdelivery/services/express_service.dart';
import 'package:expressdelivery/shipping_detail.dart' show ShipmentPhotoDialog;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _Service implements ExpressService {
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

void main() {
  final sql = File('supabase/migrations/20261228080000_fotos_de_pedidos.sql')
      .readAsStringSync();

  String fn(String name) {
    final start = sql.indexOf('create or replace function public.$name(');
    expect(start, isNonNegative, reason: name);
    final next = sql.indexOf('create or replace function', start + 10);
    return sql.substring(start, next < 0 ? sql.length : next);
  }

  test('la tabla de fotos de pedidos no se lee ni se escribe directo', () {
    expect(sql, contains(
        'alter table public.marketplace_order_photos enable row level security;'));
    expect(sql, contains(
        'revoke all on table public.marketplace_order_photos from public, anon, authenticated;'));
    expect(sql, isNot(contains('create policy')));
  });

  test('solo el repartidor de la entrega guarda, en su etapa y con su archivo', () {
    final body = fn('driver_order_photo_v1');
    expect(body, contains('v_delivery.courier_id is distinct from auth.uid()'));
    expect(body, contains('not public.is_account_active()'));
    expect(body, contains('for update;'));
    expect(body, contains('v_delivery.marketplace_order_id is null'));
    expect(body, contains("v_delivery.status <> 'accepted'"));
    expect(body, contains("v_delivery.status in ('picked_up', 'in_transit')"));
    expect(body, contains("interval '30 minutes'"));
    expect(body, contains("'/order-proof/' || p_delivery_id::text"));
    expect(body, contains("o.bucket_id = 'parcel-evidence'"));
    expect(body, contains('(v_path is not null or delivery_path is null)'));
    expect(body, contains('from public, anon;'));
  });

  test('cliente y local: solo la de entrega, entregado; el panel, las dos', () {
    final mine = fn('marketplace_order_delivery_photo_v1');
    expect(mine, contains("v_order.status = 'delivered'"));
    expect(mine, contains('v_order.customer_id = auth.uid()'));
    expect(mine, contains("case when v_local then jsonb_build_object('skip_reason'"));
    expect(mine, contains("raise exception 'No autorizado'"));
    expect(mine, isNot(contains('pickup')));

    final admin = fn('admin_order_photos_v1');
    expect(admin, contains('admin_assert_environment'));
    expect(admin, contains('shipment_photo_admin_ok_internal'));
    expect(admin, contains("v_order.status in ('delivered', 'cancelled')"));
    expect(admin, contains("'driver_name'"));

    final read = fn('shipment_photo_readable_v1');
    expect(read, contains('public.marketplace_order_photos op'));
    expect(read, contains("op.delivery_path = p_path and o.status = 'delivered'"));
    // Lo de envíos sigue como estaba.
    final before = File(
            'supabase/migrations/20261227080000_fotos_repartidor_de_restaurante.sql')
        .readAsStringSync();
    final old = before.substring(
        before.indexOf('  select exists (\n    select 1 from public.shipment_photos sp'),
        before.indexOf(r'$$;', before.indexOf('function public.shipment_photo_readable_v1(')));
    expect(read, contains(old.trimRight()));
  });

  test('el repartidor toma la de recogida antes de avanzar y la de entrega antes del código', () {
    final home = File('lib/video_style_home.dart').readAsStringSync();
    final picked = home.substring(home.indexOf('Future<bool> _restaurantPickedUp('),
        home.indexOf('Future<bool> _restaurantDeliveryPhoto('));
    expect(picked.indexOf('captureDriverOrderPhoto('),
        lessThan(picked.indexOf("advanceDelivery(id, 'picked_up')")));
    final photo = home.substring(home.indexOf('Future<bool> _restaurantDeliveryPhoto('),
        home.indexOf('Future<void> _restaurantDelivered('));
    // Una sola vez por pedido, aunque el código falle.
    expect(photo, contains('if (orderDeliveryPhotoTaken.contains(id)) return true;'));
    expect(home.indexOf('await widget.onDeliveryPhoto()'),
        lessThan(home.indexOf('showMarketDeliveryCodeDialog(')));
    final done = home.substring(home.indexOf('Future<void> _restaurantDelivered('),
        home.indexOf('Future<void> _advanceDelivery('));
    expect(done, contains('retryShipmentPhoto(sendPhotoLater)'));
    final service = File('lib/services/express_service.dart').readAsStringSync();
    expect(service, contains("'driver_order_photo_v1'"));
    expect(service, contains("_uploadProofPhoto('order-proof', deliveryId"));
  });

  test('el pedido entregado muestra la foto al cliente, también desde el historial', () {
    final card = DeliveryPhotoCard.order('p1');
    expect(card.caption, 'Así se entregó tu pedido');
    expect(DeliveryPhotoCard.trip('t1').caption, 'Así se entregó tu paquete');
    // El historial abre este mismo seguimiento.
    final tracking = File('lib/express_delivery_v2_page.dart').readAsStringSync();
    expect(tracking, contains(
        "if (status == 'delivered')\n                  DeliveryPhotoCard.order(widget.orderId),"));
    expect(File('lib/marketplace_checkout_page.dart').readAsStringSync(),
        contains('DeliveryPhotoCard.order(widget.orderId)'));
  });

  Future<List<String>> local(WidgetTester tester, String status,
      Map<String, dynamic>? photo) async {
    tester.view.physicalSize = const Size(900, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final asked = <String>[];
    await tester.pumpWidget(MaterialApp(
      home: MarketplaceMerchantOrderPage(
        service: _Service(),
        orderId: 'a1b2c3d4-0000',
        debugDetail: {
          'order': {'status': status, 'currency_code': 'CLP'}
        },
        debugPayments: const {},
        debugPhoto: photo,
        proofUrl: (path) async {
          asked.add(path);
          return 'https://x.invalid/entrega.jpg';
        },
      ),
    ));
    await tester.pumpAndSettle();
    tester.takeException();
    return asked;
  }

  testWidgets('local: foto de la entrega con hora y en grande', (tester) async {
    final asked = await local(tester, 'delivered',
        {'path': 'd/order-proof/e-delivery.jpg', 'at': '2026-12-24T15:36:00'});
    expect(asked, ['d/order-proof/e-delivery.jpg']);
    expect(find.text('Foto de la entrega · 2026-12-24 15:36'), findsOneWidget);
    await tester.tap(find.descendant(
        of: find.byType(DeliveryProof), matching: find.byType(Image)));
    await tester.pumpAndSettle();
    tester.takeException();
    expect(find.byType(ShipmentPhotoDialog), findsOneWidget);
  });

  testWidgets('local: sin foto se dice el motivo; sin entregar no hay nada', (tester) async {
    await local(tester, 'delivered',
        {'path': null, 'at': null, 'skip_reason': 'La cámara no funciona'});
    expect(find.text('Sin foto: La cámara no funciona'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    final asked = await local(tester, 'delivering',
        {'path': 'd/order-proof/e-delivery.jpg', 'at': null});
    expect(find.byType(DeliveryProof), findsNothing);
    expect(asked, isEmpty);
  });
}
