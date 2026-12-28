import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show Rect, Size;

import 'package:expressdelivery/driver_guided_capture.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';

class _Camera extends DriverCameraSession {
  int whole = 0;
  int framed = 0;

  @override
  Widget buildPreview() => const ColoredBox(color: Colors.brown);

  @override
  Future<XFile?> capture() async {
    whole++;
    return XFile.fromData(Uint8List.fromList(const [1, 2, 3]), name: 'f.jpg');
  }

  @override
  Future<XFile?> captureFramed({required Size stage, required Rect frame}) {
    framed++;
    return capture();
  }

  @override
  void dispose() {}
}

Future<XFile?> _run(WidgetTester tester, _Camera camera, {required bool review}) async {
  XFile? result;
  await tester.pumpWidget(MaterialApp(
    home: Builder(
      builder: (context) => TextButton(
        onPressed: () async => result = await Navigator.of(context).push<XFile>(
          MaterialPageRoute(
            builder: (_) => DriverGuidedCapturePage(
              kind: DriverCaptureKind.object,
              title: 'Foto del paquete',
              subject: 'Que se vea el paquete completo',
              showPrep: false,
              review: review,
              openCamera: ({required bool front}) async {
                expect(front, isFalse);
                return camera;
              },
              brightnessOf: (_) async => 120,
              pickFallback: (_) async => null,
            ),
          ),
        ),
        child: const Text('abrir'),
      ),
    ),
  ));
  await tester.tap(find.text('abrir'));
  await tester.pumpAndSettle();
  expect(find.text('Que se vea el paquete completo'), findsOneWidget);
  expect(find.byKey(const Key('driver-guided-frame')), findsNothing);
  expect(find.text('Sin capturas de pantalla'), findsNothing);
  await tester.tap(find.byKey(const Key('driver-guided-shutter')));
  await tester.pumpAndSettle();
  if (review) {
    expect(find.text('¿Se ve bien la foto?'), findsOneWidget);
    await tester.tap(find.text('Usar esta foto'));
    await tester.pumpAndSettle();
  }
  return result;
}

void main() {
  testWidgets('la foto del paquete sale entera, sin marco, y se revisa', (tester) async {
    final camera = _Camera();
    expect(await _run(tester, camera, review: true), isNotNull);
    expect((camera.whole, camera.framed), (1, 0));
  });

  testWidgets('sin revisión propia vuelve apenas se toma', (tester) async {
    expect(await _run(tester, _Camera(), review: false), isNotNull);
  });

  test('ninguna pantalla sale a la cámara del teléfono', () {
    // Respaldo si la propia no abre, y la prueba interna de rostros.
    const allowed = {
      'driver_guided_capture.dart',
      'driver_setup.dart',
      'face_pilot_card.dart',
    };
    final outside = [
      for (final file in Directory('lib').listSync(recursive: true))
        if (file is File &&
            file.path.endsWith('.dart') &&
            file.readAsStringSync().contains('ImageSource.camera') &&
            !allowed.contains(file.uri.pathSegments.last))
          file.path,
    ];
    expect(outside, isEmpty);
  });
}
