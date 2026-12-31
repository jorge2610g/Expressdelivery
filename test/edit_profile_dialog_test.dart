import 'package:expressdelivery/edit_profile_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<ExpressProfileEdit?> _open(
  WidgetTester tester, {
  String dial = '+591',
}) async {
  ExpressProfileEdit? result;
  await tester.binding.setSurfaceSize(const Size(390, 844));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async {
              result = await showExpressEditProfileDialog(
                context,
                initialName: 'Pasajero prueba',
                initialPhone: '57657165',
                initialDial: dial,
              );
            },
            child: const Text('abrir'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('abrir'));
  await tester.pumpAndSettle();
  return result;
}

void main() {
  testWidgets('muestra el código junto al número y sin recuadro de país', (
    tester,
  ) async {
    await _open(tester);
    expect(find.text('+591'), findsOneWidget);
    expect(find.text('País del teléfono'), findsNothing);
    expect(find.text('Número de teléfono'), findsOneWidget);
    expect(find.textContaining('Solo para tu cuenta'), findsNothing);
    final size = tester.getSize(find.byType(ExpressEditProfileDialog));
    expect(size.width, greaterThan(360));
  });

  testWidgets('la lista tiene Bolivia, Chile y Panamá y Chile cambia el valor', (
    tester,
  ) async {
    ExpressProfileEdit? result;
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              result = await showExpressEditProfileDialog(
                context,
                initialName: 'Ana',
                initialPhone: '5555',
                initialDial: '+591',
              );
            },
            child: const Text('abrir'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('edit-phone-country')));
    await tester.pumpAndSettle();
    expect(find.text('Bolivia'), findsOneWidget);
    expect(find.text('Chile'), findsOneWidget);
    expect(find.text('Panamá'), findsOneWidget);
    expect(find.textContaining('Perú'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('edit-phone-country-CL')));
    await tester.pumpAndSettle();
    expect(find.text('+56'), findsOneWidget);
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(result?.dial, '+56');
    expect(result?.phone, '5555');
    expect(result?.name, 'Ana');
  });

  test(
    'país detectado por ubicación se aplica; número guardado se respeta',
    () {
      expect(expressResolveProfileDial(locatedCountry: 'CL'), '+56');
      expect(
        expressResolveProfileDial(locatedCountry: 'CL', savedCountry: 'BO'),
        '+56',
      );
      expect(
        expressResolveProfileDial(
          savedPhone: '+59170000000',
          locatedCountry: 'CL',
        ),
        '+591',
      );
      expect(expressResolveProfileDial(savedCountry: 'CL'), '+56');
      expect(expressResolveProfileDial(locatedCountry: 'PA'), '+507');
      expect(
        expressResolveProfileDial(savedPhone: '+50761234567'),
        '+507',
      );
      expect(expressResolveProfileDial(), '+591');
      expect(expressResolveProfileDial(locatedCountry: 'PE'), '+591');
    },
  );

  test('expressProfileInitialDial usa la ubicación', () async {
    final dial = await expressProfileInitialDial(null, {
      'phone': '',
      'phone_country_code': 'BO',
    }, locate: (_) async => 'CL');
    expect(dial, '+56');
  });
}
