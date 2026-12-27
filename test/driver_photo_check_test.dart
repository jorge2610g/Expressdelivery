import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:expressdelivery/driver_guided_capture.dart';
import 'package:expressdelivery/driver_photo_check.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';

final _png = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==');

void main() {
  test('lee la respuesta y, si es rara, la foto sigue', () {
    final bad = DriverPhotoVerdict.from(
        {'ok': true, 'accepted': false, 'last': false, 'message': 'Sales sin polera.'});
    expect(bad.accepted, isFalse);
    expect(bad.wait, isFalse);
    expect(bad.message, 'Sales sin polera.');
    expect(DriverPhotoVerdict.from({'ok': true, 'accepted': false, 'wait_minutes': 10}).wait, isTrue);
    for (final raw in [null, 'x', <String, dynamic>{}, {'ok': false}, {'ok': true, 'accepted': true}]) {
      expect(DriverPhotoVerdict.from(raw).accepted, isTrue);
    }
  });

  Future<List<XFile?>> open(
    WidgetTester tester,
    Future<DriverPhotoVerdict> Function(XFile) check, {
    bool prep = false,
  }) async {
    final out = <XFile?>[];
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () async => out.add(await Navigator.of(context).push<XFile>(
              MaterialPageRoute(
                  builder: (_) => DriverGuidedCapturePage(
                        kind: DriverCaptureKind.face,
                        title: 'Foto de perfil',
                        subject: 'Foto de perfil',
                        showPrep: prep,
                        check: check,
                        openCamera: ({required bool front}) async => null,
                        brightnessOf: (_) async => 120,
                        pickFallback: (_) async =>
                            XFile.fromData(Uint8List.fromList(_png), name: 'a.png'),
                      )))),
          child: const Text('abrir'),
        ),
      ),
    ));
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    return out;
  }

  Future<void> take(WidgetTester tester) async {
    await tester.tap(find.byIcon(Icons.photo_camera_rounded).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Usar esta foto'));
    await tester.pumpAndSettle();
  }

  testWidgets('foto mala: dice por qué, no deja usarla y se toma otra', (tester) async {
    final answers = [
      const DriverPhotoVerdict.rejected('Sales sin polera. Ponte una polera o camisa.'),
      const DriverPhotoVerdict.accepted(),
    ];
    final out = await open(tester, (_) async => answers.removeAt(0));
    await take(tester);
    expect(out, isEmpty);
    expect(find.byKey(const Key('driver-guided-photo-problem')), findsOneWidget);
    expect(find.text('Sales sin polera. Ponte una polera o camisa.'), findsOneWidget);
    expect(find.text('Usar esta foto'), findsNothing);
    await tester.tap(find.text('Tomar otra foto'));
    await tester.pumpAndSettle();
    await take(tester);
    expect(out.single, isNotNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('sin intentos: dice que espere y no envía la foto', (tester) async {
    final out = await open(
        tester,
        (_) async => const DriverPhotoVerdict.rejected(
            'Muy oscura. Ya usaste tus 5 intentos. Vuelve a intentarlo en 10 minutos.',
            wait: true));
    await take(tester);
    expect(find.text('Espera unos minutos'), findsOneWidget);
    expect(find.text('Tomar otra foto'), findsNothing);
    await tester.tap(find.text('Entendido'));
    await tester.pumpAndSettle();
    expect(out.single, isNull);
  });

  testWidgets('si la revisión falla, la foto sigue', (tester) async {
    final failed = await open(tester, (_) async => throw StateError('sin red'));
    await take(tester);
    expect(failed.single, isNotNull);
  });

  testWidgets('antes de la cámara se ve el ejemplo y las pautas', (tester) async {
    await open(tester, (_) async => const DriverPhotoVerdict.accepted(), prep: true);
    expect(find.text('Con polera o camisa'), findsOneWidget);
    expect(find.text('Sin audífonos, lentes, gorra ni mascarilla'), findsOneWidget);
    expect(find.text('Sin objetos en las manos ni delante'), findsOneWidget);
    expect(find.text('De frente, que se vean tus hombros'), findsOneWidget);
    if (Platform.environment['VER_EJEMPLO'] != null) {
      await expectLater(find.byKey(const Key('driver-guided-illustration')),
          matchesGoldenFile(Platform.environment['VER_EJEMPLO']!));
    }
    expect(tester.takeException(), isNull);
  });

  test('la foto de la cara se revisa en el registro y en el Perfil', () {
    final setup = File('lib/driver_setup.dart').readAsStringSync();
    expect(setup, contains('_checkFacePhoto(photo, folder, slot)'));
    expect(setup, contains('_checkSocureSelfie(photos.selfie)'));
    final service = File('lib/services/express_service.dart').readAsStringSync();
    expect(service.indexOf('checkDriverPhoto(path)'),
        lessThan(service.indexOf("'start_my_driver_photo_renewal_v1'")));
  });
}
