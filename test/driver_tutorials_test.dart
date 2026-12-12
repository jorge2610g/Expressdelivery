import 'package:expressdelivery/driver_tutorials_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  mandatoryTutorialTests();
  test('duración legible', () {
    expect(formatTutorialDuration(160), '2:40');
    expect(formatTutorialDuration(65), '1:05');
    expect(formatTutorialDuration(3725), '1:02:05');
    expect(formatTutorialDuration(null), '');
  });

  test('categoría desconocida cae en General', () {
    expect(tutorialCategoryLabel('billetera'), 'Billetera');
    expect(tutorialCategoryLabel('otra'), 'General');
  });

  test('fromJson y progreso', () {
    final t = DriverTutorial.fromJson({
      'id': 'a',
      'title': 'Uno',
      'steps': ['x', 'y'],
      'category': 'viajes',
      'video_path': 'videos/a.mp4',
      'duration_seconds': 200,
      'progress_seconds': 50,
      'completed': false,
      'is_new': false,
    });
    expect(t.steps.length, 2);
    expect(t.progressFraction, closeTo(.25, .001));
    final done = DriverTutorial.fromJson({
      'id': 'b', 'title': 'Dos', 'video_path': 'v', 'completed': true,
    });
    expect(done.progressFraction, 1);
    expect(done.isNew, false);
  });

  Future<List<DriverTutorial>> sample() async => [
        DriverTutorial.fromJson({
          'id': '1', 'title': 'Cómo retirar tu saldo', 'category': 'billetera',
          'video_path': 'v1', 'duration_seconds': 160, 'is_new': true,
        }),
        DriverTutorial.fromJson({
          'id': '2', 'title': 'Ponerte en línea', 'category': 'primeros_pasos',
          'video_path': 'v2', 'duration_seconds': 190, 'completed': true,
        }),
      ];

  testWidgets('lista: Nuevos, Anteriores y filtro por categoría', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData.dark(),
      home: DriverTutorialsPage(loader: sample),
    ));
    await tester.pumpAndSettle();
    expect(find.text('NUEVOS'), findsOneWidget);
    expect(find.text('ANTERIORES'), findsOneWidget);
    expect(find.text('Cómo retirar tu saldo'), findsOneWidget);
    expect(find.text('Visto'), findsOneWidget);
    await tester.tap(find.widgetWithText(ChoiceChip, 'Billetera'));
    await tester.pumpAndSettle();
    expect(find.text('Ponerte en línea'), findsNothing);
    expect(find.text('Cómo retirar tu saldo'), findsOneWidget);
  });

  testWidgets('sin videos para la zona muestra el aviso', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: DriverTutorialsPage(loader: () async => <DriverTutorial>[]),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Todavía no hay tutoriales para tu zona.'), findsOneWidget);
  });
}

void mandatoryTutorialTests() {
  testWidgets('obligatorio/opcional, pendiente y aviso de conexión', (tester) async {
    Future<List<DriverTutorial>> items() async => [
          DriverTutorial.fromJson({
            'id': '1', 'title': 'Reglas básicas', 'video_path': 'v1',
            'required': true, 'completed': false,
          }),
          DriverTutorial.fromJson({
            'id': '2', 'title': 'Truco extra', 'video_path': 'v2',
            'required': false, 'completed': false,
          }),
        ];
    await tester.pumpWidget(MaterialApp(
      home: DriverTutorialsPage(loader: items, mustWatch: true),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Obligatorio'), findsOneWidget);
    expect(find.text('Opcional'), findsOneWidget);
    expect(find.text('Pendiente'), findsNWidgets(2));
    expect(find.textContaining('Te faltan 1'), findsOneWidget);
  });
}
