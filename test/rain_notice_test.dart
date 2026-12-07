import 'package:expressdelivery/rain_notice.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

void main() {
  const rain = RainStatus(rainingNow: true, rainSoon: false);
  const dry = RainStatus(rainingNow: false, rainSoon: false);
  const soon = RainStatus(rainingNow: false, rainSoon: true);

  test('se muestra solo cerca de Trinidad y con lluvia', () {
    expect(shouldShowRainNotice(rain, kTrinidadBeni), isTrue);
    expect(shouldShowRainNotice(soon, const LatLng(-14.85, -64.92)), isTrue);
    expect(shouldShowRainNotice(dry, kTrinidadBeni), isFalse);
    expect(
      shouldShowRainNotice(rain, const LatLng(-20.2, -70.14)),
      isFalse,
    ); // Iquique
    expect(shouldShowRainNotice(rain, null), isFalse);
    expect(shouldShowRainNotice(null, kTrinidadBeni), isFalse);
  });

  test('lee la respuesta y los textos', () {
    expect(RainStatus.fromJson({'ok': false}), isNull);
    final s = RainStatus.fromJson({
      'ok': true,
      'raining_now': true,
      'rain_soon': false,
    })!;
    expect(s.rainingNow, isTrue);
    expect(rainNoticeText(s, driver: true), contains('precaución'));
    expect(rainNoticeText(soon, driver: false), contains('pronto'));
  });

  test('línea del adicional sin precio por km', () {
    expect(rainSurchargeLabel(1), 'Adicional por lluvia + Bs 1.00');
    expect(rainSurchargeLabel(5.5), isNot(contains('km')));
  });

  testWidgets('la línea del adicional se ve con su texto', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: RainSurchargeLine(text: 'Adicional por lluvia + Bs 1.18'),
      ),
    ));
    expect(find.text('Adicional por lluvia + Bs 1.18'), findsOneWidget);
    expect(find.byIcon(Icons.water_drop), findsOneWidget);
  });
}
