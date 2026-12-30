import 'dart:io';

import 'package:expressdelivery/parcel_terms_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<List<bool>> open(WidgetTester t,
      {Size size = const Size(390, 844),
      double scale = 1,
      bool dark = false}) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final results = <bool>[];
    await t.pumpWidget(MaterialApp(
      theme: ThemeData(brightness: dark ? Brightness.dark : Brightness.light),
      builder: (context, page) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(scale)),
        child: page!,
      ),
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async =>
                results.add(await showParcelTermsDialog(context)),
            child: const Text('Envíos'),
          ),
        ),
      ),
    ));
    await t.tap(find.text('Envíos'));
    await t.pumpAndSettle();
    return results;
  }

  final accept = find.widgetWithText(FilledButton, 'Aceptar y continuar');
  final check = find.byKey(const ValueKey('parcel-terms-check'));
  bool enabled(WidgetTester t) => t.widget<FilledButton>(accept).enabled;

  testWidgets('sin marcar, el botón está apagado y tocar fuera no cierra',
      (t) async {
    final results = await open(t);
    expect(find.text('Antes de enviar tu paquete'), findsOneWidget);
    expect(find.text('Máximo 10 kilos'), findsOneWidget);
    expect(find.textContaining('mochila'), findsNothing);
    expect(find.text('Está prohibido enviar'), findsOneWidget);
    expect(enabled(t), isFalse);
    await t.tapAt(const Offset(4, 4));
    await t.pumpAndSettle();
    expect(find.byType(ParcelTermsDialog), findsOneWidget);
    expect(results, isEmpty);
  });

  testWidgets('al marcar la casilla se activa y devuelve aceptado', (t) async {
    final semantics = t.ensureSemantics();
    final results = await open(t, dark: true);
    expect(
        t.getSemantics(check),
        containsSemantics(
          hasCheckedState: true,
          isChecked: false,
          hasTapAction: true,
        ));
    // Toda la fila marca, también el texto.
    final text = find.textContaining('Acepto las condiciones');
    await t.ensureVisible(text);
    await t.pumpAndSettle();
    await t.tap(text);
    await t.pump();
    expect(enabled(t), isTrue);
    await t.ensureVisible(accept);
    await t.pumpAndSettle();
    await t.tap(accept);
    await t.pumpAndSettle();
    expect(results, [true]);
    semantics.dispose();

    // La siguiente vez vuelve a salir sin marcar.
    await t.tap(find.text('Envíos'));
    await t.pumpAndSettle();
    expect(enabled(t), isFalse);
  });

  testWidgets('el botón atrás de Android devuelve no aceptado', (t) async {
    final results = await open(t);
    await t.ensureVisible(check);
    await t.pumpAndSettle();
    await t.tap(check);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.byType(ParcelTermsDialog), findsNothing);
    expect(results, [false]);
  });

  testWidgets('«Volver» devuelve no aceptado', (t) async {
    final results = await open(t);
    await t.ensureVisible(find.text('Volver'));
    await t.pumpAndSettle();
    await t.tap(find.text('Volver'));
    await t.pumpAndSettle();
    expect(results, [false]);
  });

  testWidgets('320 px con letra grande: se desplaza y se puede aceptar',
      (t) async {
    final results = await open(t, size: const Size(320, 560), scale: 2);
    expect(t.takeException(), isNull);
    await t.ensureVisible(check);
    await t.pumpAndSettle();
    await t.tap(check);
    await t.pump();
    await t.ensureVisible(accept);
    await t.pumpAndSettle();
    await t.tap(accept);
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(results, [true]);
  });

  test('las entradas a Envíos del mapa pasan por las condiciones', () {
    final src = File('lib/video_style_home.dart').readAsStringSync();
    String body(String start) {
      final i = src.indexOf(start);
      expect(i, greaterThan(0), reason: start);
      return src.substring(i, i + 900);
    }

    for (final entry in [
      'void _setServiceType(String value',
      'Future<void> _openService(String key)',
      'Future<void> _pickDestination(',
      'Future<void> _openRoute(',
      'void _applySavedPlace(',
      'Future<void> _createServiceBody()',
    ]) {
      expect(body(entry), matches(RegExp('_ensureParcelTerms\\(|_askParcelTermsFirst\\(')),
          reason: entry);
    }
  });
}
