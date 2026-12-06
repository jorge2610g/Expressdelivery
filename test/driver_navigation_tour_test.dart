import 'dart:io';

import 'package:expressdelivery/driver_navigation_tour.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Widget host(VoidCallback onFinish) => MaterialApp(
        home: Scaffold(
          body: DriverNavigationTour(navButtonRect: () => null, onFinish: onFinish),
        ),
      );

  testWidgets('recorre los seis pasos y termina con Entendido', (tester) async {
    var finished = 0;
    await tester.pumpWidget(host(() => finished++));
    for (var i = 0; i < 6; i++) {
      expect(find.text(driverNavigationTourSteps[i].title), findsOneWidget);
      expect(find.text('${i + 1} de 6'), findsOneWidget);
      await tester.tap(find.text(i == 5 ? 'Entendido' : 'Siguiente'));
      await tester.pump();
    }
    expect(finished, 1);
  });

  testWidgets('Omitir cierra la guía', (tester) async {
    var finished = 0;
    await tester.pumpWidget(host(() => finished++));
    await tester.tap(find.text('Omitir'));
    expect(finished, 1);
  });

  test('el ya visto se guarda por dispositivo', () async {
    expect(await driverNavigationTourSeen(), isFalse);
    await markDriverNavigationTourSeen();
    expect(await driverNavigationTourSeen(), isTrue);
  });

  test('la pantalla del conductor la abre una vez y desde el menú', () {
    final src = File('lib/video_style_home.dart').readAsStringSync();
    expect(src, contains('_maybeOpenDriverNavTour'));
    expect(src, contains('Ver guía otra vez'));
    expect(src, contains('driverPopupRide == null &&'));
  });
}
