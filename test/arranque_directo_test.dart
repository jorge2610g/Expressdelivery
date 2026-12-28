import 'dart:io';

import 'package:expressdelivery/express_splash.dart';
import 'package:expressdelivery/passenger_category_art.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final html = File('web/index.html').readAsStringSync();

  test('la página dibuja el mismo logo que la app', () {
    expect(html, contains('class="relleno" d="$expressLogoPathData"'));
    expect('pathLength="1"'.allMatches(html), hasLength(3));
    expect(html, contains("html.arranque body { background-color: #fff; }"));
  });

  test('la página usa las mismas fechas de Navidad', () {
    expect(
      html,
      contains(
        '(mes === $passengerChristmasStartMonth && dia >= $passengerChristmasStartDay) || '
        '(mes === $passengerChristmasEndMonth && dia <= $passengerChristmasEndDay)',
      ),
    );
  });

  test('lo quita la app, y no va en el portal ni en la presentación', () {
    expect(html, contains('window.expressSplashEnd = function'));
    expect(html, contains("getAttribute('href') !== '/') return;\n      var html"));
    expect(html.indexOf('id="arranque"'), lessThan(html.indexOf('expressVectorMap')));
  });

  test('Android abre en blanco y sin ícono, también en oscuro', () {
    final script = File(
      '.github/scripts/prepare_android_branding.py',
    ).readAsStringSync();
    expect(script, contains('("values", "values-night")'));
    expect(script, contains('windowSplashScreenAnimatedIcon">@android:color/transparent'));
  });
}
