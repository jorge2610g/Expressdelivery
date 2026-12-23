import 'dart:io';

import 'package:expressdelivery/market_category_switch.dart';
import 'package:expressdelivery/passenger_service_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('«Ver carrito» queda encima de la barra con franja de gestos',
      (t) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    t.view.padding = const FakeViewPadding(bottom: 48);
    t.view.viewPadding = const FakeViewPadding(bottom: 48);
    addTearDown(t.view.reset);
    final scroll = PassengerBarScroll();
    addTearDown(scroll.dispose);
    await t.pumpWidget(MaterialApp(
      home: Scaffold(
        extendBody: true,
        bottomNavigationBar: PassengerTabBar(selected: 0, onSelect: (_) {}),
        body: PassengerBarScope(
          scroll: scroll,
          // La portada trae su propio Scaffold, como en la app.
          child: const Scaffold(
            body: Stack(children: [
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: PassengerAboveBar(
                  child: SizedBox(key: ValueKey('carrito'), height: 52),
                ),
              ),
            ]),
          ),
        ),
      ),
    ));
    final cart = t.getRect(find.byKey(const ValueKey('carrito')));
    final bar = t.getRect(find.byKey(const ValueKey('passenger-tab-bar')));
    expect(cart.bottom, lessThanOrEqualTo(bar.top - 8));
  });

  testWidgets('el selector pasa de Restaurante a Súper', (t) async {
    final tapped = <String>[];
    await t.pumpWidget(MaterialApp(
      home: Scaffold(
        body: MarketCategorySwitch(
          categories: const ['restaurants', 'markets'],
          selected: 'restaurants',
          onSelect: tapped.add,
        ),
      ),
    ));
    // Área cómoda para el dedo.
    expect(
        t.getSize(find.byKey(const ValueKey('market-switch-markets'))).height,
        greaterThanOrEqualTo(44));
    await t.tap(find.text('Restaurante'));
    expect(tapped, isEmpty);
    await t.tap(find.text('Súper'));
    expect(tapped, ['markets']);
  });

  test('el selector solo sale sin Viajes ni Envíos', () {
    final src = File('lib/connected_experience.dart').readAsStringSync();
    expect(src, contains('switchCategories: _hasMapService\n            ? const []'));
    expect(src, contains('onSwitchCategory: _openMarketService,'));
  });
}
