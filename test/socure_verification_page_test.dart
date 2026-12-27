import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:expressdelivery/socure_verification_page.dart';

void main() {
  Future<void> pump(WidgetTester tester, SocureState? state,
      {Future<String?> Function(String?)? start}) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SocureVerificationEntry(
          zoneId: 'zona',
          load: (_) async => state,
          start: start ?? (_) async => null,
        ),
      ),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('no disponible: no muestra nada', (tester) async {
    await pump(tester, null);
    expect(find.byKey(const Key('socure-entry')), findsNothing);
    expect(find.textContaining('Socure'), findsNothing);
  });

  testWidgets('disponible: abre la pantalla y muestra el error sin bloquear',
      (tester) async {
    String? zone;
    await pump(tester, (status: null), start: (z) async {
      zone = z;
      return socureMessage('monthly_cap');
    });
    await tester.tap(find.text('Verifica tu identidad'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Empezar verificación'));
    await tester.pumpAndSettle();
    expect(zone, 'zona');
    expect(find.textContaining('Sigue con tu registro'), findsOneWidget);
    await tester.tap(find.text('Volver a mi registro'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('socure-entry')), findsOneWidget);
  });

  testWidgets('aceptado: identidad verificada y sin volver a empezar',
      (tester) async {
    await pump(tester, (status: 'accepted'));
    await tester.tap(find.text('Identidad verificada'));
    await tester.pumpAndSettle();
    expect(find.text('Empezar verificación'), findsNothing);
  });
}
