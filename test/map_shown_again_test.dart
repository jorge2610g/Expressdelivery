import 'dart:io';

import 'package:expressdelivery/map_shown_again.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _ms150 = Duration(milliseconds: 150);
const _ms350 = Duration(milliseconds: 350);
const _ms700 = Duration(milliseconds: 700);

void main() {
  var calls = 0;
  setUp(() => calls = 0);

  Widget tabs(int index) => Directionality(
    textDirection: TextDirection.ltr,
    child: IndexedStack(
      index: index,
      children: [
        MapShownAgain(onShown: () => calls++, child: const SizedBox()),
        const SizedBox(),
      ],
    ),
  );

  Future<void> expectFourCalls(WidgetTester tester) async {
    expect(calls, 1);
    await tester.pump(_ms150);
    expect(calls, 2);
    await tester.pump(_ms350);
    expect(calls, 3);
    await tester.pump(_ms700);
    expect(calls, 4);
  }

  testWidgets('no avisa en el primer montaje visible', (tester) async {
    await tester.pumpWidget(tabs(0));
    await tester.pump(const Duration(seconds: 2));
    expect(calls, 0);
  });

  testWidgets('al volver a la pestaña avisa y repasa tres veces', (
    tester,
  ) async {
    await tester.pumpWidget(tabs(1));
    await tester.pump(const Duration(seconds: 2));
    expect(calls, 0);
    await tester.pumpWidget(tabs(0));
    await expectFourCalls(tester);
    await tester.pump(const Duration(seconds: 2));
    expect(calls, 4);
  });

  testWidgets('ocultar antes de tiempo cancela los repasos', (tester) async {
    await tester.pumpWidget(tabs(1));
    await tester.pumpWidget(tabs(0));
    await tester.pump(_ms150);
    expect(calls, 2);
    await tester.pumpWidget(tabs(1));
    await tester.pump(const Duration(seconds: 2));
    expect(calls, 2);
  });

  testWidgets('avisa al volver de una ruta opaca', (tester) async {
    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigator,
        home: MapShownAgain(onShown: () => calls++, child: const SizedBox()),
      ),
    );
    navigator.currentState!.push(
      MaterialPageRoute<void>(builder: (_) => const Scaffold()),
    );
    await tester.pumpAndSettle();
    expect(calls, 0);
    navigator.currentState!.pop();
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 2));
    expect(calls, 4);
  });

  testWidgets('al volver a la app avisa solo si está visible', (tester) async {
    Future<void> leaveAndReturn() async {
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pump();
    }

    await tester.pumpWidget(tabs(1));
    await leaveAndReturn();
    await tester.pump(const Duration(seconds: 2));
    expect(calls, 0);

    await tester.pumpWidget(tabs(0));
    await tester.pump(const Duration(seconds: 2));
    calls = 0;
    await leaveAndReturn();
    await expectFourCalls(tester);
  });

  testWidgets('al quitarlo no quedan timers pendientes', (tester) async {
    await tester.pumpWidget(tabs(1));
    await tester.pumpWidget(tabs(0));
    expect(calls, 1);
    // El propio testWidgets falla si queda un Timer vivo al terminar.
    await tester.pumpWidget(const SizedBox());
    expect(calls, 1);
  });

  test('el mapa nativo pide otro cuadro al volver a verse', () {
    final src = File(
      'lib/mapbox_native_basemap_native.dart',
    ).readAsStringSync();
    expect(src, contains('final map = MapShownAgain('));
    expect(src, contains('onShown: _repaintOnReturn,'));
    final start = src.indexOf('void _repaintOnReturn()');
    final body = src.substring(
      start,
      src.indexOf('Matrix4 _compensation', start),
    );
    expect(body, contains('if (!mounted || _map == null) return;'));
    expect(body, contains('_frame.value++;'));
    expect(body, contains('_moveNativeCamera()'));
    expect(body, contains('_repaintNative()'));
  });
}
