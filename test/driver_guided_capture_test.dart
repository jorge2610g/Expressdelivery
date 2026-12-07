import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:expressdelivery/driver_guided_capture.dart';
import 'package:expressdelivery/driver_manual_identity_capture.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';

class _FakeSession implements DriverCameraSession {
  _FakeSession(this.photo);
  final XFile? photo;
  bool disposed = false;
  int shots = 0;

  @override
  Widget buildPreview() => const ColoredBox(color: Colors.grey);

  @override
  Future<XFile?> capture() async {
    shots++;
    return photo;
  }

  @override
  void dispose() => disposed = true;
}

const _pngB64 =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==';
final int _pngLen = base64Decode(_pngB64).length;

/// Un PNG de 1x1 válido; `n` agrega relleno al final para distinguir fotos.
XFile _jpg([int n = 0]) => XFile.fromData(
  Uint8List.fromList([...base64Decode(_pngB64), ...List<int>.filled(n, 0)]),
  name: 'foto.jpg',
);

/// Abre la captura en una ruta y devuelve lo que entrega al cerrarse.
Future<void> _open(
  WidgetTester tester, {
  required DriverCaptureKind kind,
  required void Function(XFile?) onResult,
  DriverCameraOpener? openCamera,
  Future<double?> Function(Uint8List)? brightnessOf,
  Future<XFile?> Function(ImageSource)? pickFallback,
  bool showPrep = true,
}) async {
  tester.view.physicalSize = const Size(800, 1600);
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () async {
                final result = await Navigator.of(context).push<XFile>(
                  MaterialPageRoute<XFile>(
                    builder: (_) => DriverGuidedCapturePage(
                      kind: kind,
                      title: kind == DriverCaptureKind.face
                          ? 'Foto de perfil'
                          : 'Frente del documento',
                      subject: 'Documento de identidad',
                      showPrep: showPrep,
                      openCamera: openCamera,
                      brightnessOf: brightnessOf ?? (_) async => 120,
                      pickFallback: pickFallback ?? (_) async => null,
                    ),
                  ),
                );
                onResult(result);
              },
              child: const Text('abrir'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('abrir'));
  await tester.pumpAndSettle();
}

