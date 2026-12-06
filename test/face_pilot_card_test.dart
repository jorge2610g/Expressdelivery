import 'dart:typed_data';

import 'package:expressdelivery/face_pilot_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _app(FacePilotInvoker invoker) => MaterialApp(
  home: Scaffold(
    body: SingleChildScrollView(
      child: FacePilotCard(
        invoker: invoker,
        picker: ({required bool selfie}) async =>
            Uint8List.fromList([0xff, 0xd8, 0xff, selfie ? 1 : 2]),
      ),
    ),
  ),
);

Future<void> _fill(WidgetTester t) async {
  await t.tap(find.byKey(const ValueKey('face-pilot-selfie')));
  await t.pump();
  await t.tap(find.byKey(const ValueKey('face-pilot-document')));
  await t.pump();
}

void main() {
  test('solo es visible con el interruptor encendido y cuenta de Prueba', () {
    expect(facePilotVisible(enabled: true, previewMode: true), isTrue);
    expect(facePilotVisible(enabled: false, previewMode: true), isFalse);
    expect(facePilotVisible(enabled: true, previewMode: false), isFalse);
  });

  testWidgets('envía y muestra el resultado simple', (tester) async {
    Map<String, dynamic>? sent;
    await tester.pumpWidget(
      _app((body) async {
        sent = body;
        return {
          'ok': true,
          'is_live': true,
          'similarity_percent': 91.5,
          'decision': 'pass',
        };
      }),
    );
    FilledButton send() =>
        tester.widget(find.byKey(const ValueKey('face-pilot-send')));
    expect(send().onPressed, isNull);
    await _fill(tester);
    expect(send().onPressed, isNotNull);
    await tester.tap(find.byKey(const ValueKey('face-pilot-send')));
    await tester.pumpAndSettle();
    expect(sent!.keys, containsAll(['selfie_base64', 'document_base64']));
    expect(find.text('Es una persona real: sí'), findsOneWidget);
    expect(find.text('Coincide con el carnet: 91.5 %'), findsOneWidget);
    expect(find.text('Decisión sugerida: Aprobaría'), findsOneWidget);
    expect(find.textContaining('Luxand'), findsNothing);
  });

  testWidgets('muestra el límite mensual en español claro', (tester) async {
    await tester.pumpWidget(
      _app((_) async => {'ok': false, 'error': 'monthly_cap'}),
    );
    await _fill(tester);
    await tester.tap(find.byKey(const ValueKey('face-pilot-send')));
    await tester.pumpAndSettle();
    expect(
      find.text('Se alcanzó el límite de pruebas de este mes.'),
      findsOneWidget,
    );
  });

  testWidgets('un fallo de red no rompe la pantalla', (tester) async {
    await tester.pumpWidget(_app((_) async => throw Exception('sin red')));
    await _fill(tester);
    await tester.tap(find.byKey(const ValueKey('face-pilot-send')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('face-pilot-error')), findsOneWidget);
  });
}
