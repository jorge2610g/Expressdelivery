import 'dart:io';

import 'package:expressdelivery/express_delivery_v2_page.dart';
import 'package:expressdelivery/services/express_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _zone = {
  'id': 'z1',
  'city': 'Iquique',
  'country': 'Chile',
  'country_code': 'CL',
};
const _casa = {
  'id': 'a1',
  'label': 'Casa',
  'address': 'Calle Bolívar 471, Iquique',
  'latitude': -20.21,
  'longitude': -70.15,
  'zone_id': 'z1',
  'country_code': 'CL',
};
const _lejos = {
  'id': 'a2',
  'label': 'Trabajo',
  'address': 'Avenida 6 de Agosto 100, Trinidad',
  'zone_id': 'z2',
  'zone_city': 'Trinidad',
  'country_code': 'BO',
};

Map<String, dynamic> _shop(String id, String name, double rating) => {
  'id': id,
  'name': name,
  'description': 'Comida casera',
  'rating': rating,
  'eta_min_minutes': 20,
  'eta_max_minutes': 35,
  'delivery_fee': id == 'm2' ? 0 : 1500,
  'free_delivery': id == 'm2',
  'currency_code': 'CLP',
  'plus_enabled': id == 'm1',
  'tag_keys': id == 'm1' ? ['pizza'] : ['sushi'],
};

Map<String, dynamic> _food(
  String id,
  String shop,
  String name, {
  num price = 5000,
  num? now,
  int sold = 0,
  bool options = false,
}) => {
  'id': id,
  'merchant_id': shop,
  'merchant_name': shop == 'm1' ? 'Pizza Tattu' : 'Sushi Mar',
  'name': name,
  'price': price,
  'effective_price': now ?? price,
  'currency_code': 'CLP',
  'has_options': options,
  'sold_recent': sold,
  'tags': <String>[],
};

Map<String, dynamic> _order(String id, String shop, String service) => {
  'kind': 'order',
  'id': id,
  'service': service,
  'status': 'confirmed',
  'payment_status': 'paid',
  'label': shop,
};

class FakeMarket implements ExpressService {
  FakeMarket({this.full = true, this.insideZone = true});
  final bool full;
  bool insideZone;
  bool available = true;
  List<Map<String, dynamic>> active = [];
  int activeCalls = 0;
  final List<String?> askedZones = [];
  final List<String?> asked = [];

  @override
  Future<Map<String, dynamic>> zoneContext({
    required double latitude,
    required double longitude,
    String audience = 'passenger',
    bool persistZone = true,
  }) async => {
    'inside_coverage': true,
    'zone': {'id': insideZone ? 'z1' : 'z2'},
  };

  @override
  Future<Map<String, dynamic>> marketplaceHomeV2({
    String? zoneId,
    double? latitude,
    double? longitude,
    String? addressId,
  }) async {
    asked.add(addressId);
    askedZones.add(zoneId);
    if (!available) return {'enabled': false, 'reason': 'zone_unavailable'};
    return {
      'enabled': true,
      'zone': _zone,
      'categories': [
        {'category_key': 'restaurants', 'name': 'Restaurantes'},
        {'category_key': 'markets', 'name': 'Supermercado'},
      ],
      'merchants': [_shop('m1', 'Pizza Tattu', 4.8)],
      'addresses': [_casa, _lejos],
      'selected_address': addressId == null || addressId == 'a1' ? _casa : null,
      'available_coupons': full
          ? [
              {
                'discount_type': 'fixed',
                'discount_value': 2000,
                'min_order': 8000,
              },
            ]
          : [],
    };
  }

  @override
  Future<List<Map<String, dynamic>>> activeServices() async {
    activeCalls++;
    return active;
  }

  @override
  Future<List<Map<String, dynamic>>> marketplaceAvailableZones() async => [
    _zone,
    {'id': 'z2', 'city': 'Trinidad', 'country': 'Bolivia', 'country_code': 'BO'},
  ];