void main() {
  group('brillo', () {
    test('un negro puro es oscuro y un gris medio no', () {
      final black = Uint8List.fromList([0, 0, 0, 255, 0, 0, 0, 255]);
      final mid = Uint8List.fromList([120, 120, 120, 255, 130, 130, 130, 255]);
      expect(driverMeanLuma(black), 0);
      expect(driverPhotoIsTooDark(driverMeanLuma(black)), isTrue);
      expect(driverPhotoIsTooDark(driverMeanLuma(mid)), isFalse);
      expect(driverMeanLuma(Uint8List(0)), 0);
    });

    test('el umbral separa una foto oscura de una con luz normal', () {
      expect(driverPhotoIsTooDark(kDriverDarkLumaThreshold - 1), isTrue);
      expect(driverPhotoIsTooDark(kDriverDarkLumaThreshold), isFalse);
      expect(driverPhotoIsTooDark(200), isFalse);
    });

    testWidgets('lee el brillo de una imagen real', (tester) async {
      await tester.runAsync(() async {
        Future<Uint8List> png(Color color) async {
          final recorder = ui.PictureRecorder();
          Canvas(
            recorder,
          ).drawRect(const Rect.fromLTWH(0, 0, 16, 16), Paint()..color = color);
          final image = await recorder.endRecording().toImage(16, 16);
          final data = await image.toByteData(format: ui.ImageByteFormat.png);
          return data!.buffer.asUint8List();
        }

        final dark = await driverPhotoBrightness(
          await png(const Color(0xFF050505)),
        );
        final light = await driverPhotoBrightness(
          await png(const Color(0xFFC8C8C8)),
        );
        expect(dark, isNotNull);
        expect(driverPhotoIsTooDark(dark!), isTrue);
        expect(driverPhotoIsTooDark(light!), isFalse);
        expect(
          await driverPhotoBrightness(Uint8List.fromList([1, 2, 3])),
          isNull,
        );
      });
    });
  });

  group('flujo', () {
    testWidgets('preparar, tomar con el botón, revisar y usar la foto', (
      tester,
    ) async {
      XFile? result;
      final session = _FakeSession(_jpg());
      await _open(
        tester,
        kind: DriverCaptureKind.documentFront,
        onResult: (r) => result = r,
        openCamera: ({required bool front}) async => session,
      );

      expect(find.text('Prepara tu documento'), findsOneWidget);
      expect(find.text('Vas a tomar el frente y el reverso.'), findsOneWidget);
      await tester.tap(find.text('Continuar'));
      await tester.pumpAndSettle();

      expect(find.text('Frente del documento'), findsOneWidget);
      expect(
        find.text('Coloca el frente de tu documento en el marco'),
        findsOneWidget,
      );
      expect(session.shots, 0, reason: 'no se saca sola');

      await tester.tap(find.byKey(const Key('driver-guided-shutter')));
      await tester.pumpAndSettle();
      expect(session.shots, 1);
      expect(session.disposed, isTrue, reason: 'la cámara se apaga al revisar');

      expect(find.text('¿Se lee todo?'), findsOneWidget);
      expect(find.byKey(const Key('driver-guided-dark-warning')), findsNothing);
      await tester.tap(find.text('Usar esta foto'));
      await tester.pumpAndSettle();
      expect(result, isNotNull);
      expect((await result!.readAsBytes()).length, _pngLen);
    });

    testWidgets('Repetir vuelve a la cámara y se puede tomar otra foto', (
      tester,
    ) async {
      XFile? result;
      final sessions = <_FakeSession>[];
      await _open(
        tester,
        kind: DriverCaptureKind.documentBack,
        showPrep: false,
        onResult: (r) => result = r,
        openCamera: ({required bool front}) async {
          final s = _FakeSession(_jpg(sessions.length + 1));
          sessions.add(s);
          return s;
        },
      );
      expect(
        find.text('Prepara tu documento'),
        findsNothing,
        reason: 'sin consejos: abre la cámara directo',
      );
      await tester.tap(find.byKey(const Key('driver-guided-shutter')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Repetir'));
      await tester.pumpAndSettle();
      expect(sessions.length, 2);
      await tester.tap(find.byKey(const Key('driver-guided-shutter')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Usar esta foto'));
      await tester.pumpAndSettle();
      expect(
        (await result!.readAsBytes()).length,
        _pngLen + 2,
        reason: 'es la segunda foto',
      );
    });

    testWidgets('foto de cara: óvalo, cámara frontal y pregunta propia', (
      tester,
    ) async {
      bool? frontAsked;
      await _open(
        tester,
        kind: DriverCaptureKind.face,
        onResult: (_) {},
        openCamera: ({required bool front}) async {
          frontAsked = front;
          return _FakeSession(_jpg());
        },
      );
      expect(find.text('Prepárate para la cámara'), findsOneWidget);
      expect(find.text('Quítate gafas y gorra'), findsOneWidget);
      await tester.tap(find.text('Continuar'));
      await tester.pumpAndSettle();
      expect(frontAsked, isTrue);
      expect(find.text('Coloca tu cara dentro del óvalo'), findsOneWidget);
      await tester.tap(find.byKey(const Key('driver-guided-shutter')));
      await tester.pumpAndSettle();
      expect(find.text('¿Se ve bien tu cara?'), findsOneWidget);
    });

    testWidgets('foto oscura: avisa y deja repetir o usar igual', (
      tester,
    ) async {
      XFile? result;
      await _open(
        tester,
        kind: DriverCaptureKind.documentFront,
        showPrep: false,
        onResult: (r) => result = r,
        brightnessOf: (_) async => 12,
        openCamera: ({required bool front}) async => _FakeSession(_jpg()),
      );
      await tester.tap(find.byKey(const Key('driver-guided-shutter')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('driver-guided-dark-warning')),
        findsOneWidget,
      );
      expect(find.textContaining('Muy oscuro'), findsOneWidget);
      expect(find.text('Repetir'), findsOneWidget);
      await tester.tap(find.text('Usar esta foto'));
      await tester.pumpAndSettle();
      expect(result, isNotNull);
    });

    testWidgets(
      'sin cámara en vivo el botón abre el selector y pasa a la revisión',
      (tester) async {
        XFile? result;
        ImageSource? asked;
        await _open(
          tester,
          kind: DriverCaptureKind.documentFront,
          showPrep: false,
          onResult: (r) => result = r,
          openCamera: ({required bool front}) async => null,
          pickFallback: (source) async {
            asked = source;
            return _jpg(3);
          },
        );
        expect(asked, isNull, reason: 'espera un toque nuevo del conductor');
        expect(
          find.textContaining('No pudimos abrir la cámara'),
          findsOneWidget,
        );
        await tester.tap(find.byKey(const Key('driver-guided-shutter')));
        await tester.pumpAndSettle();
        expect(asked, ImageSource.camera);
        expect(find.text('¿Se lee todo?'), findsOneWidget);
        await tester.tap(find.text('Usar esta foto'));
        await tester.pumpAndSettle();
        expect((await result!.readAsBytes()).length, _pngLen + 3);
      },
    );

    testWidgets(
      'sin cámara y sin elegir nada, el conductor puede volver sin foto',
      (tester) async {
        var closed = false;
        XFile? result = _jpg();
        await _open(
          tester,
          kind: DriverCaptureKind.documentFront,
          showPrep: false,
          onResult: (r) {
            closed = true;
            result = r;
          },
          openCamera: ({required bool front}) async => null,
          pickFallback: (source) async => null,
        );
        await tester.tap(find.byKey(const Key('driver-guided-shutter')));
        await tester.pumpAndSettle();
        expect(closed, isFalse);
        await tester.tap(find.byTooltip('Volver'));
        await tester.pumpAndSettle();
        expect(closed, isTrue);
        expect(result, isNull);
      },
    );

    testWidgets('un error al abrir la cámara también deja usar el selector', (
      tester,
    ) async {
      var picked = false;
      await _open(
        tester,
        kind: DriverCaptureKind.documentFront,
        showPrep: false,
        onResult: (_) {},
        openCamera: ({required bool front}) async =>
            throw StateError('sin permiso'),
        pickFallback: (source) async {
          picked = true;
          return null;
        },
      );
      await tester.tap(find.byKey(const Key('driver-guided-shutter')));
      await tester.pumpAndSettle();
      expect(picked, isTrue);
    });

    testWidgets('la galería sigue disponible dentro de la cámara', (
      tester,
    ) async {
      XFile? result;
      ImageSource? asked;
      final session = _FakeSession(_jpg());
      await _open(
        tester,
        kind: DriverCaptureKind.documentFront,
        showPrep: false,
        onResult: (r) => result = r,
        openCamera: ({required bool front}) async => session,
        pickFallback: (source) async {
          asked = source;
          return _jpg(4);
        },
      );
      await tester.tap(find.byTooltip('Elegir de la galería'));
      await tester.pumpAndSettle();
      expect(asked, ImageSource.gallery);
      expect(find.text('¿Se lee todo?'), findsOneWidget);
      await tester.tap(find.text('Usar esta foto'));
      await tester.pumpAndSettle();
      expect((await result!.readAsBytes()).length, _pngLen + 4);
    });

    testWidgets('en pantalla de teléfono y con letra grande no se desborda', (
      tester,
    ) async {
      await _open(
        tester,
        kind: DriverCaptureKind.documentFront,
        onResult: (_) {},
        openCamera: ({required bool front}) async => _FakeSession(_jpg()),
      );
      tester.view.physicalSize = const Size(800, 1500);
      tester.platformDispatcher.textScaleFactorTestValue = 1.4;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Continuar'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });

  group('carné paso a paso', () {
    Future<void> pumpManual(WidgetTester tester, Duration? limit) async {
      await tester.pumpWidget(
        MaterialApp(
          home: DriverManualIdentityCapturePage(
            countryName: 'Bolivia',
            captureTimeout: limit,
            uploadCameraPhoto: (slot) async {
              await Future<void>.delayed(const Duration(seconds: 2));
              return 'u/front.jpg';
            },
          ),
        ),
      );
      await tester.tap(find.text('Abrir cámara'));
      await tester.pump(const Duration(seconds: 3));
      await tester.pump();
    }

    testWidgets('sin límite de tiempo una captura lenta se guarda', (
      tester,
    ) async {
      await pumpManual(tester, null);
      expect(find.text('Paso 2 de 4 · Verificación manual'), findsOneWidget);
    });

    testWidgets('con límite corto una captura lenta se descarta', (
      tester,
    ) async {
      await pumpManual(tester, const Duration(seconds: 1));
      expect(find.text('Paso 1 de 4 · Verificación manual'), findsOneWidget);
    });
  });
}
