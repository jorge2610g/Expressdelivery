import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:expressdelivery/socure_verification_page.dart';

void main() {
  final manual = find.text('Fotos a mano');
  Future<void> pump(WidgetTester tester, SocureState? state,
      {Future<String?> Function(String?)? start, bool openNow = false}) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: SocureVerificationEntry(
            zoneId: 'zona',
            load: (_) async => state,
            start: start ?? (_) async => null,
            manual: const Text('Fotos a mano'),
            openNow: openNow,
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('no disponible: solo las fotos a mano', (tester) async {
    await pump(tester, null);
    expect(find.byKey(const Key('socure-entry')), findsNothing);
    expect(find.textContaining('Socure'), findsNothing);
    expect(manual, findsOneWidget);
  });

  testWidgets('disponible: abre la pantalla y muestra el error sin bloquear',
      (tester) async {
    String? zone;
    await pump(tester, const SocureState(null), start: (z) async {
      zone = z;
      return socureMessage('monthly_cap');
    });
    expect(manual, findsNothing);
    await tester.tap(find.text('Verifica tu identidad'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Empezar verificación'));
    await tester.pumpAndSettle();
    expect(zone, 'zona');
    expect(find.textContaining('Sigue con tu registro'), findsOneWidget);
    await tester.tap(find.text('Volver a mi registro'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('socure-entry')), findsOneWidget);
    expect(manual, findsOneWidget);
  });

  testWidgets('aceptado: identidad verificada y sin volver a empezar',
      (tester) async {
    await pump(tester, const SocureState('accepted'));
    await tester.tap(find.text('Identidad verificada'));
    await tester.pumpAndSettle();
    expect(find.text('Empezar verificación'), findsNothing);
  });

  testWidgets('las fotos de Socure rellenan el formulario', (tester) async {
    SocurePhotos? got;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SocureVerificationEntry(
          zoneId: 'zona',
          load: (_) async => const SocureState('accepted', SocurePhotos('f', 'r', 's')),
          manual: const Text('Fotos a mano'),
          onPhotos: (photos) => got = photos,
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect([got?.front, got?.back, got?.selfie], ['f', 'r', 's']);
    expect(find.textContaining('ya están cargadas'), findsOneWidget);
    expect(manual, findsOneWidget);
    expect(SocurePhotos.from({'front': 'f', 'back': 'r'}), isNull);
    expect(
        SocurePhotos.from({'front': 'f', 'back': 'r', 'selfie': 's', 'expires_on': '2030-05-01'})
            ?.expiresOn,
        DateTime(2030, 5));
  });

  testWidgets('sin respuesta de Socure: al revisar salen las fotos a mano',
      (tester) async {
    await pump(tester, const SocureState('pending'));
    expect(manual, findsNothing);
    await tester.tap(find.text('Verifica tu identidad'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ya terminé, revisar resultado'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Todavía no hay respuesta'), findsOneWidget);
    await tester.tap(find.text('Volver a mi registro'));
    await tester.pumpAndSettle();
    expect(manual, findsOneWidget);
  });

  testWidgets('«Corregir» abre Socure directo; apagado, las fotos a mano',
      (tester) async {
    await pump(tester, const SocureState(null), openNow: true);
    expect(find.text('Empezar verificación'), findsOneWidget);
    await tester.tap(find.text('Volver a mi registro'));
    await tester.pumpAndSettle();
    expect(find.text('Empezar verificación'), findsNothing); // no se reabre sola
    expect(find.byKey(const Key('socure-entry')), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await pump(tester, null, openNow: true);
    expect(find.text('Empezar verificación'), findsNothing);
    expect(manual, findsOneWidget);
  });

  test('cuándo salen las fotos a mano', () {
    expect(socureNeedsManual(null), isTrue);
    expect(socureNeedsManual(const SocureState(null)), isFalse);
    expect(socureNeedsManual(const SocureState('pending')), isFalse);
    expect(socureNeedsManual(const SocureState(null), fallback: true), isTrue);
    for (final status in ['accepted', 'rejected', 'review', 'error']) {
      expect(socureNeedsManual(SocureState(status)), isTrue, reason: status);
    }
  });
}
