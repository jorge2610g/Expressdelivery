import 'dart:io';

import 'package:expressdelivery/express_delivery_v2_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _migration =
    'supabase/migrations/20261220220000_market_inicio_por_servicio.sql';

Map<String, dynamic> merchant(String id, List<String> tags) => {
  'id': id,
  'name': 'Local $id',
  'tag_keys': tags,
};

Widget host(Widget child, {double width = 320}) => MaterialApp(
  home: Scaffold(
    body: Center(
      child: SizedBox(
        width: width,
        child: SingleChildScrollView(child: child),
      ),
    ),
  ),
);

void main() {
  group('contrato de la migración', () {
    final sql = File(_migration).readAsStringSync();

    test('columnas, tabla nueva y RLS sin políticas', () {
      expect(sql, contains('alter table public.marketplace_banners'));
      expect(
        sql,
        contains('add column if not exists merchant_category_key text'),
      );
      expect(sql, contains('add column if not exists image_url text'));
      expect(sql, contains('alter table public.marketplace_home_sections'));
      expect(
        sql,
        contains('add column if not exists tag_keys text[] not null'),
      );
      expect(
        sql,
        contains(
          'create table if not exists public.marketplace_service_categories',
        ),
      );
      expect(
        sql,
        contains(
          'alter table public.marketplace_service_categories enable row level security',
        ),
      );
      expect(sql, isNot(contains('create policy')));
    });

    test('el índice único de secciones incluye el servicio', () {
      expect(
        sql,
        contains("coalesce(merchant_category_key,''),\n    section_key"),
      );
      expect(
        sql,
        contains(
          'drop index if exists public.marketplace_home_sections_scope_key_idx',
        ),
      );
    });

    test('RPC nuevas con sus firmas', () {
      for (final signature in const [
        'marketplace_service_home_v1(\n  p_category_key text,\n  p_channel text default \'production\',\n  p_zone_id uuid default null\n)',
        'admin_marketplace_upsert_banner_v2(',
        'p_merchant_category_key text,\n  p_image_url text',
        'admin_marketplace_upsert_home_section_v2(',
        'admin_marketplace_list_service_categories(',
        'admin_marketplace_upsert_service_category(',
        'admin_marketplace_delete_service_category(p_id uuid)',
        'admin_marketplace_set_merchant_tags(',
      ]) {
        expect(sql, contains(signature), reason: signature);
      }
      expect(
        sql,
        contains(
          'grant execute on function public.marketplace_service_home_v1(text,text,uuid) to authenticated',
        ),
      );
    });

    test('el inicio general solo muestra lo que no tiene servicio', () {
      final start = sql.indexOf('function public.marketplace_home_v2(');
      final end = sql.indexOf('\n\$\$;', start);
      final home = sql.substring(start, end);
      expect(home, contains('and b.merchant_category_key is null'));
      expect(home, contains('and hs.merchant_category_key is null'));
    });

    test('el inicio del servicio filtra por su category_key', () {
      final start = sql.indexOf('function public.marketplace_service_home_v1(');
      final end = sql.indexOf('\n\$\$;', start);
      final body = sql.substring(start, end);
      expect(body, contains('b.merchant_category_key=v_key'));
      expect(body, contains('hs.merchant_category_key=v_key'));
      expect(body, contains('c.merchant_category_key=v_key'));
      expect(body, contains('m.category_key=v_key'));
      expect(body, contains("'banners',v_banners"));
      expect(body, contains("'categories',v_categories"));
      expect(body, contains("'sections',v_sections"));
    });

    test('la lista por servicio devuelve tag_keys y conserva lo vigente', () {
      final start = sql.indexOf(
        'function public.marketplace_category_feed_v2(',
      );
      final end = sql.indexOf('\n\$\$;', start);
      final feed = sql.substring(start, end);
      expect(feed, contains('m.tag_keys'));
      expect(feed, contains('m.open_override'));
      expect(feed, contains('m.cover_image_url'));
    });

    test('FK en cascada, servicio validado y banners de ejemplo idempotentes', () {
      expect(sql, isNot(contains('on delete set null')));
      final start = sql.indexOf('function public.marketplace_service_home_v1(');
      final end = sql.indexOf('\n\$\$;', start);
      final body = sql.substring(start, end);
      expect(body, contains('where c.category_key=v_key and c.active=true'));
      expect(sql, contains('on conflict (id) do nothing'));
    });

    test('datos de ejemplo solo para Prueba', () {
      expect(sql, contains("'94fcf69d-39d2-4494-b162-285dcd88e9b9'"));
      expect(sql, contains("array['abarrotes','lacteos','bebidas']"));
      expect(sql, contains('Ofertas de la semana'));
      expect(sql, isNot(contains('true,true,true')));
    });
  });

  group('app', () {
    test('conecta con la RPC y no mezcla markets en Restaurantes', () {
      final service = File(
        'lib/services/express_service.dart',
      ).readAsStringSync();
      expect(service, contains("'marketplace_service_home_v1'"));
      final page = File('lib/express_delivery_v2_page.dart').readAsStringSync();
      expect(page, contains("part 'market_service_home.dart';"));
      expect(page, contains("row['category_key']?.toString() != 'markets'"));
      expect(page, contains('_dHomeSectionWidgets('));
    });
  });

  group('filtro por etiqueta', () {
    final merchants = [
      merchant('a', ['pizza', 'sushi']),
      merchant('b', ['Pizza']),
      merchant('c', []),
      {'id': 'd', 'name': 'Sin etiquetas'},
    ];

    test('sin etiqueta devuelve todos', () {
      expect(marketFilterMerchantsByTag(merchants, null), hasLength(4));
      expect(marketFilterMerchantsByTag(merchants, ''), hasLength(4));
    });

    test('con etiqueta deja solo los que la tienen', () {
      final result = marketFilterMerchantsByTag(merchants, 'pizza');
      expect(result.map((m) => m['id']), ['a', 'b']);
      expect(marketFilterMerchantsByTag(merchants, 'sushi'), hasLength(1));
      expect(marketFilterMerchantsByTag(merchants, 'nada'), isEmpty);
    });

    test('texto del buscador', () {
      expect(
        marketServiceSearchHint('markets', 'Supermercado'),
        'Buscar en Supermercado',
      );
      expect(
        marketServiceSearchHint('restaurants', null),
        'Buscar en Restaurantes',
      );
    });
  });

  group('cabecera del inicio del servicio', () {
    final categories = [
      {'tag_key': 'pizza', 'name': 'Pizza', 'image_url': null},
      {'tag_key': 'sushi', 'name': 'Sushi', 'image_url': ''},
      {'tag_key': 'hamburguesas', 'name': 'Hamburguesas', 'image_url': null},
      {'tag_key': 'comida-casera', 'name': 'Comida casera', 'image_url': null},
    ];
    final banners = [
      {
        'id': '1',
        'title': 'Pide lo que se te antoja',
        'subtitle': 'Cerca de ti',
      },
    ];

    Widget header({
      List<Map<String, dynamic>> banners = const [],
      List<Map<String, dynamic>> categories = const [],
      String? selected,
      bool showSearch = true,
      ValueChanged<String?>? onTag,
    }) => MarketServiceHomeHeader(
      showSearch: showSearch,
      searchHint: 'Buscar en Restaurantes',
      banners: banners,
      categories: categories,
      selectedTag: selected,
      onTag: onTag ?? (_) {},
      searchMerchants: const [],
      searchProducts: const [],
      onMerchant: (_) {},
      onProduct: (_) {},
    );

    testWidgets('muestra buscador, banner y categorías a 320 px sin overflow', (
      tester,
    ) async {
      await tester.pumpWidget(
        host(header(banners: banners, categories: categories)),
      );
      expect(find.text('Buscar en Restaurantes'), findsOneWidget);
      expect(find.text('Pide lo que se te antoja'), findsOneWidget);
      expect(find.text('Pizza'), findsOneWidget);
      // Sin foto: círculo con la inicial.
      expect(find.text('P'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('sin banners ni categorías solo queda el buscador', (
      tester,
    ) async {
      await tester.pumpWidget(host(header()));
      expect(find.text('Buscar en Restaurantes'), findsOneWidget);
      expect(find.text('Pizza'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('sin inicio habilitado no hay buscador', (tester) async {
      await tester.pumpWidget(host(header(showSearch: false)));
      expect(find.text('Buscar en Restaurantes'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('banner con letra 1.6x a 320 px sin excepciones', (
      tester,
    ) async {
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(1.6)),
          child: host(
            header(
              banners: [
                {
                  'id': '1',
                  'title': 'Un título bastante largo para un banner de oferta',
                  'subtitle':
                      'Un subtítulo todavía más largo que no cabe en una línea',
                },
              ],
              categories: categories,
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('tocar una categoría la elige y tocarla otra vez la quita', (
      tester,
    ) async {
      final taps = <String?>[];
      await tester.pumpWidget(
        host(header(categories: categories, onTag: taps.add)),
      );
      await tester.tap(find.text('Pizza'));
      expect(taps, ['pizza']);

      await tester.pumpWidget(
        host(
          header(categories: categories, selected: 'pizza', onTag: taps.add),
        ),
      );
      await tester.tap(find.text('Pizza'));
      expect(taps, ['pizza', null]);
    });

    testWidgets('el filtro deja solo los locales de la etiqueta', (
      tester,
    ) async {
      final all = [
        merchant('a', ['pizza']),
        merchant('b', ['sushi']),
      ];
      String? tag;
      await tester.pumpWidget(
        StatefulBuilder(
          builder: (context, setState) => host(
            Column(
              children: [
                header(
                  categories: categories,
                  selected: tag,
                  onTag: (value) => setState(() => tag = value),
                ),
                for (final m in marketFilterMerchantsByTag(all, tag))
                  Text(m['name'].toString()),
              ],
            ),
          ),
        ),
      );
      expect(find.text('Local a'), findsOneWidget);
      expect(find.text('Local b'), findsOneWidget);
      await tester.tap(find.text('Sushi'));
      await tester.pump();
      expect(find.text('Local a'), findsNothing);
      expect(find.text('Local b'), findsOneWidget);
      await tester.tap(find.text('Sushi'));
      await tester.pump();
      expect(find.text('Local a'), findsOneWidget);
    });
  });
}
