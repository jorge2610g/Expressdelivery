import 'dart:io';

import 'package:expressdelivery/express_delivery_v2_page.dart';
import 'package:expressdelivery/market_store_logic.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> product(
  String id,
  String name, {
  num price = 100,
  Object? promoPrice,
  String? start,
  String? end,
  Object? compareAt,
  String? label,
  bool featured = false,
  num sold = 0,
  String? categoryId,
}) => {
  'id': id,
  'merchant_id': 'm1',
  'name': name,
  'price': price,
  'promo_price': promoPrice,
  'promo_start_at': start,
  'promo_end_at': end,
  'compare_at_price': compareAt,
  'promo_label': label,
  'is_featured': featured,
  'sold_count': sold,
  'category_id': categoryId,
  'currency_code': 'BOB',
  'image_url': 'https://example.com/producto.png',
};

void main() {
  final now = DateTime.utc(2026, 12, 20, 15, 0);

  group('diseño de supermercado solo para markets', () {
    test('category_key markets usa el diseño nuevo y los demás no', () {
      expect(isMarketStoreMerchant({'category_key': 'markets'}), isTrue);
      expect(isMarketStoreMerchant({'category_key': 'restaurants'}), isFalse);
      expect(isMarketStoreMerchant({'category_key': null}), isFalse);
      expect(isMarketStoreMerchant(null), isFalse);
    });

    test('el detalle del local elige el diseño por category_key', () {
      final src = File('lib/express_delivery_v2_page.dart').readAsStringSync();
      expect(src, contains('if (isMarketStoreMerchant(merchant)) {'));
      expect(src, contains("part 'market_store_page.dart';"));
      // El menú de siempre sigue debajo para los demás comercios.
      expect(src, contains("(0, 'Menú')"));
    });
  });

  group('oferta vigente', () {
    test('promo dentro de la ventana', () {
      final p = product(
        'a',
        'A',
        promoPrice: 80,
        start: '2026-12-19T00:00:00Z',
        end: '2026-12-21T00:00:00Z',
      );
      final info = marketPriceInfo(p, now: now);
      expect(info.onOffer, isTrue);
      expect(info.current, 80);
      expect(info.regular, 100);
      expect(info.percent, 20);
      expect(info.label, '-20%');
    });

    test('promo vencida o futura no cuenta', () {
      final vencida = product(
        'a',
        'A',
        promoPrice: 80,
        end: '2026-12-19T00:00:00Z',
      );
      final futura = product(
        'b',
        'B',
        promoPrice: 80,
        start: '2026-12-25T00:00:00Z',
      );
      expect(marketPriceInfo(vencida, now: now).onOffer, isFalse);
      expect(marketPriceInfo(futura, now: now).onOffer, isFalse);
      expect(marketPriceInfo(vencida, now: now).current, 100);
    });

    test('promo sin fechas siempre vigente; promo >= precio no es oferta', () {
      expect(
        marketPriceInfo(product('a', 'A', promoPrice: 90), now: now).onOffer,
        isTrue,
      );
      expect(
        marketPriceInfo(product('b', 'B', promoPrice: 100), now: now).onOffer,
        isFalse,
      );
    });

    test('compare_at_price mayor al precio es oferta', () {
      final info = marketPriceInfo(
        product('a', 'A', price: 75, compareAt: 100),
        now: now,
      );
      expect(info.onOffer, isTrue);
      expect(info.regular, 100);
      expect(info.current, 75);
      expect(info.percent, 25);
    });

    test('la etiqueta del comercio reemplaza al porcentaje', () {
      final info = marketPriceInfo(
        product('a', 'A', promoPrice: 50, label: ' 2x1 '),
        now: now,
      );
      expect(info.label, '2x1');
    });

    test('sin oferta vigente no hay insignia aunque quede promo_label', () {
      final p = product(
        'a',
        'A',
        promoPrice: 80,
        end: '2026-12-19T00:00:00Z',
        label: '2x1',
      );
      final info = marketPriceInfo(p, now: now);
      expect(info.onOffer, isFalse);
      expect(info.label, '');
    });

    test('effective_price del servidor manda sobre el cálculo local', () {
      final p = {...product('a', 'A', price: 100), 'effective_price': 70};
      final info = marketPriceInfo(p, now: now);
      expect(info.current, 70);
      expect(info.regular, 100);
      expect(info.onOffer, isTrue);
      expect(info.percent, 30);
      // Servidor sin descuento: no hay oferta aunque el cálculo local la viera.
      final q = {...product('b', 'B', promoPrice: 50), 'effective_price': 100};
      expect(marketPriceInfo(q, now: now).onOffer, isFalse);
      expect(marketOffers([p, q], now: now).map((e) => e['id']), ['a']);
    });

    test('detalle fallido se limpia y se refresca al volver de la hoja', () {
      final src = File('lib/express_delivery_v2_page.dart').readAsStringSync();
      expect(src, contains('_marketFuture = null;'));
      expect(src, contains('onRetry: () => setState(() {}),'));
      expect(src, contains('_marketFuture = _fetchDetail();'));
    });

    test('Ofertas del día: solo vigentes, mayor descuento primero', () {
      final list = [
        product('1', 'Normal'),
        product('2', 'Poco', promoPrice: 95),
        product('3', 'Mucho', promoPrice: 50),
        product('4', 'Vencida', promoPrice: 10, end: '2026-01-01T00:00:00Z'),
        product('5', 'Comparado', price: 70, compareAt: 100),
      ];
      expect(marketOffers(list, now: now).map((p) => p['id']), ['3', '5', '2']);
    });
  });

  group('orden y búsqueda', () {
    test('más vendidos: destacados primero y luego sold_count', () {
      final list = [
        product('1', 'Uno', sold: 500),
        product('2', 'Dos', sold: 10, featured: true),
        product('3', 'Tres', sold: 50, featured: true),
        product('4', 'Cuatro', sold: 80),
      ];
      expect(marketBestSellers(list).map((p) => p['id']), ['3', '2', '1', '4']);
    });

    test('agrupa por categoría y oculta las vacías', () {
      final list = [
        product('1', 'A', categoryId: 'c1'),
        product('2', 'B', categoryId: 'c1'),
        product('3', 'C'),
      ];
      final by = marketGroupByCategory(list);
      expect(by['c1']!.length, 2);
      final cats = marketVisibleCategories([
        {'id': 'c2', 'name': 'Vacía', 'sort_order': 1},
        {'id': 'c1', 'name': 'Lácteos', 'sort_order': 2},
      ], by);
      expect(cats.map((c) => c['id']), ['c1']);
    });

    test('búsqueda sin tildes ni mayúsculas', () {
      final list = [product('1', 'Azúcar blanca'), product('2', 'Arroz')];
      expect(marketSearch(list, 'AZUCAR').map((p) => p['id']), ['1']);
      expect(marketSearch(list, '  ').length, 2);
      expect(marketSearch(list, 'zzz'), isEmpty);
    });

    test('Abierto hasta usa el tramo de hoy', () {
      final hours = {
        'sun': [
          {'from': '08:00', 'to': '22:00'},
        ],
      };
      // 2026-12-20 es domingo.
      expect(
        marketOpenUntil(hours, now: DateTime(2026, 12, 20, 15, 0)),
        '22:00',
      );
      expect(
        marketOpenUntil(hours, now: DateTime(2026, 12, 20, 23, 0)),
        isNull,
      );
      expect(
        marketOpenUntil(const {}, now: DateTime(2026, 12, 20, 15)),
        isNull,
      );
    });

    test('Abierto hasta sigue de madrugada con el tramo de ayer', () {
      final hours = {
        'sat': [
          {'from': '18:00', 'to': '02:00'},
        ],
      };
      // 2026-12-19 es sábado y 2026-12-20, domingo.
      expect(
        marketOpenUntil(hours, now: DateTime(2026, 12, 19, 23, 0)),
        '02:00',
      );
      expect(
        marketOpenUntil(hours, now: DateTime(2026, 12, 20, 1, 0)),
        '02:00',
      );
      expect(
        marketOpenUntil(hours, now: DateTime(2026, 12, 20, 2, 0)),
        isNull,
      );
    });

    test('cierre a las 00:00 y tramo con la misma hora', () {
      final hours = {
        'sat': [
          {'from': '18:00', 'to': '00:00'},
        ],
        'sun': [
          {'from': '09:00', 'to': '09:00'},
        ],
      };
      expect(
        marketOpenUntil(hours, now: DateTime(2026, 12, 19, 23, 59)),
        '00:00',
      );
      expect(
        marketOpenUntil(hours, now: DateTime(2026, 12, 20, 0, 0)),
        isNull,
      );
      expect(
        marketOpenUntil(hours, now: DateTime(2026, 12, 20, 12, 0)),
        isNull,
      );
    });
  });

  group('pantalla', () {
    final categories = [
      {'id': 'c1', 'name': 'Lácteos', 'sort_order': 1, 'image_url': null},
      {'id': 'c2', 'name': 'Bebidas', 'sort_order': 2, 'image_url': null},
    ];
    final products = [
      for (var i = 0; i < 30; i++)
        product(
          'p$i',
          'Leche $i',
          categoryId: 'c1',
          sold: i,
          promoPrice: i == 0 ? 50 : null,
        ),
      product('b1', 'Agua', categoryId: 'c2', sold: 5),
    ];
    final merchant = {
      'id': 'm1',
      'name': 'Super Express',
      'category_key': 'markets',
      'currency_code': 'BOB',
      'zone_city': 'Trinidad',
      'eta_min_minutes': 20,
      'eta_max_minutes': 35,
      'delivery_fee': 8,
      'minimum_order': 30,
      'store_banner_active': true,
      'store_banner_title': 'Ofertas de la semana',
      'store_banner_subtitle': 'Hasta 30% menos',
    };

    Widget harness({Map<String, dynamic>? merchantOverride}) {
      final qty = <String, int>{};
      return MaterialApp(
        home: StatefulBuilder(
          builder: (context, setState) => MarketStoreView(
            merchant: merchantOverride ?? merchant,
            products: products,
            categories: categories,
            now: DateTime(2026, 12, 20, 15),
            qtyOf: (id) => qty[id] ?? 0,
            cartCount: qty.values.fold(0, (a, b) => a + b),
            cartTotal: qty.values.fold(0, (a, b) => a + b) * 100.0,
            onAdd: (p) => setState(
              () =>
                  qty[p['id'].toString()] = (qty[p['id'].toString()] ?? 0) + 1,
            ),
            onRemove: (p) => setState(
              () =>
                  qty[p['id'].toString()] = (qty[p['id'].toString()] ?? 1) - 1,
            ),
            onOpenProduct: (_) {},
            onCart: () {},
          ),
        ),
      );
    }

    testWidgets('muestra portada, info, banner y filas', (tester) async {
      tester.view.physicalSize = const Size(900, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(harness());
      expect(find.text('Super Express'), findsOneWidget);
      expect(find.text('Trinidad'), findsOneWidget);
      expect(find.text('20-35 min'), findsOneWidget);
      expect(find.text('Compra mínima'), findsOneWidget);
      expect(find.text('Ofertas de la semana'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('market-row-__offers__')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('market-row-__best__')), findsOneWidget);
      expect(find.byKey(const ValueKey('market-row-c1')), findsOneWidget);
      expect(find.text('Ver todo'), findsWidgets);
    });

    testWidgets('+ y - cambian la cantidad y aparece la barra del carrito', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(900, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(harness());
      expect(find.byKey(const ValueKey('market-cart-bar')), findsNothing);
      final add = find.descendant(
        of: find.byKey(const ValueKey('market-row-c2')),
        matching: find.byKey(const ValueKey('market-add')),
      );
      await tester.tap(add.first);
      await tester.pump();
      expect(find.byKey(const ValueKey('market-cart-bar')), findsOneWidget);
      expect(find.textContaining('Ver carrito'), findsOneWidget);
      await tester.tap(
        find
            .descendant(
              of: find.byKey(const ValueKey('market-row-c2')),
              matching: find.byKey(const ValueKey('market-remove')),
            )
            .first,
      );
      await tester.pump();
      expect(find.byKey(const ValueKey('market-cart-bar')), findsNothing);
    });

    testWidgets('Ver todo abre la cuadrícula y la búsqueda filtra', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(900, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(harness());
      final verTodo = find.descendant(
        of: find.byKey(const ValueKey('market-row-c1')),
        matching: find.text('Ver todo'),
      );
      await tester.ensureVisible(verTodo);
      await tester.tap(verTodo);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('market-view-c1')), findsOneWidget);
      expect(find.text('Lácteos · 30'), findsOneWidget);
      expect(find.byType(ChoiceChip), findsWidgets);

      await tester.enterText(
        find.byKey(const ValueKey('market-search')),
        'agua',
      );
      await tester.pump();
      expect(
        find.byKey(const ValueKey('market-search-results')),
        findsOneWidget,
      );
      expect(find.text('1 resultado'), findsOneWidget);
    });

    testWidgets('las fotos de producto llenan el recuadro (BoxFit.cover)', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(900, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(harness());
      final imgs = tester
          .widgetList<Image>(find.byType(Image))
          .where(
            (i) =>
                i.image is NetworkImage &&
                (i.image as NetworkImage).url.contains('producto.png'),
          )
          .toList();
      expect(imgs, isNotEmpty);
      for (final i in imgs) {
        expect(i.fit, BoxFit.cover);
      }
      // La tarjeta de la portada del Market comparte el mismo ajuste.
      final v2 = File('lib/express_delivery_v2_page.dart').readAsStringSync();
      String body(String name) {
        final start = v2.indexOf('class $name ');
        expect(start, isNonNegative, reason: name);
        final next = v2.indexOf(RegExp(r'\n(?:abstract )?class '), start + 1);
        return v2.substring(start, next < 0 ? v2.length : next);
      }

      final hero = body('_NetworkHero');
      expect(hero, contains('this.contain = false'));
      expect(hero, contains('BoxFit.cover'));
      // Ficha, tarjetas, filas y carrito ya no piden contain.
      expect(v2, isNot(contains('contain: true')));
      // Tarjeta del supermercado: la foto ocupa el alto libre, sin Spacer.
      final market = File('lib/market_store_page.dart').readAsStringSync();
      expect(market, isNot(contains('BoxFit.contain')));
      expect(market, isNot(contains('const Spacer()')));
    });

    testWidgets('la fila horizontal se limita a 12 productos', (tester) async {
      tester.view.physicalSize = const Size(900, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(harness());
      final row = find.descendant(
        of: find.byKey(const ValueKey('market-row-c1')),
        matching: find.byType(ListView),
      );
      final list = tester.widget<ListView>(row);
      final delegate = list.childrenDelegate as SliverChildBuilderDelegate;
      expect(delegate.estimatedChildCount, kMarketRowLimit);
    });
  });

  group('configuración desde el portal', () {
    final mig = File(
      'supabase/migrations/20261220190000_supermercado_tienda_config.sql',
    ).readAsStringSync();

    test('la migración agrega columnas y parámetros', () {
      for (final t in [
        'add column if not exists image_url text',
        'store_banner_title text',
        'store_banner_subtitle text',
        'store_banner_image_url text',
        'store_banner_active boolean not null default false',
        'p_image_url text DEFAULT NULL',
        'p_store_banner_title text DEFAULT NULL',
        'p_store_banner_subtitle text DEFAULT NULL',
        'p_store_banner_image_url text DEFAULT NULL',
        'p_store_banner_active boolean DEFAULT NULL',
        'p_promo_label text DEFAULT NULL',
        'marketplace_merchant_upsert_category',
        'marketplace_merchant_update_profile',
        'marketplace_merchant_categories_all',
        'marketplace_merchant_detail_v2',
        'marketplace_product_editor_save',
        "'categories',v_categories",
        'p.category_id',
      ]) {
        expect(mig, contains(t), reason: t);
      }
      expect(mig, contains('se esperaba 1 coincidencia'));
      expect(mig, contains('c.active=true'));
      // Mismos permisos: solo usuarios autenticados.
      expect(mig, contains('grant execute on function %s to authenticated'));
    });

    test('el portal sube foto de categoría, banner y etiqueta', () {
      final portal = File(
        'lib/restaurant_portal_pages.dart',
      ).readAsStringSync();
      final editor = File(
        'lib/restaurant_product_editor.dart',
      ).readAsStringSync();
      expect(portal, contains("'p_image_url': image"));
      expect(portal, contains('Banner de ofertas de la tienda'));
      expect(portal, contains("'p_store_banner_active': _bannerActive"));
      expect(editor, contains('Etiqueta de la oferta'));
      expect(editor, contains('promoLabel:'));
    });
  });
}
