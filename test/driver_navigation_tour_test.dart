import 'dart:io';

import 'package:expressdelivery/driver_navigation_tour.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  // Pantalla del conductor simplificada con los elementos reales medidos.
  Widget screen({
    required bool navActive,
    required VoidCallback onFinish,
    required VoidCallback onMapTap,
    double textScale = 1.0,
  }) {
    final closed = ValueNotifier(false);
    return MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: ListenableBuilder(
        listenable: closed,
        builder: (context, _) {
          final size = MediaQuery.sizeOf(context);
          return Scaffold(
            body: Stack(
              children: [
                Positioned.fill(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: onMapTap,
                    child: const ColoredBox(color: Color(0xFFE0E0E0)),
                  ),
                ),
                if (navActive)
                  Positioned(
                    top: 40,
                    left: 10,
                    right: 10,
                    child: KeyedSubtree(
                      key: DriverTourKeys.banner,
                      child: const SizedBox(
                        height: 84,
                        child: ColoredBox(color: Colors.black),
                      ),
                    ),
                  ),
                if (navActive)
                  Positioned(
                    left: 14,
                    bottom: 300,
                    child: KeyedSubtree(
                      key: DriverTourKeys.voice,
                      child: const SizedBox(
                        width: 48,
                        height: 48,
                        child: ColoredBox(color: Colors.white),
                      ),
                    ),
                  ),
                if (navActive) ...[
                  Positioned(
                    right: 14,
                    bottom: 360,
                    child: KeyedSubtree(
                      key: DriverTourKeys.route,
                      child: const SizedBox(
                        width: 48,
                        height: 48,
                        child: ColoredBox(color: Colors.white),
                      ),
                    ),
                  ),
                  Positioned(
                    right: 14,
                    bottom: 300,
                    child: KeyedSubtree(
                      key: DriverTourKeys.locate,
                      child: const SizedBox(
                        width: 48,
                        height: 48,
                        child: ColoredBox(color: Colors.white),
                      ),
                    ),
                  ),
                ],
                // Panel inferior con su altura real (~270) y el botón Salir.
                Align(
                  alignment: Alignment.bottomCenter,
                  child: KeyedSubtree(
                    key: DriverTourKeys.panel,
                    child: SizedBox(
                      width: size.width,
                      height: 270,
                      child: Material(
                        color: Colors.white,
                        child: Align(
                          alignment: Alignment.bottomLeft,
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: KeyedSubtree(
                              key: DriverTourKeys.exit,
                              child: const SizedBox(
                                width: 150,
                                height: 46,
                                child: ColoredBox(color: Colors.red),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                if (!closed.value)
                  Positioned.fill(
                    child: DriverNavigationTour(
                      navActive: navActive,
                      onFinish: () {
                        onFinish();
                        closed.value = true;
                      },
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> setPhone(WidgetTester tester, Size logical) async {
    tester.view.physicalSize = logical * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
  }

  const phones = {
    '360x800': Size(360, 800),
    '412x915': Size(412, 915),
    '390x844': Size(390, 844),
  };

  for (final e in phones.entries) {
    testWidgets(
      'tarjeta visible, fuera del panel y con el mapa tocable (${e.key})',
      (tester) async {
        await setPhone(tester, e.value);
        var finished = 0, mapTaps = 0;
        await tester.pumpWidget(
          screen(
            navActive: true,
            onFinish: () => finished++,
            onMapTap: () => mapTaps++,
            textScale: 1.3,
          ),
        );
        await tester.pump(const Duration(milliseconds: 300));
        final panelTop = e.value.height - 270;
        for (var i = 0; i < 5; i++) {
          final card = tester.getRect(find.byType(SingleChildScrollView));
          final next = find.text(i == 4 ? 'Entendido' : 'Siguiente');
          expect(next, findsOneWidget, reason: 'paso ${i + 1}');
          final all = [find.text('Omitir'), next];
          for (final f in all) {
            final r = tester.getRect(f);
            expect(r.top, greaterThanOrEqualTo(0));
            expect(
              r.bottom,
              lessThanOrEqualTo(panelTop + 0.5),
              reason: 'botón detrás del panel',
            );
            expect(r.right, lessThanOrEqualTo(e.value.width));
          }
          expect(card.bottom, lessThanOrEqualTo(panelTop));
          expect(card.left, greaterThanOrEqualTo(0));
          expect(card.right, lessThanOrEqualTo(e.value.width));
          expect(tester.takeException(), isNull);
          await tester.tap(next);
          await tester.pump(const Duration(milliseconds: 300));
        }
        expect(finished, 1);
        // Sin capa: el mapa recibe el toque.
        await tester.tapAt(const Offset(200, 400));
        expect(mapTaps, 1);
      },
    );
  }

  testWidgets('tocar el mapa pasa al mapa y además cierra la guía', (
    tester,
  ) async {
    await setPhone(tester, const Size(390, 844));
    var finished = 0, mapTaps = 0;
    await tester.pumpWidget(
      screen(
        navActive: true,
        onFinish: () => finished++,
        onMapTap: () => mapTaps++,
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tapAt(const Offset(200, 400));
    expect(mapTaps, 1);
    expect(finished, 1);
  });

  testWidgets('tocar la tarjeta no la cierra; Omitir sí', (tester) async {
    await setPhone(tester, const Size(390, 844));
    var finished = 0;
    await tester.pumpWidget(
      screen(navActive: true, onFinish: () => finished++, onMapTap: () {}),
    );
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Sigue la flecha de arriba'));
    expect(finished, 0);
    await tester.tap(find.text('Omitir'));
    expect(finished, 1);
  });

  testWidgets('el botón atrás cierra la guía', (tester) async {
    await setPhone(tester, const Size(390, 844));
    var finished = 0;
    await tester.pumpWidget(
      screen(navActive: true, onFinish: () => finished++, onMapTap: () {}),
    );
    await tester.pump(const Duration(milliseconds: 300));
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(finished, 1);
  });

  testWidgets('un paso cuyo elemento no existe se omite', (tester) async {
    await setPhone(tester, const Size(390, 844));
    await tester.pumpWidget(
      screen(navActive: true, onFinish: () {}, onMapTap: () {}),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Sigue la flecha de arriba'), findsOneWidget);
    await tester.tap(find.text('Siguiente'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Voz de la ruta'), findsOneWidget);
  });

  test('el ya visto se guarda por dispositivo', () async {
    expect(await driverNavigationTourSeen(), isFalse);
    await markDriverNavigationTourSeen();
    expect(await driverNavigationTourSeen(), isTrue);
  });

  test('la pantalla del conductor la abre al tocar Navegar, no al verlo', () {
    final src = File('lib/video_style_home.dart').readAsStringSync();
    expect(src, isNot(contains('Ver guía otra vez')));
    final calls = RegExp(r'_maybeOpenDriverNavTour\(\)').allMatches(src).length;
    expect(calls, 2); // definición + una llamada tras iniciar la navegación
    final start = src.indexOf('Future<void> _startDriverNavigation');
    final end = src.indexOf('void _onDriverPositionForNav');
    expect(src.substring(start, end), contains('_maybeOpenDriverNavTour();'));
    expect(src, contains('driverOfferPendingRideId == null) \n'.trim()));
  });
}
