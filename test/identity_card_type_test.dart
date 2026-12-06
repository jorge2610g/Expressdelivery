import 'package:expressdelivery/driver_manual_identity_capture.dart';
import 'package:expressdelivery/identity_card_examples.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _app({required bool choose}) => MaterialApp(
      home: DriverManualIdentityCapturePage(
        countryName: 'Bolivia',
        chooseCardType: choose,
        uploadCameraPhoto: (slot) async => 'u/$slot.jpg',
      ),
    );

void main() {
  testWidgets('Bolivia con revision: pide elegir carnet nuevo o antiguo con ejemplos', (t) async {
    await t.pumpWidget(_app(choose: true));
    expect(find.text('Carnet nuevo'), findsOneWidget);
    expect(find.text('Carnet antiguo'), findsOneWidget);
    expect(find.byKey(const Key('identity-card-example-newFront')), findsOneWidget);
    expect(find.byKey(const Key('identity-card-example-oldFront')), findsOneWidget);
    expect(find.byKey(const Key('identity-card-example-oldBack')), findsOneWidget);
    expect(find.text('Abrir cámara'), findsNothing);
  });

  testWidgets('Carnet nuevo: el reverso se puede omitir', (t) async {
    await t.pumpWidget(_app(choose: true));
    await t.tap(find.byKey(const Key('identity-card-type-new')));
    await t.pumpAndSettle();
    await t.tap(find.text('Abrir cámara'));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('identity-card-skip-back')), findsOneWidget);
    t.widget<TextButton>(find.byKey(const Key('identity-card-skip-back'))).onPressed!();
    await t.pumpAndSettle();
    expect(find.text('Carga tu fotografía facial'), findsOneWidget);
  });

  testWidgets('Carnet antiguo: el reverso es obligatorio (sin omitir)', (t) async {
    await t.pumpWidget(_app(choose: true));
    await t.tap(find.byKey(const Key('identity-card-type-old')));
    await t.pumpAndSettle();
    await t.tap(find.text('Abrir cámara'));
    await t.pumpAndSettle();
    expect(find.text('Carga el reverso de tu carné'), findsOneWidget);
    expect(find.byKey(const Key('identity-card-skip-back')), findsNothing);
  });

  testWidgets('Sin la revision encendida no cambia nada: va directo al frente', (t) async {
    await t.pumpWidget(_app(choose: false));
    expect(find.text('Carnet nuevo'), findsNothing);
    expect(find.text('Carga el frente de tu carné'), findsOneWidget);
  });

  testWidgets('Los ejemplos se dibujan sin errores', (t) async {
    await t.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Wrap(children: [
          for (final a in IdentityCardArt.values) IdentityCardExample(a),
        ]),
      ),
    ));
    expect(tester(t), isTrue);
  });
}

bool tester(WidgetTester t) => t.takeException() == null;
