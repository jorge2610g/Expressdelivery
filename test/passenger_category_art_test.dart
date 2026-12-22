import 'package:expressdelivery/express_splash.dart';
import 'package:expressdelivery/passenger_category_art.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _app(Widget child, {bool reduce = false, bool ticker = true}) =>
    MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: reduce),
        child: TickerMode(enabled: ticker, child: Scaffold(body: child)),
      ),
    );

String? _vehicle(WidgetTester t) {
  for (final k in ['moto', 'car']) {
    if (find.byKey(ValueKey('vehiculo-$k')).evaluate().isNotEmpty) return k;
  }
  return null;
}

void main() {
  test('temporada navideña: 1 de diciembre al 6 de enero inclusive', () {
    expect(passengerChristmasSeason(DateTime(2026, 11, 30)), isFalse);
    expect(passengerChristmasSeason(DateTime(2026, 12, 1)), isTrue);
    expect(passengerChristmasSeason(DateTime(2026, 12, 31)), isTrue);
    expect(passengerChristmasSeason(DateTime(2027, 1, 1)), isTrue);
    expect(passengerChristmasSeason(DateTime(2027, 1, 6)), isTrue);
    expect(passengerChristmasSeason(DateTime(2027, 1, 7)), isFalse);
    expect(passengerChristmasSeason(DateTime(2027, 6, 15)), isFalse);
  });

  testWidgets('con solo moto no hay movimiento ni temporizador', (t) async {
    await t.pumpWidget(_app(const PassengerCategoryArt(serviceKey: 'ride', rideVehicles: ['moto'])));
    expect(_vehicle(t), 'moto');
    await t.pump(const Duration(seconds: 7));
    expect(_vehicle(t), 'moto');
    expect(find.byKey(const ValueKey('persona')), findsOneWidget);
  });

  testWidgets('con solo auto muestra solo el auto', (t) async {
    await t.pumpWidget(_app(const PassengerCategoryArt(serviceKey: 'ride', rideVehicles: ['car'])));
    expect(_vehicle(t), 'car');
  });

  testWidgets('con moto y auto se turnan cada 3 s', (t) async {
    await t.pumpWidget(_app(const PassengerCategoryArt(serviceKey: 'ride', rideVehicles: ['moto', 'car'])));
    expect(_vehicle(t), 'moto');
    await t.pump(const Duration(seconds: 3));
    await t.pump(const Duration(milliseconds: 600));
    expect(_vehicle(t), 'car');
    await t.pump(const Duration(seconds: 3));
    await t.pump(const Duration(milliseconds: 600));
    expect(_vehicle(t), 'moto');
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('reducir movimiento deja el primero', (t) async {
    await t.pumpWidget(_app(const PassengerCategoryArt(serviceKey: 'ride', rideVehicles: ['car', 'moto']), reduce: true));
    await t.pump(const Duration(seconds: 7));
    expect(_vehicle(t), 'car');
  });

  testWidgets('con TickerMode apagado se pausa', (t) async {
    await t.pumpWidget(_app(const PassengerCategoryArt(serviceKey: 'ride', rideVehicles: ['moto', 'car']), ticker: false));
    await t.pump(const Duration(seconds: 7));
    expect(_vehicle(t), 'moto');
  });

  testWidgets('otros servicios y juego navideño', (t) async {
    await t.pumpWidget(_app(PassengerCategoryArt(serviceKey: 'markets', now: DateTime(2026, 12, 21))));
    final img = t.widget<Image>(find.byType(Image));
    expect((img.image as AssetImage).assetName, 'assets/categorias/cat_markets_navidad.webp');
    await t.pumpWidget(_app(PassengerCategoryArt(serviceKey: 'delivery', now: DateTime(2026, 6, 1))));
    final img2 = t.widget<Image>(find.byType(Image));
    expect((img2.image as AssetImage).assetName, 'assets/categorias/cat_delivery.webp');
  });

  testWidgets('arranque: dibuja el logo, se queda y el gorro solo en Navidad', (t) async {
    await t.pumpWidget(MaterialApp(home: ExpressSplashPage(now: DateTime(2026, 12, 21))));
    await t.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const ValueKey('logo-arranque')), findsOneWidget);
    await t.pump(const Duration(seconds: 3));
    expect(find.text('Express'), findsOneWidget);
    expect(find.byKey(const ValueKey('gorro-arranque')), findsOneWidget);
    await t.pumpWidget(MaterialApp(home: ExpressSplashPage(now: DateTime(2026, 6, 1))));
    await t.pump(const Duration(seconds: 2));
    expect(find.byKey(const ValueKey('gorro-arranque')), findsNothing);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('arranque con reducir movimiento muestra el logo ya dibujado', (t) async {
    await t.pumpWidget(MediaQuery(
      data: const MediaQueryData(disableAnimations: true),
      child: const MaterialApp(home: ExpressSplashPage()),
    ));
    await t.pump();
    expect(find.text('Express'), findsOneWidget);
  });
}
