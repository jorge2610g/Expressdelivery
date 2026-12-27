import 'package:expressdelivery/business_hours.dart';
import 'package:expressdelivery/restaurant_portal_pages.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('horario vacío no muestra nada', () {
    expect(formatBusinessHours(<String, dynamic>{}), '');
    expect(formatBusinessHours(null), '');
    expect(businessHoursEmpty({'mon': []}), isTrue);
  });

  test('agrupa días consecutivos con el mismo horario', () {
    final text = formatBusinessHours({
      'mon': [{'from': '09:00', 'to': '22:00'}],
      'tue': [{'from': '09:00', 'to': '22:00'}],
      'wed': [{'from': '09:00', 'to': '22:00'}],
      'thu': [{'from': '09:00', 'to': '22:00'}],
      'fri': [{'from': '09:00', 'to': '22:00'}],
      'sat': [{'from': '10:00', 'to': '14:00'}],
      'sun': [],
    });
    expect(text, 'Lun–Vie 09:00–22:00 · Sáb 10:00–14:00');
  });

  test('varios tramos en un día y ida y vuelta al JSON', () {
    final raw = {
      'mon': [
        {'from': '09:00', 'to': '13:00'},
        {'from': '18:00', 'to': '22:00'},
      ],
    };
    expect(formatBusinessHours(raw), 'Lun 09:00–13:00, 18:00–22:00');
    final json = businessHoursToJson(parseBusinessHours(raw));
    expect(json.keys, businessHourDayKeys);
    expect((json['mon'] as List).length, 2);
    expect(json['tue'], isEmpty);
  });

  test('un tramo puede cerrar al día siguiente; no a la misma hora', () {
    expect(businessRangeValid('18:00', '00:00'), isTrue);
    expect(businessRangeValid('18:00', '02:00'), isTrue);
    expect(businessRangeValid('09:00', '22:00'), isTrue);
    expect(businessRangeValid('09:00', '09:00'), isFalse);
    expect(businessRangeOvernight('18:00', '00:00'), isTrue);
    expect(businessRangeOvernight('18:00', '02:00'), isTrue);
    expect(businessRangeOvernight('09:00', '22:00'), isFalse);
  });

  testWidgets('el portal deja guardar de 18:00 a 00:00', (tester) async {
    tester.view.physicalSize = const Size(1400, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: RestaurantHoursPage(
            merchantId: 'm1',
            debugProfile: {
              'role': 'owner',
              'business_hours': {
                'mon': [
                  {'from': '18:00', 'to': '00:00'},
                ],
              },
            },
          ),
        ),
      ),
    );
    await tester.tap(find.text('Guardar horarios'));
    await tester.pump();
    // Sin red el guardado avisa del error: pasó la validación y lo intentó.
    expect(find.byType(SnackBar), findsOneWidget);
    expect(find.textContaining('la misma hora'), findsNothing);
  });
}
