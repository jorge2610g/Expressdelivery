import 'dart:io';

import 'package:expressdelivery/driver_merchant_logo.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('El local sale en pedidos y en envíos de un local, no en los de una persona', () {
    expect(
      driverOfferMerchant({
        'marketplace_order_id': 'o1',
        'merchant_name': 'La Caleta',
        'merchant_image_url': 'https://x.test/logo.webp',
      }),
      (name: 'La Caleta', logoUrl: 'https://x.test/logo.webp'),
    );
    expect(
      driverOfferMerchant({
        'merchant_courier': true,
        'passenger_first_name': 'Donde Marta',
        'passenger_avatar_url': null,
      }),
      (name: 'Donde Marta', logoUrl: null),
    );
    expect(
      driverOfferMerchant({
        'service_mode': 'parcel',
        'passenger_first_name': 'Camila',
        'passenger_avatar_url': 'https://x.test/camila.jpg',
      }),
      isNull,
    );
    // Solo direcciones seguras.
    expect(
      driverOfferMerchant({
        'marketplace_order_id': 'o1',
        'merchant_name': 'La Caleta',
        'merchant_image_url': 'http://x.test/logo.webp',
      })?.logoUrl,
      isNull,
    );
  });

  test('Iniciales del local', () {
    expect(merchantInitials('Donde Marta y Luis'), 'DM');
    expect(merchantInitials('  antojos '), 'A');
    expect(merchantInitials(''), '');
  });

  testWidgets('Sin logo, o si no carga, salen las iniciales', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Row(children: [
        DriverMerchantLogo(name: 'Donde Marta'),
        DriverMerchantLogo(name: 'La Caleta', url: 'https://x.test/no.png'),
      ]),
    ));
    await tester.pumpAndSettle();
    expect(find.text('DM'), findsOneWidget);
    expect(find.text('LC'), findsOneWidget);
    expect(find.byType(Image), findsOneWidget);
  });

  testWidgets('Envío aceptado de un local: pide el logo una sola vez', (tester) async {
    var calls = 0;
    Widget app(Key key) => MaterialApp(
          home: DriverCourierMerchantLogo(
            key: key,
            rideId: 'r-logo',
            name: 'La Caleta',
            fetch: (_) async {
              calls++;
              return 'https://x.test/logo.png';
            },
          ),
        );
    await tester.pumpWidget(app(const Key('a')));
    expect(find.text('LC'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.byType(Image), findsOneWidget);
    await tester.pumpWidget(app(const Key('b')));
    await tester.pumpAndSettle();
    expect(calls, 1);
  });

  test('La solicitud, el servicio, la tarjeta flotante y el aviso usan el logo', () {
    String read(String path) => File(path).readAsStringSync();
    final home = read('lib/video_style_home.dart');
    expect(home, contains('merchant: shop,'));
    expect(home, contains("logoUrl: _info['merchant_image_url']?.toString()"));
    expect(home, contains('DriverCourierMerchantLogo('));
    const kt = 'android_overlay/kotlin/com/express/usuario1';
    expect(read('$kt/FloatingOfferPlugin.kt'), contains('args["merchantLogoUrl"]'));
    expect(read('$kt/ExpressMessagingService.kt'), contains('data["merchant_logo_url"]'));
    expect(read('$kt/FloatingOfferService.kt'), contains('MerchantLogo.into(this, it)'));
    expect(
      RegExp('merchant_logo_url')
          .allMatches(read('supabase/functions/express-push-dispatch/index.ts'))
          .length,
      2,
    );
  });
}
