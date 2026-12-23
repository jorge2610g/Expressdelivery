import 'dart:io';

import 'package:expressdelivery/market_category_switch.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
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
    expect(src, contains('showInProgress: !_hasMapService,'));
  });
}
