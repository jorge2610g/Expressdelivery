import 'package:expressdelivery/passenger_free_trip_banner.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _pump(WidgetTester tester, FreeTripBackground background,
    {double width = 354, double text = 1, VoidCallback? onTap}) async {
  await tester.pumpWidget(MaterialApp(
    home: MediaQuery(
      data: MediaQueryData(
          textScaler: TextScaler.linear(text), disableAnimations: true),
      child: Scaffold(
        body: Center(
          child: SizedBox(
            width: width,
            child: PassengerFreeTripBanner(
                onTap: onTap ?? () {}, background: background),
          ),
        ),
      ),
    ),
  ));
  await tester.pump();
}

void main() {
  test('sin datos o con un fondo desconocido queda el azul', () {
    expect(FreeTripBackground.fromJson(null).christmas, isFalse);
    final image = FreeTripBackground.fromJson(
        {'style': 'image', 'image_url': 'http://sin-seguridad'});
    expect(image.hasImage, isFalse);
    expect(FreeTripBackground.fromJson({'style': 'christmas'}).christmas, isTrue);
  });

  testWidgets('azul muestra el regalo', (tester) async {
    await _pump(tester, FreeTripBackground.blue);
    expect(find.byIcon(Icons.card_giftcard_rounded), findsOneWidget);
    expect(find.byKey(const ValueKey('free-trip-christmas')), findsNothing);
  });

  for (final (width, text) in [(354.0, 1.0), (284.0, 1.6)]) {
    testWidgets('Navidad entra a $width y texto x$text', (tester) async {
      var taps = 0;
      await _pump(tester, const FreeTripBackground('christmas'),
          width: width, text: text, onTap: () => taps++);
      expect(tester.takeException(), isNull);
      expect(find.byKey(const ValueKey('free-trip-christmas')), findsOneWidget);
      expect(find.byIcon(Icons.card_giftcard_rounded), findsNothing);
      if (text == 1) {
        expect(
            tester
                .getSize(find.byKey(const ValueKey('passenger-home-free-trip')))
                .height,
            greaterThanOrEqualTo(112));
      }
      await tester.tap(find.byKey(const ValueKey('passenger-home-free-trip')));
      expect(taps, 1);
    });
  }

  testWidgets('imagen que no carga deja el azul y el texto', (tester) async {
    await _pump(tester,
        const FreeTripBackground('image', 'https://ejemplo.test/fondo.png'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Tu próximo viaje es gratis'), findsOneWidget);
  });

  testWidgets('la variante azul mide igual que las otras', (tester) async {
    await _pump(tester, FreeTripBackground.blue);
    expect(
      tester
          .getSize(find.byKey(const ValueKey('passenger-home-free-trip')))
          .height,
      greaterThanOrEqualTo(112),
    );
    final title = tester.widget<Text>(find.text('Tu próximo viaje es gratis'));
    expect(title.style?.fontSize, 16);
  });
}
