import 'dart:io';

import 'package:expressdelivery/services/express_service.dart';
import 'package:expressdelivery/trip_contact_options.dart';
import 'package:expressdelivery/voice_call_error_message.dart';
import 'package:expressdelivery/widgets/express_active_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _Fake implements ExpressService {
  _Fake(this.userId);

  @override
  final String userId;

  int configLoads = 0;

  @override
  Future<Map<String, dynamic>> runtimeConfig({bool forceRefresh = false}) async {
    configLoads++;
    return {
      'settings': {'call_normal_enabled': false, 'zego_calls_enabled': false}
    };
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('el cliente llama solo cuando el repartidor ya lleva el pedido', () {
    for (final status in ['pending', 'searching', 'accepted', 'driver_assigned',
        'ready', 'delivered', 'cancelled', null]) {
      expect(customerCanCallCourier(status), isFalse, reason: '$status');
    }
    for (final status in ['picked_up', 'in_transit', 'delivering']) {
      expect(customerCanCallCourier(status), isTrue, reason: status);
    }
  });

  test('viajes y envíos (trips) no cambian', () {
    const on = TripContactSwitches(internet: true, phone: true, whatsapp: true);
    for (final status in ['driver_assigned', 'driver_arriving', 'driver_waiting']) {
      for (final parcel in [false, true]) {
        expect(
            tripContactButtonVisible(
                switches: on, status: status, isParcel: parcel),
            isTrue);
      }
    }
  });

  Future<_Fake> call(WidgetTester tester,
      {required String userId, required String? status}) async {
    final service = _Fake(userId);
    late BuildContext context;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(builder: (c) {
      context = c;
      return const SizedBox();
    }))));
    await openDeliveryContact(
      context: context,
      service: service,
      deliveryId: 'd1',
      customerId: 'cliente',
      courierId: 'repartidor',
      asDriver: userId == 'repartidor',
      loadStatus: () async => status,
    );
    await tester.pump();
    return service;
  }

  testWidgets('pantalla vieja: el cliente ve el motivo y no se abre la llamada',
      (tester) async {
    final service = await call(tester, userId: 'cliente', status: 'accepted');
    expect(find.text(customerCallTooEarlyMessage), findsOneWidget);
    expect(service.configLoads, 0);
  });

  testWidgets('con el pedido en camino el cliente sigue como siempre', (tester) async {
    final service = await call(tester, userId: 'cliente', status: 'in_transit');
    expect(find.text(customerCallTooEarlyMessage), findsNothing);
    expect(service.configLoads, 1);
  });

  testWidgets('el repartidor llama siempre', (tester) async {
    final service = await call(tester, userId: 'repartidor', status: 'accepted');
    expect(find.text(customerCallTooEarlyMessage), findsNothing);
    expect(service.configLoads, 1);
  });

  testWidgets('tarjeta del cliente: sin «Llamar» (ni gris) y con «Chat»', (tester) async {
    for (final canCall in [false, true]) {
      await tester.pumpWidget(MaterialApp(
          home: Scaffold(
              body: ExpressActiveCard(
        icon: Icons.local_shipping_rounded,
        title: 'Repartidor',
        subtitle: 'Asignado',
        hideUnavailableActions: true,
        onMap: () {},
        onChat: () {},
        onCall: canCall ? () {} : null,
      ))));
      expect(find.text('Chat'), findsOneWidget);
      expect(find.text('Llamar'), canCall ? findsOneWidget : findsNothing);
    }
  });

  test('las pantallas del cliente usan la regla y el repartidor no', () {
    final page = File('lib/express_delivery_v2_page.dart').readAsStringSync();
    final card = page.substring(page.indexOf('Widget _trackingActiveCard('),
        page.indexOf("label: 'Chat local'"));
    expect(card, contains('customerCanCallCourier(status))'));
    final home = File('lib/video_style_home.dart').readAsStringSync();
    expect('customerCanCallCourier('.allMatches(home).length, 1);
    final voice = File('lib/private_voice_call.dart').readAsStringSync();
    expect(voice, contains("contains('customer_call_too_early')"));
    expect(expressVoiceCallMessage(StateError('customer_call_too_early')),
        customerCallTooEarlyMessage);
  });

  test('servidor: rechaza antes de la espera y de crear la llamada', () {
    final fn = File('supabase/functions/zego-call/index.ts').readAsStringSync();
    expect(fn,
        contains("const customerCallDeliveryStatuses = new Set(['picked_up', 'in_transit']);"));
    final prepare = fn.substring(fn.indexOf("if (action === 'prepare') {"));
    final block = prepare.indexOf("code: 'customer_call_too_early'");
    expect(block, greaterThan(0));
    expect(prepare.substring(0, block),
        contains('callerIsPassenger && !customerCallDeliveryStatuses.has('));
    expect(block, lessThan(prepare.indexOf('enforceCallCooldown(')));
    expect(block, lessThan(prepare.indexOf(".from('private_voice_calls')")));
    expect(block, lessThan(prepare.indexOf('streamPost(')));
    expect(prepare, contains(customerCallTooEarlyMessage.substring(0, 40)));
  });

  test('migración: el teléfono solo cambia para el cliente y conserva permisos', () {
    final sql = File(
            'supabase/migrations/20261231090000_llamada_del_cliente_en_camino.sql')
        .readAsStringSync();
    expect(
        sql,
        contains("if v_uid = v_delivery.customer_id and v_delivery.status not in "
            "('picked_up','in_transit') then"));
    expect(sql, contains("raise exception '$customerCallTooEarlyMessage';"));
    expect(sql, contains('security definer'));
    expect(sql, contains('revoke all on function public.delivery_counterpart_phone(uuid) from public, anon;'));
    expect(sql, contains('grant execute on function public.delivery_counterpart_phone(uuid) to authenticated;'));
  });
}
