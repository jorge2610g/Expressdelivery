import 'package:expressdelivery/driver_manual_identity_capture.dart';
import 'package:expressdelivery/identity_card_examples.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Un solo carnet para todos: va directo al frente y no ofrece elegir tipo', (t) async {
    await t.pumpWidget(MaterialApp(
      home: DriverManualIdentityCapturePage(
        countryName: 'Bolivia',
        uploadCameraPhoto: (slot) async => 'u/$slot.jpg',
      ),
    ));
    expect(find.text('Carnet nuevo'), findsNothing);
    expect(find.text('Carnet antiguo'), findsNothing);
    expect(find.text('Carga el frente de tu carnet'), findsOneWidget);
  });

  testWidgets('El reverso es obligatorio: no se puede omitir', (t) async {
    await t.pumpWidget(MaterialApp(
      home: DriverManualIdentityCapturePage(
        countryName: 'Chile',
        initialFrontPath: 'u/front.jpg',
        uploadCameraPhoto: (slot) async => 'u/$slot.jpg',
      ),
    ));
    await t.tap(find.text('Continuar'));
    await t.pumpAndSettle();
    expect(find.text('Carga el reverso de tu carnet'), findsOneWidget);
    expect(find.byKey(const Key('identity-card-skip-back')), findsNothing);
  });

  testWidgets('Los ejemplos se dibujan sin errores', (t) async {
    await t.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Wrap(children: [
          for (final a in IdentityCardArt.values) IdentityCardExample(a),
        ]),
      ),
    ));
    expect(t.takeException(), isNull);
  });
}
