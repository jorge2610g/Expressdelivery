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
}
