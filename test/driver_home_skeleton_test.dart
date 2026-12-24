import 'dart:io';

import 'package:expressdelivery/driver_home_pieces.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final scale in const [1.0, 1.3]) {
    testWidgets('mide lo mismo que la barra real (letra x$scale)', (t) async {
      Future<double> height(Widget child) async {
        await t.pumpWidget(MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(scale)),
            child: Scaffold(
              body: Align(
                alignment: Alignment.bottomCenter,
                // Ancho de sobra: la letra de las pruebas es el doble de ancha.
                child: SizedBox(
                  width: 700,
                  child: SingleChildScrollView(child: child),
                ),
              ),
            ),
          ),
        ));
        return t.getSize(find.byWidget(child)).height;
      }

      final skeleton = await height(const DriverHomeCardSkeleton());
      expect(await height(DriverSearchingCard(onTap: () {})),
          closeTo(skeleton, 2.5));
      expect(
        await height(DriverHomeCard(
          icon: Icons.inbox_rounded,
          title: 'Solicitudes',
          subtitle: 'Toca para verlas todas',
          count: 2,
          onTap: () {},
        )),
        closeTo(skeleton, 2.5),
      );
    });
  }

  for (final brightness in Brightness.values) {
    testWidgets('pantalla completa sin desbordes (${brightness.name})',
        (t) async {
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      for (final size in const [Size(320, 480), Size(390, 844)]) {
        t.view.physicalSize = size;
        await t.pumpWidget(MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: ThemeData(brightness: brightness),
          home: const DriverHomeSkeleton(),
        ));
        await t.pump(const Duration(milliseconds: 300));
        expect(t.takeException(), isNull);
        final card = t.getRect(find.byType(DriverHomeCardSkeleton));
        final bar =
            t.getRect(find.byKey(const ValueKey('passenger-tab-bar')));
        expect(card.bottom, lessThan(bar.top));
        expect(card.left, 12);
      }
    });
  }

  test('el Inicio del conductor usa el esqueleto de una fila', () {
    final home = File('lib/video_style_home.dart').readAsStringSync();
    expect(home, contains('child: const DriverHomeCardSkeleton()'));
    final shell = File('lib/connected_experience.dart').readAsStringSync();
    expect(shell, contains('const DriverHomeSkeleton()'));
  });
}
