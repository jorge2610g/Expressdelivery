import 'package:expressdelivery/express_delivery_v2_page.dart';
import 'package:expressdelivery/passenger_home_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'market_portada_test.dart' show FakeMarket;

const _all = ['ride', 'delivery', 'restaurants', 'markets'];

Map<String, dynamic> _shop(String id, String name, {bool open = true}) => {
  'id': id,
  'name': name,
  'rating': 4.8,
  'category_key': 'restaurants',
  'currency_code': 'CLP',
  'delivery_fee': 1500,
  'open_override': open ? null : false,
  'top_discount': 20,
};

const _product = {
  'id': 'p1',
  'name': 'Roll de salmón',
  'merchant_id': 'm1',
  'merchant_name': 'Sushi Cavancha',
  'category_key': 'restaurants',
  'price': 7900,
  'effective_price': 6300,
  'currency_code': 'CLP',
};

Map<String, dynamic> _section(
  String id,
  String kind,
  String title,
  List<Map<String, dynamic>> items, {
  String? service,
  String rule = 'all',
}) => {
  'id': id,
  'kind': kind,
  'service_key': service,
  'rule': rule,
  'title': title,
  'items': items,
};

class _Feed extends FakeMarket {
  bool fails = false;
  bool enabled = true;
  int calls = 0;

  @override
  Future<Map<String, dynamic>> passengerHomeFeedV1({
    String? zoneId,
    double? lat,
    double? lng,
  }) async {
    calls++;
    if (fails) throw StateError('sin señal');
    return {
      'enabled': enabled,
      'sections': [
        _section('s1', 'banners', 'Banners principales', [
          {
            'title': 'Rolls con 20 % menos',
            'merchant_id': 'm1',
            'merchant_name': 'Sushi Cavancha',
            'category_key': 'restaurants',
          },
        ]),
        _section('s2', 'categories', '¿Qué se te antoja?', [
          {'tag_key': 'sushi', 'name': 'Sushi'},
        ], service: 'restaurants'),
        _section('s3', 'merchants', 'Restaurantes destacados', [
          _shop('m9', 'Local cerrado', open: false),
          _shop('m1', 'Sushi Cavancha'),
        ], service: 'restaurants', rule: 'rating'),
        _section(
          's4',
          'products',
          'Descuentos en restaurantes',
          [_product],
          service: 'restaurants',
          rule: 'deals',
        ),
      ],
    };
  }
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

  final opened = <(String, MarketEntry?)>[];