  @override
  Future<Map<String, dynamic>> marketplaceServiceCoverV1({
    required String categoryKey,
    String? zoneId,
  }) async => {
    'enabled': true,
    'top_period': 'week',
    'categories': [
      {'tag_key': 'pizza', 'name': 'Pizza'},
      {'tag_key': 'sushi', 'name': 'Sushi'},
    ],
    'banners': full
        ? [
            {
              'id': 'b1',
              'title': 'Pizza familiar con 20% menos',
              'merchant_id': 'm1',
              'merchant_name': 'Pizza Tattu',
            },
          ]
        : [],
    'merchants': [
      _shop('m1', 'Pizza Tattu', 4.8),
      if (full) _shop('m2', 'Sushi Mar', 4.9),
    ],
    'featured_products': [
      _food('p1', 'm1', 'Pizza familiar', now: full ? 4000 : null, sold: full ? 5 : 0),
      if (full) _food('p2', 'm2', 'Roll de salmón', sold: 3),
      if (full) _food('p3', 'm1', 'Pizza a tu gusto', options: true, sold: 1),
    ],
  };

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      Future<Map<String, dynamic>>.error(StateError('sin datos'));
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'http://127.0.0.1:1',
      anonKey: 'prueba',
      authOptions: const FlutterAuthClientOptions(autoRefreshToken: false),
    );
  });

  Future<SharedMarketCart> open(
    WidgetTester tester,
    FakeMarket service, {
    String category = 'restaurants',
    double width = 390,
    double scale = 1,
    bool located = true,
    SharedMarketCart? shared,
    double latitude = -20.2,
    bool showInProgress = false,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 4000);
    addTearDown(tester.view.reset);
    final cart = shared ?? SharedMarketCart();
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: ExpressDeliveryV2Page(
          service: service,
          latitude: located ? latitude : null,
          longitude: located ? -70.1 : null,
          initialCategoryKey: category,
          embeddedInServiceBar: true,
          sharedCart: cart,
          showInProgress: showInProgress,
        ),
      ),
    );
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    return cart;
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 60));
  }

  // Si la portada ya no existe al cerrar la pantalla de encima, no falla.
  for (final (name, target) in [
    ('el local', find.text('Todos los restaurantes')),
    ('el producto', find.text('Pizza familiar')),
  ]) {
    testWidgets('cerrar $name sin la portada montada no falla', (tester) async {
      await open(tester, FakeMarket());
      final page = find.byType(ExpressDeliveryV2Page);
      final home = ModalRoute.of(tester.element(page))!;
      final navigator = Navigator.of(tester.element(page));
      await tester.tap(
        name == 'el local' ? find.text('Sushi Mar').last : target.first,
      );
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      expect(home.isCurrent, isFalse);
      navigator.removeRoute(home);
      await tester.pump();
      navigator.pop();
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      expect(tester.takeException(), isNull);
      await close(tester);
    });
  }

  testWidgets('portada de Restaurante con todas sus partes', (tester) async {
    await open(tester, FakeMarket());
    expect(tester.takeException(), isNull);
    for (final text in [
      'Restaurante',
      'Buscar en Restaurante',
      'Pizza familiar con 20% menos',
      'Anuncio',
      'Los mejores restaurantes',
      'Descuentos de hoy',
      'Tienes un cupón de \$ 2.000',
      'Los más pedidos',
      'Lo que más se pidió esta semana',
      'Todos los restaurantes',
      '2 disponibles',
      '−20%',
    ]) {
      expect(find.text(text), findsOneWidget, reason: text);
    }
    await close(tester);
  });

  testWidgets('sin Viajes ni Envíos la portada muestra los pedidos en curso', (
    tester,
  ) async {
    final service = FakeMarket()
      ..active = [
        _order('o1', 'Pizza Tattu', 'restaurants'),
        _order('o2', 'Súper Central', 'markets'),
        {'kind': 'ride', 'id': 'r1', 'service': 'ride', 'status': 'searching'},
      ];
    await open(tester, service, showInProgress: true);
    expect(tester.takeException(), isNull);
    expect(find.text('2 pedidos en curso'), findsOneWidget);
    expect(find.text('Esperando al local'), findsWidgets);
    expect(
      tester.getTopLeft(find.text('2 pedidos en curso')).dy,
      lessThan(tester.getTopLeft(find.text('Buscar en Restaurante')).dy),
    );
    // Terminado: sale solo en la siguiente vuelta.
    service.active = [];
    await tester.pump(const Duration(seconds: 11));
    await tester.pump();
    expect(find.byKey(const ValueKey('passenger-in-progress')), findsNothing);
    await close(tester);
  });

  testWidgets('sin locales en la zona el pedido en curso sigue a la vista', (
    tester,
  ) async {
    final service = FakeMarket()
      ..available = false
      ..active = [_order('o1', 'Pizza Tattu', 'restaurants')];
    await open(tester, service, showInProgress: true);
    expect(tester.takeException(), isNull);
    expect(find.text('1 pedido en curso'), findsOneWidget);
    expect(find.text('Cambiar dirección'), findsOneWidget);
    await close(tester);
  });

  testWidgets('con inicio propio la portada no repite «En curso»', (
    tester,
  ) async {
    final service = FakeMarket()
      ..active = [_order('o1', 'Pizza Tattu', 'restaurants')];
    await open(tester, service);
    expect(find.byKey(const ValueKey('passenger-in-progress')), findsNothing);
    expect(service.activeCalls, 0);
    await close(tester);
  });

  testWidgets('sin datos las secciones no aparecen', (tester) async {
    await open(tester, FakeMarket(full: false));
    expect(find.text('Los mejores restaurantes'), findsNothing);
    expect(find.text('Descuentos de hoy'), findsNothing);
    expect(find.text('Los más pedidos'), findsNothing);
    expect(find.text('Anuncio'), findsNothing);
    expect(find.byKey(const ValueKey('market-cover-coupon')), findsNothing);
    expect(find.text('1 disponible'), findsOneWidget);
    await close(tester);
  });

  testWidgets('portada de Súper: pasillos, ofertas y más vendidos', (
    tester,
  ) async {
    await open(tester, FakeMarket(), category: 'markets');
    expect(find.text('Súper'), findsOneWidget);
    expect(find.byKey(const ValueKey('market-category-deals')), findsOneWidget);
    expect(find.text('Ofertas de la semana'), findsOneWidget);
    expect(find.text('Los más vendidos'), findsOneWidget);
    expect(find.text('Todos los supermercados'), findsOneWidget);
    expect(find.text('Los mejores restaurantes'), findsNothing);
    await close(tester);
  });

  testWidgets('elegir categoría filtra y «Quitar filtros» vuelve', (
    tester,
  ) async {
    await open(tester, FakeMarket());
    await tester.tap(find.byKey(const ValueKey('market-category-sushi')));
    await tester.pump();
    expect(find.text('Descuentos de hoy'), findsNothing);
    expect(find.text('Anuncio'), findsNothing);
    expect(find.text('1 disponible'), findsOneWidget);
    expect(find.text('Sushi Mar'), findsWidgets);
    expect(find.textContaining('Envío gratis'), findsOneWidget);
    await tester.tap(find.text('Quitar filtros'));
    await tester.pump();
    expect(find.text('Descuentos de hoy'), findsOneWidget);
    await close(tester);
  });

  testWidgets('«+» agrega sin salir y muestra cuántos hay', (tester) async {
    final cart = await open(tester, FakeMarket());
    await tester.tap(find.bySemanticsLabel('Agregar Pizza familiar').first);
    await tester.pump(const Duration(milliseconds: 500));
    expect(cart.items.single.quantity, 1);
    expect(cart.items.single.unitPrice, 4000);
    expect(
      find.bySemanticsLabel('Agregar otro Pizza familiar. Tienes 1'),
      findsWidgets,
    );
    // De otro local: pregunta antes de vaciar el carrito.
    await tester.tap(find.bySemanticsLabel('Agregar Roll de salmón').first);
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('¿Vaciar el carrito?'), findsOneWidget);
    await tester.tap(find.text('Cancelar'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(cart.items.single.productId, 'p1');
    await close(tester);
  });

  testWidgets('la dirección va bajo el título y se cambia en la hoja', (
    tester,
  ) async {
    final service = FakeMarket();
    final cart = await open(tester, service);
    // En la zona: manda la ubicación actual.
    expect(find.text('Mi ubicación actual'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('market-cover-address')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('¿Dónde quieres recibir?'), findsOneWidget);
    expect(find.text('Agregar nueva dirección'), findsOneWidget);
    expect(find.text('Iquique, Chile'), findsOneWidget);
    expect(
      find.textContaining('Verás los locales de Trinidad'),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('market-place-a1')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('¿Dónde quieres recibir?'), findsNothing);
    expect(find.text('Casa · Bolívar 471'), findsOneWidget);
    expect(cart.addressId, 'a1');
    expect(service.asked.last, 'a1');
    await close(tester);
  });

  testWidgets('una dirección de otra ciudad cambia a los locales de esa ciudad', (
    tester,
  ) async {
    final service = FakeMarket();
    final cart = await open(tester, service);
    await tester.tap(find.bySemanticsLabel('Agregar Pizza familiar').first);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.byKey(const ValueKey('market-cover-address')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    service.available = false;
    await tester.tap(find.byKey(const ValueKey('market-place-a2')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(cart.zoneId, 'z2');
    expect(cart.addressId, 'a2');
    expect(cart.items, isEmpty);
    expect(service.askedZones.last, 'z2');
    expect(
      find.text('Restaurante no está disponible en Trinidad'),
      findsOneWidget,
    );
    expect(find.text('Pizza Tattu'), findsNothing);
    await close(tester);
  });

  testWidgets('si el GPS cambia de ciudad deja de pedir la anterior', (
    tester,
  ) async {
    final service = FakeMarket();
    final cart = await open(tester, service);
    // Ciudad fijada al tocar «Ubicación actual» en la hoja.
    await tester.tap(find.byKey(const ValueKey('market-cover-address')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.byKey(const ValueKey('market-place-current')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(cart.zoneId, 'z1');
    service.insideZone = false;
    await open(tester, service, shared: cart, latitude: -14.83);
    expect(cart.zoneId, isNull);
    expect(cart.gpsZoneId, 'z2');
    expect(service.askedZones.last, isNull);
    await close(tester);
  });

  testWidgets('el GPS nuevo respeta la dirección elegida a mano', (
    tester,
  ) async {
    final service = FakeMarket();
    final cart = await open(tester, service);
    cart
      ..zoneId = 'z1'
      ..addressId = 'a1';
    await close(tester);
    service.insideZone = false;
    await open(tester, service, shared: cart, latitude: -14.83);
    expect(cart.addressId, 'a1');
    expect(service.asked.last, 'a1');
    await close(tester);
  });

  testWidgets('fuera de la zona usa la dirección guardada', (tester) async {
    await open(tester, FakeMarket(insideZone: false));
    expect(find.text('Casa · Bolívar 471'), findsOneWidget);
    await close(tester);
  });

  testWidgets('la dirección de la portada es la del pago', (tester) async {
    await open(tester, FakeMarket());
    await tester.tap(find.bySemanticsLabel('Agregar Pizza familiar').first);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.textContaining('Ver carrito'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.textContaining('Ir a pagar'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Ubicación actual'), findsOneWidget);
    expect(find.text('Mi ubicación actual'), findsOneWidget);
    await close(tester);
  });

  testWidgets('a 320 px y con letra 1.6 no se desborda', (tester) async {
    for (final category in ['restaurants', 'markets']) {
      await open(tester, FakeMarket(), category: category, width: 320, scale: 1.6);
      expect(tester.takeException(), isNull, reason: category);
      await tester.tap(find.byKey(const ValueKey('market-cover-address')));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(tester.takeException(), isNull, reason: 'hoja $category');
      await close(tester);
    }
  });

  test('producto en categoría y línea de dirección', () {
    final fruit = {'tag_key': 'frutas-verduras', 'name': 'Frutas y verduras'};
    expect(
      marketProductInCategory({'name': 'Palta', 'section_name': 'Frutas y verduras'}, fruit),
      isTrue,
    );
    expect(marketProductInCategory({'name': 'Arroz'}, fruit), isFalse);
    expect(
      marketProductInCategory(
        {'name': 'Pizza napolitana'},
        {'tag_key': 'pizza', 'name': 'Pizza'},
      ),
      isTrue,
    );
    expect(marketPlaceLine(_casa), 'Casa · Bolívar 471');
    expect(
      marketPlaceLine({'current': true, 'label': 'x', 'address': 'Calle Tarapacá 350, Iquique'}),
      'Tarapacá 350',
    );
  });

  test('migración: aditiva, anuncios con fechas y función anterior intacta', () {
    final sql = File(
      'supabase/migrations/20261223030000_portadas_restaurante_super.sql',
    ).readAsStringSync();
    expect(sql, contains('add column if not exists merchant_id uuid'));
    expect(sql, contains("o.channel=v_channel"));
    expect(sql, contains("if not public.is_admin() then"));
    expect(
      sql,
      isNot(contains('replace function public.marketplace_service_home_v1')),
    );
  });

  test('los locales de la maqueta quedan solo en Prueba', () {
    final sql = File(
      'supabase/migrations/20261223040000_locales_demo_de_la_maqueta.sql',
    ).readAsStringSync();
    expect(sql, contains("array['DEMO','PRUEBA','SIN DINERO REAL']"));
    // Ningún local, sección, categoría ni anuncio nace visible en Producción.
    expect(sql, isNot(contains('true,true,true')));
    for (final photo in ['pizza', 'sushi', 'super', 'verdura', 'cola']) {
      expect(File('web/demo/maqueta/$photo.webp').existsSync(), isTrue);
    }
  });
}
