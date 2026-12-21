import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:expressdelivery/passenger_service_bar.dart';

Map<String, dynamic> _m(String key, {bool soon = false}) =>
    {'module_key': key, if (soon) 'coming_soon': true};

void main() {
  passengerAccountButtonContract();
  group('passengerServiceBarState', () {
    test('todo activo: inicial Viajes y nada en Muy pronto', () {
      final s = passengerServiceBarState(
        [_m('ride'), _m('delivery'), _m('market')],
        marketModules: {'restaurants': 'active', 'markets': 'active'},
      );
      expect(s.soon, isEmpty);
      expect(s.initial, 'ride');
    });

    test('sin módulo o con coming_soon: Muy pronto', () {
      final s = passengerServiceBarState([_m('ride', soon: true), _m('market')]);
      expect(s.soon, {'ride', 'delivery'});
      expect(s.initial, 'restaurants');
    });

    test('sin market: Restaurante y Supermercado en Muy pronto', () {
      final s = passengerServiceBarState([_m('ride'), _m('delivery')]);
      expect(s.soon, {'restaurants', 'markets'});
      expect(s.initial, 'ride');
    });

    test('market_modules decide Restaurante y Supermercado por separado', () {
      final modules = [_m('market')];
      final s = passengerServiceBarState(modules,
          marketModules: {'restaurants': 'active', 'markets': 'coming_soon'});
      expect(s.soon, {'ride', 'delivery', 'markets'});
      final t = passengerServiceBarState(modules,
          marketModules: {'restaurants': 'coming_soon', 'markets': 'active'});
      expect(t.soon, contains('restaurants'));
      expect(t.soon, isNot(contains('markets')));
      final u = passengerServiceBarState(modules,
          marketModules: {'restaurants': 'hidden', 'markets': 'hidden'});
      expect(u.soon, containsAll(['restaurants', 'markets']));
    });

    test('servidor viejo sin market_modules: solo cuenta el módulo market', () {
      final s = passengerServiceBarState([_m('market')]);
      expect(s.soon, isNot(contains('markets')));
      expect(s.soon, isNot(contains('restaurants')));
    });

    test('módulo market con coming_soon: Restaurante y Supermercado en Muy pronto', () {
      final s = passengerServiceBarState(
        [_m('ride'), _m('market', soon: true)],
        marketModules: {'restaurants': 'active', 'markets': 'active'},
      );
      expect(s.soon, {'restaurants', 'markets', 'delivery'});
      expect(s.initial, 'ride');
    });

    test('inicial sigue el orden Viajes, Restaurante, Envíos, Supermercado', () {
      expect(
        passengerServiceBarState(
          [_m('ride', soon: true), _m('delivery'), _m('market', soon: false)],
        ).initial,
        'restaurants',
      );
      expect(passengerServiceBarState([_m('delivery')]).initial, 'delivery');
      expect(passengerServiceBarState([]).initial, isNull);
    });

    test('visible respeta el orden del panel y omite Muy pronto', () {
      final s = passengerServiceBarState(
        [_m('ride'), _m('delivery', soon: true), _m('market')],
        marketModules: {'restaurants': 'active', 'markets': 'active'},
        order: ['markets', 'ride', 'delivery', 'restaurants'],
      );
      expect(s.visible, ['markets', 'ride', 'restaurants']);
      expect(s.initial, 'markets');
      expect(s.soon, {'delivery'});
    });

    test('un solo servicio activo: visible de largo 1', () {
      final s = passengerServiceBarState([_m('ride')]);
      expect(s.visible, ['ride']);
      expect(s.initial, 'ride');
    });

    test('sin orden: visible en el orden normal', () {
      final s = passengerServiceBarState(
        [_m('ride'), _m('delivery'), _m('market')],
      );
      expect(s.visible, ['ride', 'restaurants', 'delivery', 'markets']);
    });

    test('passengerServiceBarOrderOf normaliza el orden', () {
      const normal = ['ride', 'restaurants', 'delivery', 'markets'];
      expect(passengerServiceBarOrderOf(null), normal);
      expect(passengerServiceBarOrderOf({'landing': {}}), normal);
      expect(passengerServiceBarOrderOf({'landing': {'service_bar_order': 'x'}}),
          normal);
      expect(
        passengerServiceBarOrderOf({
          'landing': {
            'service_bar_order': ['delivery', 'zzz', 'delivery', 'ride']
          }
        }),
        ['delivery', 'ride', 'restaurants', 'markets'],
      );
    });

    test('passengerMarketModulesOf lee landing.market_modules', () {
      expect(passengerMarketModulesOf(null), isNull);
      expect(passengerMarketModulesOf({'landing': {}}), isNull);
      expect(
        passengerMarketModulesOf({
          'landing': {'market_modules': {'markets': 'active'}}
        }),
        {'markets': 'active'},
      );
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

    testWidgets('solo dibuja las claves visibles, en orden', (t) async {
      await t.pumpWidget(MaterialApp(
        home: Scaffold(
          bottomNavigationBar: PassengerServiceBar(
            selectedKey: 'delivery',
            keys: const ['delivery', 'ride'],
            onSelect: (_) {},
          ),
        ),
      ));
      expect(find.text('Envíos'), findsOneWidget);
      expect(find.text('Viajes'), findsOneWidget);
      expect(find.text('Restaurante'), findsNothing);
      expect(find.text('Supermercado'), findsNothing);
      expect(find.text('Muy pronto'), findsNothing);
      expect(t.getTopLeft(find.text('Envíos')).dx,
          lessThan(t.getTopLeft(find.text('Viajes')).dx));
    });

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

// El botón de cuenta abre Perfil directo (sin hoja «Mi cuenta»).
void passengerAccountButtonContract() {
  test('el botón de cuenta abre Perfil directamente', () {
    final src = File('lib/connected_experience.dart').readAsStringSync();
    expect(src, isNot(contains('_openAccountSheet')));
    expect(src, isNot(contains("'Mi cuenta'")));
    expect(src, contains('PassengerAccountButton(onPressed: _openProfile)'));
    final hub = File('lib/express_account_pages.dart').readAsStringSync();
    expect(hub, contains('Mis pedidos de comida y súper'));
  });
}