  Future<PassengerHomeFeedStore> home(
    WidgetTester tester,
    _Feed service, {
    List<String> services = _all,
    List<String> soon = const [],
    Brightness brightness = Brightness.light,
    double width = 390,
    double scale = 1,
  }) async {
    opened.clear();
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 700);
    addTearDown(tester.view.reset);
    final store = PassengerHomeFeedStore();
    addTearDown(store.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(brightness: brightness),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: PassengerHomeView(
          whenLabel: 'Ahora',
          onWhen: () {},
          onSearch: () {},
          places: const [],
          services: services,
          soonServices: soon,
          onService: (_) {},
          artBuilder: (_) => const SizedBox(height: 60),
          footer: const [SizedBox(height: 40, child: Text('pie'))],
          sectionsShown: store,
          sections: PassengerHomeFeed(
            service: service,
            store: store,
            zoneId: 'z1',
            onOpen: (key, [entry]) => opened.add((key, entry)),
          ),
        ),
      ),
    );
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    return store;
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 60));
  }

  testWidgets('con los 4 servicios se ven las secciones en orden', (
    tester,
  ) async {
    await home(tester, _Feed());
    expect(tester.takeException(), isNull);
    double top(String text) =>
        tester.getTopLeft(find.text(text, skipOffstage: false)).dy;
    final order = [
      'pie',
      'Rolls con 20 % menos',
      '¿Qué se te antoja?',
      'Restaurantes destacados',
      'Descuentos en restaurantes',
    ].map(top).toList();
    expect(order, [...order]..sort());
    // La sección de banners no lleva título.
    expect(find.text('Banners principales'), findsNothing);
    // El local cerrado va al final.
    expect(
      tester.getTopLeft(find.text('Local cerrado', skipOffstage: false)).dx,
      greaterThan(18),
    );
    // Producto sin «+».
    expect(find.text('Roll de salmón', skipOffstage: false), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('^Agregar ')), findsNothing);
    await close(tester);
  });

  testWidgets('el buscador sigue visible al bajar', (tester) async {
    await home(tester, _Feed());
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -900));
    await tester.pump(const Duration(seconds: 1));
    final search = find.byKey(const ValueKey('passenger-home-search'));
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    expect(search.hitTestable(), findsOneWidget);
    expect(tester.getTopLeft(search).dy, closeTo(14, 1));
    expect(find.text('Express').hitTestable(), findsNothing);
    await close(tester);
  });

  for (final (name, services, soon) in [
    ('sin Restaurante ni Súper', ['ride', 'delivery'], <String>[]),
    ('con Restaurante en «Muy pronto»', ['ride', 'delivery'], ['restaurants']),
  ]) {
    testWidgets('$name el inicio queda como antes', (tester) async {
      final service = _Feed();
      await home(tester, service, services: services, soon: soon);
      expect(find.text('¿Qué se te antoja?'), findsNothing);
      expect(service.calls, 0);
      expect(find.byType(PinnedHeaderSliver), findsNothing);
      await close(tester);
    });
  }

  for (final (name, services, soon) in [
    ('Envíos y Restaurante', ['delivery', 'restaurants'], <String>[]),
    ('Envíos y Súper', ['delivery', 'markets'], <String>[]),
    ('Súper en «Muy pronto»', ['ride', 'restaurants'], ['markets']),
  ]) {
    testWidgets('con $name se ven las secciones', (tester) async {
      await home(tester, _Feed(), services: services, soon: soon);
      expect(
        find.text('¿Qué se te antoja?', skipOffstage: false),
        findsOneWidget,
      );
      expect(
        find.text('Descuentos en restaurantes', skipOffstage: false),
        findsOneWidget,
      );
      expect(find.byType(PinnedHeaderSliver), findsOneWidget);
      await close(tester);
    });
  }

  testWidgets('un error o apagado no muestran nada ni rompen', (tester) async {
    for (final service in [_Feed()..fails = true, _Feed()..enabled = false]) {
      final store = await home(tester, service);
      expect(tester.takeException(), isNull);
      expect(store.value, isFalse);
      expect(find.text('¿Qué se te antoja?'), findsNothing);
      expect(find.byType(PinnedHeaderSliver), findsNothing);
      expect(find.text('¿A dónde vas?'), findsOneWidget);
      await close(tester);
    }
  });

  testWidgets('«Ver todo», categoría, local, producto y banner', (
    tester,
  ) async {
    await home(tester, _Feed());
    Future<void> tap(Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(finder);
    }

    final all = find.widgetWithText(TextButton, 'Ver todo');
    await tap(all.at(2));
    expect(opened.last.$1, 'restaurants');
    expect(opened.last.$2!.deals, isTrue);
    await tap(all.at(1));
    expect(opened.last.$2!.sort, 'rating');
    await tap(all.at(0));
    expect(opened.last.$2, isNull);
    await tap(find.byKey(const ValueKey('market-category-sushi')));
    expect(opened.last.$2!.tag, 'sushi');
    await tap(find.text('Roll de salmón'));
    expect(opened.last.$2!.product!['id'], 'p1');
    await tap(find.text('Rolls con 20 % menos'));
    expect(opened.last.$2!.merchant!['id'], 'm1');
    await close(tester);
  });

  testWidgets('tema oscuro, letra grande y web ancha no se desbordan', (
    tester,
  ) async {
    for (final (width, scale) in [(320.0, 1.6), (1400.0, 1.0)]) {
      await home(
        tester,
        _Feed(),
        width: width,
        scale: scale,
        brightness: Brightness.dark,
      );
      expect(tester.takeException(), isNull, reason: '$width');
      await close(tester);
    }
  });

  test('la intención se usa una sola vez', () {
    final entry = MarketEntry(deals: true);
    expect(entry.claim(), same(entry));
    expect(entry.claim(), isNull);
  });

  Future<void> cover(WidgetTester tester, MarketEntry? entry) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 4000);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: ExpressDeliveryV2Page(
          service: FakeMarket(),
          latitude: -20.2,
          longitude: -70.1,
          initialCategoryKey: 'restaurants',
          embeddedInServiceBar: true,
          sharedCart: SharedMarketCart(),
          entry: entry,
        ),
      ),
    );
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
  }

  testWidgets('la portada abre con el filtro, y la segunda vez con otro', (
    tester,
  ) async {
    final deals = MarketEntry(deals: true);
    await cover(tester, deals);
    expect(find.text('Con descuento'), findsOneWidget);
    expect(find.text('Quitar filtros'), findsOneWidget);
    await close(tester);

    await cover(tester, MarketEntry(tag: 'sushi'));
    expect(find.text('Con descuento'), findsNothing);
    expect(find.text('1 disponible'), findsOneWidget);
    await close(tester);

    // La ya usada no se repite.
    await cover(tester, deals);
    expect(find.text('Quitar filtros'), findsNothing);
    await close(tester);
  });

  testWidgets('el local se abre encima una vez y «atrás» deja la portada', (
    tester,
  ) async {
    final entry = MarketEntry(merchant: {'id': 'm1'});
    await cover(tester, entry);
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    expect(navigator.canPop(), isTrue);
    navigator.pop();
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    expect(navigator.canPop(), isFalse);
    expect(find.text('Todos los restaurantes'), findsOneWidget);
    // Releer la portada no lo vuelve a abrir.
    await cover(tester, entry);
    expect(navigator.canPop(), isFalse);
    await close(tester);
  });

  testWidgets('el producto se abre encima de la portada', (tester) async {
    await cover(tester, MarketEntry(product: {..._product}));
    expect(
      tester.state<NavigatorState>(find.byType(Navigator)).canPop(),
      isTrue,
    );
    await close(tester);
  });
}
