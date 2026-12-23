import 'dart:convert';
import 'dart:io';

import 'package:expressdelivery/express_delivery_v2_page.dart';
import 'package:expressdelivery/local_store_link.dart';
import 'package:expressdelivery/local_store_page.dart';
import 'package:expressdelivery/restaurant_store_link.dart';
import 'package:expressdelivery/services/express_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _store = {
  'id': 'm1',
  'name': 'Pizza Tattu',
  'zone_id': 'z1',
  'category_key': 'restaurants',
  'country_code': 'CL',
  'currency_code': 'CLP',
};
const _food = {
  'id': 'p1',
  'merchant_id': 'm1',
  'merchant_name': 'Pizza Tattu',
  'name': 'Pizza familiar',
  'price': 9900,
  'effective_price': 9900,
  'currency_code': 'CLP',
  'section_name': 'Menú',
};

class _Fake implements ExpressService {
  List<String?> homes = [];

  @override
  Future<Map<String, dynamic>> marketplaceMerchantDetailV2(String id) async => {
    'merchant': {..._store, 'rating': 4.8, 'delivery_fee': 2000},
    'products': [_food],
  };

  @override
  Future<Map<String, dynamic>> marketplaceHomeV2({
    String? zoneId,
    double? latitude,
    double? longitude,
    String? addressId,
  }) async {
    homes.add(zoneId);
    return {
      'enabled': true,
      'zone': {'id': 'z1', 'country_code': 'CL'},
      'merchants': [
        _store,
        {'id': 'm2', 'name': 'Otro local'},
      ],
    };
  }

  @override
  Future<List<Map<String, dynamic>>> activeServices() async => [
    for (final name in ['Pizza Tattu', 'Otro local'])
      {
        'kind': 'order',
        'id': name,
        'service': 'restaurants',
        'status': 'preparing',
        'payment_status': 'paid',
        'label': name,
      },
  ];

