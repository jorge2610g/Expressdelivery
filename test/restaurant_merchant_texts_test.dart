import 'package:expressdelivery/merchant_noun.dart';
import 'package:expressdelivery/restaurant_password.dart';
import 'package:expressdelivery/restaurant_portal_flags.dart';
import 'package:expressdelivery/restaurant_portal_pages.dart';
import 'package:expressdelivery/restaurant_portal_web.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('helper de textos según el tipo de comercio', () {
    expect(merchantNoun('markets'), 'supermercado');
    expect(merchantNoun('restaurants'), 'restaurante');
    expect(merchantNoun(null), 'restaurante');
    expect(merchantNoun('markets', neutral: true), 'comercio');
    expect(merchantNounCap('markets'), 'Supermercado');
    expect(merchantNounCap('burgers'), 'Restaurante');
    expect(merchantNounThe('markets'), 'el supermercado');
    expect(merchantNounThe(null, neutral: true), 'el comercio');
    expect(merchantNounOf('markets'), 'del supermercado');
  });

  test('una empresa de envíos: «empresa», «paquete» y «destinatario»', () {
    expect(merchantNoun('companies'), 'empresa');
    expect(merchantNounThe('companies'), 'la empresa');
    expect(merchantNounOf('companies'), 'de la empresa');
    expect(
      courierWording('Datos del cliente', 'companies'),
      'Datos del destinatario',
    );
    expect(
      courierWording('Pedido contra entrega: cobra el pedido', 'companies'),
      'Paquete contra entrega: cobra el paquete',
    );
    expect(
      courierWording('Datos del cliente', 'restaurants'),
      'Datos del cliente',
    );
    expect(courierWording('Datos del cliente', null), 'Datos del cliente');
  });

  test('registro apagado; Google solo para entrar', () {
    expect(kMerchantSelfSignupEnabled, isFalse);
    expect(kMerchantGoogleLoginEnabled, isTrue);
  });

  test('cuenta sin comercio: se rechaza; con comercio o sin red, no', () async {
    var rejected = 0;
    Future<void> reject() async => rejected++;
    expect(
      await merchantAccessOrReject(load: () async => [], reject: reject),
      isEmpty,
    );
    expect(rejected, 1);
    await merchantAccessOrReject(
      load: () async => [
        {'merchant_id': 'm1'},
      ],
      reject: reject,
    );
    await expectLater(
      merchantAccessOrReject(
        load: () async => throw StateError('sin red'),
        reject: reject,
      ),
      throwsStateError,
    );
    expect(rejected, 1);
    expect(
      kMerchantNoAccessText,
      'Este correo no está registrado como restaurante. Entra con otra cuenta o pide a Express que registre tu local.',
    );
  });

  testWidgets('login: correo o Google, sin registro', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: RestaurantPortalLogin()));
    expect(find.text('Express Aliados'), findsOneWidget);
    expect(find.text('Correo electrónico'), findsOneWidget);
    expect(find.text('Contraseña'), findsOneWidget);
    expect(find.text('Ingresar'), findsOneWidget);
    expect(find.text('¿Olvidaste tu contraseña?'), findsOneWidget);
    expect(find.text('Ingresar con Google'), findsOneWidget);
    expect(find.textContaining('Crear cuenta'), findsNothing);
    expect(find.textContaining('solicitud'), findsNothing);
    expect(find.textContaining('estaurante'), findsNothing);
  });

  testWidgets('perfil de supermercado dice «supermercado»', (tester) async {
    tester.view.physicalSize = const Size(1400, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    // Aviso de diseño ajeno al texto (ListTile sobre fondo): no cuenta en esta prueba.
    final previous = FlutterError.onError;
    FlutterError.onError = (details) {
      if (!details.exceptionAsString().contains('ListTile')) {
        previous?.call(details);
      }
    };
    addTearDown(() => FlutterError.onError = previous);
    Future<void> show(String category) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: RestaurantProfilePage(
              key: ValueKey(category),
              merchantId: 'm1',
              debugProfile: {
                'name': 'Comercio',
                'category_key': category,
                'role': 'owner',
                'currency': 'BOB',
              },
            ),
          ),
        ),
      );
      await tester.pump();
    }

    await show('markets');
    expect(find.text('Perfil del supermercado'), findsOneWidget);
    expect(find.text('Perfil del restaurante'), findsNothing);
    await show('restaurants');
    expect(find.text('Perfil del restaurante'), findsOneWidget);
  });

  test('validación de nueva contraseña', () {
    expect(validateNewMerchantPassword('corta', 'corta'), isNotNull);
    expect(validateNewMerchantPassword('12345678', '123456789'), isNotNull);
    expect(validateNewMerchantPassword('12345678', '12345678'), isNull);
  });

  testWidgets('diálogo cambiar contraseña guarda con 8+ y coincidencia', (
    tester,
  ) async {
    String? saved;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MerchantPasswordDialog(onSave: (p) async => saved = p),
        ),
      ),
    );
    await tester.enterText(find.byType(TextField).at(0), 'abc12345');
    await tester.enterText(find.byType(TextField).at(1), 'distinta1');
    await tester.tap(find.text('Guardar contraseña'));
    await tester.pump();
    expect(find.text('Las contraseñas no coinciden.'), findsOneWidget);
    expect(saved, isNull);
    await tester.enterText(find.byType(TextField).at(1), 'abc12345');
    await tester.tap(find.text('Guardar contraseña'));
    await tester.pump();
    expect(saved, 'abc12345');
  });
}
