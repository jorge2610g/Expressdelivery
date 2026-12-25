import 'dart:io';

import 'package:expressdelivery/restaurant_courier_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final sql = File('supabase/migrations/20261226080000_envios_para_empresas.sql')
      .readAsStringSync();

  test('el precio por distancia cotiza Envíos a precio fijo, no auto', () {
    expect(sql, contains("then 'parcel_moto' else 'parcel' end"));
    expect(sql, contains("p_channel, p_dest_lat, p_dest_lng, 'fixed')"));
    expect(sql, isNot(contains("quote_internal('economy'")));
    // La tarifa fija del local se sigue resolviendo antes.
    expect(sql.indexOf("m.courier_pricing = 'flat'"),
        lessThan(sql.indexOf('v_service := case')));
  });

  test('«Empresas de envíos» nace oculta para los clientes', () {
    expect(sql, contains(
        "values ('companies', 'Empresas de envíos', 'local_shipping', true, false, false, 70)"));
    expect(sql, contains('on conflict (category_key) do nothing'));
  });

  test('la notificación avisa lo mismo que la app antes de aceptar', () {
    final fn = File('supabase/functions/express-push-dispatch/index.ts').readAsStringSync();
    expect(fn, contains('merchant_courier,merchant_service_type,merchant_order_amount'));
    expect(fn, contains('" al recoger. No cobres al cliente."'));
    expect(fn, contains('" al local al recoger. Al entregar cobras "'));
  });

  Future<void> show(WidgetTester tester, String category) async {
    tester.view.physicalSize = const Size(1280, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: RestaurantCourierPage(
          key: ValueKey(category),
          merchantId: 'm1',
          debugProfile: {
            'name': 'Envíos Beni',
            'category_key': category,
            'latitude': -14.83,
            'longitude': -64.9,
            'country_code': 'BO',
            'currency': 'BOB',
            'courier_pricing': 'zone',
          },
          debugQuote: const {'km': 2.0, 'min': 6, 'fee': 12},
        ),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 100));
  }

  testWidgets('el formulario de una empresa habla de paquete y destinatario', (tester) async {
    await show(tester, 'companies');
    expect(find.text('Datos del destinatario'), findsOneWidget);
    expect(find.text('Teléfono de la empresa *'), findsOneWidget);
    expect(find.text('Cobra paquete + delivery'), findsOneWidget);
    expect(find.textContaining(RegExp('restaurante|pedido|cliente', caseSensitive: false)),
        findsNothing);
  });

  testWidgets('el de un restaurante queda igual', (tester) async {
    await show(tester, 'restaurants');
    expect(find.text('Datos del cliente'), findsOneWidget);
    expect(find.text('Teléfono del restaurante *'), findsOneWidget);
    expect(find.text('Cobra pedido + delivery'), findsOneWidget);
  });
}
