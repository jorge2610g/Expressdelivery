import 'package:expressdelivery/passenger_schedule_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final fixedNow = DateTime(2026, 12, 21, 10, 0);

  Future<PassengerScheduleChoice?> open(
    WidgetTester tester, {
    DateTime? current,
    required void Function(PassengerScheduleChoice?) onResult,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                final r = await showModalBottomSheet<PassengerScheduleChoice>(
                  context: context,
                  isScrollControlled: true,
                  builder: (_) => PassengerScheduleSheet(
                    current: current,
                    clock: () => fixedNow,
                  ),
                );
                onResult(r);
              },
              child: const Text('abrir'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    return null;
  }

  testWidgets('Ahora devuelve una elección sin fecha, en una sola hoja',
      (tester) async {
    PassengerScheduleChoice? result;
    var called = false;
    await open(tester, onResult: (r) {
      result = r;
      called = true;
    });
    expect(find.text('Cuándo'), findsOneWidget);
    expect(find.byKey(const ValueKey('schedule-picker')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('schedule-done')));
    await tester.pumpAndSettle();
    expect(called, isTrue);
    expect(result, isNotNull);
    expect(result!.when, isNull);
  });

  testWidgets('Programar muestra fecha y hora en la misma hoja y devuelve la hora',
      (tester) async {
    PassengerScheduleChoice? result;
    await open(tester, onResult: (r) => result = r);
    await tester.tap(find.byKey(const ValueKey('schedule-later')));
    await tester.pumpAndSettle();
    // Fecha y hora viven en el mismo selector, dentro de esta hoja.
    expect(find.byKey(const ValueKey('schedule-picker')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('schedule-done')));
    await tester.pumpAndSettle();
    expect(result, isNotNull);
    expect(result!.when, DateTime(2026, 12, 21, 11, 0));
  });

  test('la anticipación mínima es de 15 minutos', () {
    expect(scheduleLeadIsValid(fixedNow.add(const Duration(minutes: 14)), fixedNow),
        isFalse);
    expect(scheduleLeadIsValid(fixedNow.add(const Duration(minutes: 15)), fixedNow),
        isTrue);
  });
}
