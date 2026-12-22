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

  testWidgets('lista: una sola secuencia, pastilla Nuevo y filtro', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData.dark(),
      home: DriverTutorialsPage(loader: sample),
    ));
    await tester.pumpAndSettle();
    expect(find.text('NUEVOS'), findsNothing);
    expect(find.text('ANTERIORES'), findsNothing);
    expect(find.text('Nuevo'), findsOneWidget);
    expect(find.text('Cómo retirar tu saldo'), findsOneWidget);
    expect(find.text('Visto'), findsOneWidget);
    await tester.tap(find.text('Billetera'));
    await tester.pumpAndSettle();
    expect(find.text('Ponerte en línea'), findsNothing);
    expect(find.text('Cómo retirar tu saldo'), findsOneWidget);
  });

  List<DriverTutorial> mixed() => [
        DriverTutorial.fromJson({'id': 'c', 'title': 'C', 'video_path': 'v',
          'sort_order': 3, 'required': true, 'category': 'viajes'}),
        DriverTutorial.fromJson({'id': 'a', 'title': 'A', 'video_path': 'v',
          'sort_order': 1, 'is_new': true, 'category': 'billetera'}),
        DriverTutorial.fromJson({'id': 'b', 'title': 'B', 'video_path': 'v',
          'sort_order': 2, 'required': true, 'is_new': true, 'category': 'viajes'}),
        DriverTutorial.fromJson({'id': 'd', 'title': 'D', 'video_path': 'v',
          'sort_order': 4, 'completed': true, 'category': 'viajes'}),
      ];

  test('driverTutorialSequence ordena por sort_order y filtra', () {
    expect(driverTutorialSequence(mixed(), 'all').map((e) => e.id),
        ['b', 'c', 'a', 'd']);
    final v = driverTutorialSequence(mixed(), 'viajes');
    expect(v.map((e) => e.id), ['b', 'c', 'd']);
    // El siguiente de B en la secuencia filtrada es C, y la cadena llega a D.
    const p = DriverTutorialPlayerPage;
    expect(p, isNotNull);
    final page = DriverTutorialPlayerPage(
        service: null, tutorial: v[0], sequence: v, index: 0);
    expect(page.next?.id, 'c');
    final last = DriverTutorialPlayerPage(
        service: null, tutorial: v[2], sequence: v, index: 2);
    expect(last.next, isNull);
  });

  test('obligatorio con sortOrder mayor sale antes que no obligatorio', () {
    final r = driverTutorialSequence([
      DriverTutorial.fromJson({'id': 'opt', 'title': 'A', 'video_path': 'v',
        'sort_order': 1, 'required': false}),
      DriverTutorial.fromJson({'id': 'req', 'title': 'Z', 'video_path': 'v',
        'sort_order': 9, 'required': true}),
    ], 'all');
    expect(r.map((e) => e.id), ['req', 'opt']);
  });

  testWidgets('la lista sale en orden de sort_order con mezcla', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: DriverTutorialsPage(loader: () async => mixed()),
    ));
    await tester.pumpAndSettle();
    double y(String id) =>
        tester.getTopLeft(find.byKey(ValueKey('tutorial-$id'))).dy;
    expect(y('b') < y('c'), isTrue);
    expect(y('c') < y('a'), isTrue);
    expect(y('a') < y('d'), isTrue);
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
    expect(find.text('General · Opcional'), findsOneWidget);
    expect(find.text('Pendiente'), findsOneWidget);
    expect(find.text('Te falta 1 video obligatorio'), findsOneWidget);
    expect(find.textContaining('Para conectarte'), findsOneWidget);
  });
}
