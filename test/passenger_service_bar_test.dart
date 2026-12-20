import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:expressdelivery/passenger_service_bar.dart';

Map<String, dynamic> _m(String key, {bool soon = false}) =>
    {'module_key': key, if (soon) 'coming_soon': true};

void main() {
  group('passengerServiceBarState', () {
    test('todo activo: inicial Viajes y nada en Muy pronto', () {
      final s = passengerServiceBarState(
        [_m('ride'), _m('delivery'), _m('market')],
        true,
      );
      expect(s.soon, isEmpty);
      expect(s.initial, 'ride');
    });

    test('sin módulo o con coming_soon: Muy pronto', () {
      final s = passengerServiceBarState(
        [_m('ride', soon: true), _m('market')],
        true,
      );
      expect(s.soon, {'ride', 'delivery'});
      expect(s.initial, 'restaurants');
    });

    test('sin market: Restaurante y Supermercado en Muy pronto', () {
      final s = passengerServiceBarState([_m('ride'), _m('delivery')], true);
      expect(s.soon, {'restaurants', 'markets'});
      expect(s.initial, 'ride');
    });

    test('sin locales de supermercado: Muy pronto; consulta desconocida o fallida: no', () {
      final modules = [_m('market')];
      expect(passengerServiceBarState(modules, false).soon, contains('markets'));
      expect(passengerServiceBarState(modules, null).soon, isNot(contains('markets')));
      expect(passengerServiceBarState(modules, false).initial, 'restaurants');
    });

    test('módulo market con coming_soon: Restaurante y Supermercado en Muy pronto', () {
      final s = passengerServiceBarState(
        [_m('ride'), _m('market', soon: true)],
        true,
      );
      expect(s.soon, {'restaurants', 'markets', 'delivery'});
      expect(s.initial, 'ride');
    });

    test('inicial sigue el orden Viajes, Restaurante, Envíos, Supermercado', () {
      expect(
        passengerServiceBarState(
          [_m('ride', soon: true), _m('delivery'), _m('market', soon: false)],
          true,
        ).initial,
        'restaurants',
      );
      expect(
        passengerServiceBarState([_m('delivery')], true).initial,
        'delivery',
      );
      expect(passengerServiceBarState([], true).initial, isNull);
    });
  });

  group('PassengerServiceBar', () {
    Future<List<String>> pump(
      WidgetTester tester, {
      Set<String> soon = const {'markets'},
    }) async {
      final selected = <String>[];
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          bottomNavigationBar: PassengerServiceBar(
            selectedKey: 'ride',
            soon: soon,
            onSelect: selected.add,
          ),
        ),
      ));
      return selected;
    }

    testWidgets('muestra las 4 etiquetas, tachado y Muy pronto', (t) async {
      await pump(t);
      for (final l in ['Viajes', 'Restaurante', 'Envíos', 'Supermercado']) {
        expect(find.text(l), findsOneWidget);
      }
      expect(find.text('Muy pronto'), findsOneWidget);
      final soonLabel = t.widget<Text>(find.text('Supermercado'));
      expect(soonLabel.style?.decoration, TextDecoration.lineThrough);
      final active = t.widget<Text>(find.text('Viajes'));
      expect(active.style?.decoration, TextDecoration.none);
    });

    testWidgets('tocar uno en Muy pronto avisa y no selecciona', (t) async {
      final selected = await pump(t);
      await t.tap(find.byKey(const ValueKey('passenger-service-markets')));
      await t.pump();
      expect(find.text('Supermercado llega muy pronto.'), findsOneWidget);
      expect(selected, isEmpty);
    });

    testWidgets('tocar uno activo llama a onSelect', (t) async {
      final selected = await pump(t);
      await t.tap(find.byKey(const ValueKey('passenger-service-restaurants')));
      await t.pump();
      expect(selected, ['restaurants']);
    });
  });

  group('migración inicio_barra_servicios', () {
    List<String> keysOf(String sql) {
      final start = sql.indexOf('select array[');
      final end = sql.indexOf(']::text[]');
      return RegExp(r"'([a-z_]+)'")
          .allMatches(sql.substring(start, end))
          .map((m) => m.group(1)!)
          .toList();
    }

    test('conserva la lista anterior y agrega las 2 claves', () {
      final prev = File(
        'supabase/migrations/20261219200000_market_pedidos_precio_fijo_uno_a_uno.sql',
      ).readAsStringSync();
      final next = File(
        'supabase/migrations/20261220040000_inicio_barra_servicios.sql',
      ).readAsStringSync();
      final before = keysOf(prev);
      final after = keysOf(next);
      expect(after.sublist(0, before.length), before);
      expect(
        after.sublist(before.length),
        ['marketplace_pickup_release_enabled', 'passenger_service_bar_enabled'],
      );
      expect(
        next,
        contains(
          "values ('passenger_service_bar_enabled','preview',true)",
        ),
      );
    });
  });

  group('migraciones nuevas', () {
    test('cantidad de \$function\$ par (cada cuerpo se cierra)', () {
      for (final f in [
        '20261220020000_market_local_cerrado.sql',
        '20261220030000_market_local_libera_pedido.sql',
        '20261220040000_inicio_barra_servicios.sql',
      ]) {
        final sql = File('supabase/migrations/$f').readAsStringSync();
        expect('\$function\$'.allMatches(sql).length % 2, 0, reason: f);
      }
    });

    test('el detalle de producto devuelve merchant_open_override', () {
      final sql = File(
        'supabase/migrations/20261220020000_market_local_cerrado.sql',
      ).readAsStringSync();
      expect(sql, contains('marketplace_product_detail_v2'));
      expect(sql, contains("''merchant_open_override'',m.open_override"));
    });
  });
}
