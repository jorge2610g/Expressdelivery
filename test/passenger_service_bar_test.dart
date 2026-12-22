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

    test('inicial sigue el orden Viajes, Envíos, Restaurante, Súper', () {
      expect(
        passengerServiceBarState(
          [_m('ride', soon: true), _m('delivery'), _m('market', soon: false)],
        ).initial,
        'delivery',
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
      expect(s.visible, ['ride', 'delivery', 'restaurants', 'markets']);
    });

    test('passengerServiceBarOrderOf normaliza el orden', () {
      const normal = ['ride', 'delivery', 'restaurants', 'markets'];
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

  group('PassengerTabBar', () {
    testWidgets('muestra las cuatro secciones y avisa cuál se toca', (t) async {
      final selected = <int>[];
      await t.pumpWidget(MaterialApp(
        home: Scaffold(
          bottomNavigationBar:
              PassengerTabBar(selected: 0, onSelect: selected.add),
        ),
      ));
      for (final l in ['Inicio', 'Billetera', 'Historial', 'Perfil']) {
        expect(find.text(l), findsOneWidget);
      }
      await t.tap(find.text('Historial'));
      expect(selected, [2]);
    });

    testWidgets('lo que flota sobre la barra baja cuando ella se oculta',
        (t) async {
      final scroll = PassengerBarScroll();
      addTearDown(scroll.dispose);
      await t.pumpWidget(MaterialApp(
        home: PassengerBarScope(
          scroll: scroll,
          child: const Stack(children: [
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: PassengerAboveBar(
                child: SizedBox(key: ValueKey('carrito'), height: 50),
              ),
            ),
          ]),
        ),
      ));
      double bottom() =>
          t.getBottomLeft(find.byKey(const ValueKey('carrito'))).dy;
      expect(bottom(), 500);
      scroll.value = false;
      await t.pumpAndSettle();
      expect(bottom(), 584);
      scroll.value = true;
      await t.pumpAndSettle();
      expect(bottom(), 500);
    });

    testWidgets('se oculta al bajar, vuelve al subir y al cambiar de página',
        (t) async {
      final scroll = PassengerBarScroll();
      addTearDown(scroll.dispose);
      Future<void> pump(int page, {int rows = 40, bool reader = false}) =>
          t.pumpWidget(MaterialApp(
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(accessibleNavigation: reader),
              child: child!,
            ),
            home: Scaffold(
              extendBody: true,
              body: NotificationListener<UserScrollNotification>(
                onNotification: scroll.onScroll,
                child: ListView(
                  key: ValueKey('page-$page-$rows'),
                  children: [
                    SizedBox(
                      height: 80,
                      child: ListView(
                        key: const ValueKey('carrusel'),
                        scrollDirection: Axis.horizontal,
                        children: [
                          for (var i = 0; i < 30; i++)
                            const SizedBox(width: 80),
                        ],
                      ),
                    ),
                    for (var i = 0; i < rows; i++)
                      SizedBox(height: 60, child: Text('fila $i')),
                  ],
                ),
              ),
              bottomNavigationBar: PassengerBarAutoHide(
                scroll: scroll,
                page: page,
                child: PassengerTabBar(selected: 0, onSelect: (_) {}),
              ),
            ),
          ));
      final bar = find.byKey(const ValueKey('passenger-tab-bar'));
      double top() => t.getTopLeft(bar).dy;
      Future<void> drag(double dy) async {
        await t.dragFrom(const Offset(400, 300), Offset(0, dy));
        await t.pumpAndSettle();
      }

      await pump(0);
      final shown = top();
      await t.drag(find.byKey(const ValueKey('carrusel')), const Offset(-200, 0));
      await t.pumpAndSettle();
      expect(top(), shown, reason: 'un carrusel no la oculta');
      await drag(-250);
      expect(top(), greaterThanOrEqualTo(600));
      await drag(60);
      expect(top(), shown);
      await drag(-250);
      expect(top(), greaterThanOrEqualTo(600));
      await pump(1);
      await t.pumpAndSettle();
      expect(top(), shown);
      await pump(1, rows: 2);
      await drag(-250);
      expect(top(), shown, reason: 'sin nada más abajo no se oculta');
      await pump(2, reader: true);
      await drag(-250);
      expect(top(), shown, reason: 'con lector de pantalla no se oculta');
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

void passengerAccountButtonContract() {
  test('Perfil es una sección de la barra (sin hoja «Mi cuenta»)', () {
    final src = File('lib/connected_experience.dart').readAsStringSync();
    expect(src, isNot(contains('_openAccountSheet')));
    expect(src, isNot(contains("'Mi cuenta'")));
    expect(src, contains('PassengerTabBar('));
  });
}
