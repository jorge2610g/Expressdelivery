import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:expressdelivery/mode_chooser.dart';

void main() {
  group('shouldShowModeChooser', () {
    test('null y no conductor: se muestra', () {
      expect(
        shouldShowModeChooser({
          'mode_chosen_at': null,
          'active_mode': 'passenger',
        }, hasDriverProfile: false),
        isTrue,
      );
    });
    test('con fecha: no se muestra', () {
      expect(
        shouldShowModeChooser({
          'mode_chosen_at': '2026-01-01T00:00:00Z',
        }, hasDriverProfile: false),
        isFalse,
      );
    });
    test('conductor: no se muestra', () {
      expect(
        shouldShowModeChooser({'mode_chosen_at': null}, hasDriverProfile: true),
        isFalse,
      );
      expect(
        shouldShowModeChooser({
          'mode_chosen_at': null,
          'active_mode': 'driver',
        }, hasDriverProfile: false),
        isFalse,
      );
    });
    test('sin la columna (caché vieja): no se muestra', () {
      expect(
        shouldShowModeChooser({
          'active_mode': 'passenger',
        }, hasDriverProfile: false),
        isFalse,
      );
    });
  });

  testWidgets('pantalla con dos opciones y callbacks', (tester) async {
    var passenger = 0;
    var driver = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: ModeChooserPage(
          key: UniqueKey(),
          onPassenger: () => passenger++,
          onDriver: () async => driver++,
        ),
      ),
    );
    expect(find.text('¿Cómo quieres usar Express?'), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (w) =>
            w is Semantics &&
            w.properties.label == 'Pasajero' &&
            w.properties.button == true,
      ),
      findsOneWidget,
    );
    expect(
      find.byWidgetPredicate(
        (w) =>
            w is Semantics &&
            w.properties.label == 'Conductor' &&
            w.properties.button == true,
      ),
      findsOneWidget,
    );
    expect(
      find.text('Pide viajes, envíos y pedidos a domicilio'),
      findsOneWidget,
    );
    expect(find.text('Regístrate para conducir con Express'), findsOneWidget);
    expect(
      find.text('Puedes cambiar de modo cuando quieras desde tu perfil.'),
      findsOneWidget,
    );
    expect(find.byIcon(Icons.arrow_back_rounded), findsNothing);
    await tester.tap(find.byKey(const ValueKey('mode-passenger')));
    await tester.pump();
    expect(passenger, 1);
    // Doble toque: la guarda evita repetir el callback.
    await tester.tap(find.byKey(const ValueKey('mode-passenger')));
    await tester.pump();
    expect(passenger, 1);
    await tester.pumpWidget(
      MaterialApp(
        home: ModeChooserPage(
          key: UniqueKey(),
          onPassenger: () => passenger++,
          onDriver: () async => driver++,
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('mode-driver')));
    await tester.pump();
    expect(driver, 1);
  });

  testWidgets('texto grande en pantalla pequeña: sin desbordes', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(320, 568),
            textScaler: TextScaler.linear(2.0),
          ),
          child: ModeChooserPage(
            currentMode: 'driver',
            onPassenger: () {},
            onDriver: () async {},
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  test('contrato de la migración', () {
    final sql = File(
      'supabase/migrations/20261220200000_modo_inicial_elegido.sql',
    ).readAsStringSync();
    expect(
      sql,
      contains('add column if not exists mode_chosen_at timestamptz'),
    );
    expect(sql, contains('coalesce(created_at, now())'));
    expect(sql, contains('security definer'));
    expect(sql, contains('where id = auth.uid()'));
    expect(
      sql,
      contains(
        'revoke all on function public.mark_mode_chosen_v1() from public, anon',
      ),
    );
    expect(
      sql,
      contains(
        'grant execute on function public.mark_mode_chosen_v1() to authenticated',
      ),
    );
  });

  testWidgets('marca el modo actual al abrirse desde Cambiar de modo', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: ModeChooserPage(
          currentMode: 'driver',
          onPassenger: () {},
          onDriver: () async {},
        ),
      ),
    );
    expect(find.text('Modo actual'), findsOneWidget);
    expect(find.text('Entra a conducir con Express'), findsOneWidget);
    expect(find.byIcon(Icons.arrow_back_rounded), findsOneWidget);
  });

  test('los botones de perfil dicen solo Cambiar de modo', () {
    for (final f in [
      'lib/connected_experience.dart',
      'lib/express_account_pages.dart',
      'lib/video_style_home.dart',
    ]) {
      final src = File(f).readAsStringSync();
      expect(src, isNot(contains('Cambiar a modo')), reason: f);
      expect(src, contains('Cambiar de modo'), reason: f);
    }
    final exp = File('lib/connected_experience.dart').readAsStringSync();
    expect(exp, contains('onSwitchMode: _openModeChooser'));
    expect(exp, contains('_switchMode(\'driver\')'));
  });

  test('texto del conductor: perfil existente aunque esté en modo pasajero', () {
    expect(modeChooserDriverText(true, 'passenger'),
        'Entra a conducir con Express');
    expect(modeChooserDriverText(false, 'passenger'),
        'Regístrate para conducir con Express');
  });
}