  @override
  Future<List<Map<String, dynamic>>> marketplaceMyOrdersV2({
    String? countryCode,
    int limit = 80,
  }) async => [
    for (final (id, name) in [('m1', 'Pizza Tattu'), ('m2', 'Otro local')])
      {
        'id': id,
        'merchant_id': id,
        'merchant_name': name,
        'status': 'delivered',
        'total_amount': 5000,
        'reviewed': true,
      },
  ];

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError(
    invocation.memberName.toString(),
  );
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'http://127.0.0.1:1',
      publishableKey: 'test',
      debug: false,
      authOptions: const FlutterAuthClientOptions(autoRefreshToken: false),
    );
  });

  final cart = jsonEncode([
    DeliveryCartItem(
      product: _food,
      modifierIds: const ['x'],
      modifiers: const [
        {'id': 'x', 'name': 'Borde de queso'},
      ],
      note: 'sin cebolla',
      quantity: 2,
      unitPrice: 9900,
    ).toJson(),
  ]);

  Widget app(
    _Fake fake, {
    String? user,
    String initialCart = '',
    Map<String, dynamic>? store = _store,
    Future<bool> Function(BuildContext)? beforeCart,
  }) => MaterialApp(
    home: LocalStorePage(
      slug: 'pizza-tattu',
      userId: user,
      initialCart: initialCart,
      service: fake,
      loadStore: (_) async => store,
      authPage: (_) => const Scaffold(body: Center(child: Text('INGRESO'))),
      gate: (child) => child,
      onSignOut: () async {},
      beforeCart: beforeCart,
    ),
  );

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 60));
  }

  test('enlace del local', () {
    String? slug(String url) => localStoreSlugFromUri(Uri.parse(url));
    const web = 'https://expressviajes.online';
    expect(slug('$web/local/pizza-tattu'), 'pizza-tattu');
    expect(slug('$web/local/Pizza-Tattu/?a=1'), 'pizza-tattu');
    expect(slug('$web/?local=pizza-tattu&code=1'), 'pizza-tattu');
    for (final other in [
      '/', '/local', '/local/a/b', '/local/<x>', '/restaurantes/?local=a',
      '/registro/conductor', '/?trip_share=ab',
    ]) {
      expect(slug('$web$other'), isNull, reason: other);
    }
    expect(localStoreUrl('pizza-tattu'), '$web/local/pizza-tattu');
    expect(isAuthReturnUri(Uri.parse('$web/?code=1')), isTrue);
    expect(isAuthReturnUri(Uri.parse('$web/')), isFalse);
  });

  test('el carrito sobrevive a la salida a Google', () {
    final item = deliveryCartFromJson(cart).single;
    expect(item.toRpc(), {
      'product_id': 'p1',
      'quantity': 2,
      'modifier_ids': ['x'],
      'note': 'sin cebolla',
    });
    expect(item.total, 19800);
    expect(deliveryCartFromJson('roto'), isEmpty);
    expect(deliveryCartFromJson(''), isEmpty);
  });

  for (final width in [360.0, 1280.0]) {
    testWidgets('sin sesión: ve el menú y al pedir entra ($width)', (tester) async {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final fake = _Fake();
      await tester.pumpWidget(app(fake, initialCart: cart));
      await settle(tester);
      expect(find.text('Pizza familiar'), findsOneWidget);
      expect(find.byTooltip('Volver'), findsNothing);
      expect(find.textContaining('Otro local'), findsNothing);
      await tester.tap(find.textContaining('Ver carrito'));
      await settle(tester);
      expect(find.text('INGRESO'), findsOneWidget);
      expect(fake.homes, isEmpty);
      // Vuelve al menú sin perder el carrito.
      await tester.tap(find.byTooltip('Volver al menú'));
      await settle(tester);
      expect(find.text('Ver carrito · 2'), findsOneWidget);
      // Al entrar sigue en el mismo local, con su carrito.
      await tester.pumpWidget(app(fake, user: 'u1'));
      await settle(tester);
      expect(find.text('INGRESO'), findsNothing);
      expect(find.text('Ver carrito · 2'), findsOneWidget);
      await close(tester);
    });
  }

  testWidgets('con sesión: pide en la ciudad del local y ve solo lo suyo', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final fake = _Fake();
    var phone = false;
    await tester.pumpWidget(
      app(
        fake,
        user: 'u1',
        initialCart: cart,
        beforeCart: (_) async => phone,
      ),
    );
    await settle(tester);
    expect(find.text('Preparando tu pedido'), findsOneWidget);
    expect(find.textContaining('Otro local'), findsNothing);
    // Sin teléfono de contacto no sigue.
    await tester.tap(find.text('Ver carrito · 2'));
    await settle(tester);
    expect(find.text('Carrito'), findsNothing);
    phone = true;
    await tester.tap(find.text('Ver carrito · 2'));
    await settle(tester);
    expect(find.text('Carrito'), findsOneWidget);
    expect(fake.homes, everyElement('z1'));
    Navigator.of(tester.element(find.text('Carrito'))).pop();
    await settle(tester);
    await tester.tap(find.byTooltip('Mi cuenta'));
    await settle(tester);
    await tester.tap(find.text('Mis pedidos'));
    await settle(tester);
    expect(find.text('Pizza Tattu'), findsOneWidget);
    expect(find.text('Otro local'), findsNothing);
    await close(tester);
  });

  testWidgets('local que no está publicado', (tester) async {
    await tester.pumpWidget(app(_Fake(), store: null));
    await settle(tester);
    expect(find.text('Este local no está disponible por ahora'), findsOneWidget);
    expect(find.text('Iniciar sesión'), findsOneWidget);
    await close(tester);
  });

  for (final open in [true, false]) {
    testWidgets('panel: Compartir mi menú (publicado: $open)', (tester) async {
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StoreShareButton(
              merchantId: 'm1',
              debugLink: {
                'slug': 'pizza-tattu',
                'name': 'Pizza Tattu',
                'open': open,
              },
            ),
          ),
        ),
      );
      await tester.tap(find.text('Compartir mi menú'));
      await tester.pumpAndSettle();
      expect(find.text('expressviajes.online/local/pizza-tattu'), findsOneWidget);
      expect(find.text('Enviar por WhatsApp'), findsOneWidget);
      expect(
        find.textContaining('todavía no está publicado'),
        open ? findsNothing : findsOneWidget,
      );
    });
  }

  test('el servidor solo muestra sin sesión locales publicados', () {
    final sql = File(
      'supabase/migrations/20261224120000_menu_propio_por_enlace.sql',
    ).readAsStringSync();
    expect(sql, contains("marketplace_store_open_v1(%s,'production')"));
    expect(sql, isNot(contains('marketplace_create_order')));
    // Pedir, cotizar y ver direcciones sigue exigiendo cuenta.
    expect(RegExp('to anon').allMatches(sql).length, 3);
  });
}
