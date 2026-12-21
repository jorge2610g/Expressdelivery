import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:expressdelivery/market_delivery_code_dialog.dart';

/// Pedido de restaurante: el repartidor confirma antes de retirar y de
/// entregar, y entrega con el código del cliente (2026-12-19).
void main() {
  test('número corto del pedido, el mismo que muestra la tarjeta', () {
    expect(
      restaurantOrderLabel({'marketplace_order_id': '65ca5ef2-eb4e-4ba7'}),
      '#65CA5E',
    );
    expect(restaurantOrderLabel({'id': 'ab'}), '#AB');
    expect(restaurantOrderLabel(const {}), '');
  });

  test('mensajes según la respuesta del servidor al código', () {
    expect(marketDeliveryCodeMessage({'ok': true}), isNull);
    expect(marketDeliveryCodeMessage({'ok': false, 'reason': 'wrong_code'}),
        contains('no coincide'));
    expect(marketDeliveryCodeMessage({'ok': false, 'reason': 'no_code'}),
        contains('«Código de entrega»'));
    expect(marketDeliveryCodeMessage({'ok': false, 'reason': 'too_many'}),
        contains('Espera unos minutos'));
    expect(marketDeliveryCodeMessage(const {}), isNotNull);
  });

  Future<void> openWith(WidgetTester tester,
      Future<void> Function(BuildContext) open) async {
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => open(context),
            child: const Text('abrir'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
  }

  testWidgets('pregunta antes de retirar con el número del pedido',
      (tester) async {
    bool? result;
    await openWith(tester, (context) async {
      result = await confirmRestaurantOrderStep(context,
          orderLabel: '#65CA5E', pickup: true);
    });
    expect(find.text('¿Estás seguro de retirar el pedido #65CA5E?'),
        findsOneWidget);
    await tester.tap(find.text('Volver'));
    await tester.pumpAndSettle();
    expect(result, isFalse);
  });

  testWidgets('pregunta antes de entregar y acepta con «Sí, entregar»',
      (tester) async {
    bool? result;
    await openWith(tester, (context) async {
      result = await confirmRestaurantOrderStep(context,
          orderLabel: '#65CA5E', pickup: false);
    });
    expect(find.text('¿Estás seguro de entregar el pedido #65CA5E?'),
        findsOneWidget);
    await tester.tap(find.text('Sí, entregar'));
    await tester.pumpAndSettle();
    expect(result, isTrue);
  });

  testWidgets('el código incorrecto no entrega y el correcto sí',
      (tester) async {
    bool? result;
    final sent = <String>[];
    await openWith(tester, (context) async {
      result = await showMarketDeliveryCodeDialog(
        context,
        orderLabel: '#65CA5E',
        submit: (code) async {
          sent.add(code);
          return code == '813034'
              ? null
              : marketDeliveryCodeMessage({'ok': false, 'reason': 'wrong_code'});
        },
      );
    });

    // Código incompleto: no se envía.
    await tester.enterText(find.byType(TextField), '123');
    await tester.tap(find.text('Entregar'));
    await tester.pumpAndSettle();
    expect(find.text('El código tiene 6 dígitos.'), findsOneWidget);
    expect(sent, isEmpty);

    await tester.enterText(find.byType(TextField), '000000');
    await tester.tap(find.text('Entregar'));
    await tester.pumpAndSettle();
    expect(find.textContaining('no coincide'), findsOneWidget);
    expect(result, isNull);

    await tester.enterText(find.byType(TextField), '813034');
    await tester.tap(find.text('Entregar'));
    await tester.pumpAndSettle();
    expect(sent, ['000000', '813034']);
    expect(result, isTrue);
  });

  test('la tarjeta del repartidor usa las preguntas y el código', () {
    final home = File('lib/video_style_home.dart').readAsStringSync();
    expect(home, contains('orderLabel: restaurantOrderLabel(d), pickup: true'));
    expect(home, contains('orderLabel: label, pickup: false'));
    expect(home, contains('showMarketDeliveryCodeDialog('));
    expect(home, contains('.marketplaceDriverDeliverWithCode('));
    // La entrega ya no pasa por advance_delivery sin código.
    final delivered = home.substring(
        home.indexOf('Future<void> _restaurantDelivered('),
        home.indexOf('Future<void> _advanceDelivery('));
    expect(delivered, isNot(contains("advanceDelivery(id, 'delivered')")));
  });

  test('servicio y migración del código de entrega', () {
    final service =
        File('lib/services/express_service.dart').readAsStringSync();
    expect(service, contains("'marketplace_driver_deliver_with_code_v1'"));
    final sql = File(
            'supabase/migrations/20261219210000_market_codigo_entrega_repartidor.sql')
        .readAsStringSync();
    expect(sql, contains('create table if not exists public.marketplace_order_delivery_codes'));
    expect(sql, contains('revoke all on public.marketplace_order_delivery_codes from public, anon, authenticated'));
    expect(sql, contains('create or replace function public.marketplace_driver_deliver_with_code_v1('));
    expect(sql, contains("'reason','wrong_code'"));
    expect(sql, contains("'reason','too_many'"));
    // Código fijo: si ya existe, se devuelve el mismo.
    expect(sql, contains("return jsonb_build_object('kind',v_kind,'code',v_saved,'order_id',p_order_id);"));
  });
}
