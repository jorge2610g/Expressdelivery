import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:expressdelivery/design/express_tokens.dart';
import 'package:expressdelivery/driver_capture_analysis.dart';
import 'package:expressdelivery/driver_guided_capture.dart';
import 'package:expressdelivery/driver_manual_identity_capture.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';

class _ThrowingSession extends _FakeSession {
  _ThrowingSession(super.photo);

  @override
  Future<CaptureSample?> sample({
    required Size stage,
    required Rect frame,
    required bool face,
  }) async => throw StateError('sin lectura');
}

class _FakeSession extends DriverCameraSession {
  _FakeSession(this.photo, {this.samples = const [], this.torch = false});
  final XFile? photo;
  final List<CaptureSample> samples;
  final bool torch;
  int sampled = 0;
  bool torchOn = false;

  @override
  bool get torchSupported => torch;

  @override
  Future<bool> setTorch(bool on) async {
    torchOn = on;
    return true;
  }

  @override
  Future<CaptureSample?> sample({
    required Size stage,
    required Rect frame,
    required bool face,
  }) async {
    if (samples.isEmpty) return null;
    return samples[sampled++ % samples.length];
  }

  bool disposed = false;
  int shots = 0;
  int framed = 0;
  Rect? lastFrame;

  @override
  Future<XFile?> captureFramed({
    required Size stage,
    required Rect frame,
  }) {
    framed++;
    lastFrame = frame;
    return capture();
  }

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

/// Foto real de una cédula boliviana dentro del marco, tomada del teléfono del
/// propietario (recorte de su captura de pantalla, sin datos nuevos).
const _fixture = 'test/fixtures/capture_doc_frame.jpg';

// Marco de la foto en el recorte de 600 px de ancho.
const _frame600 = ui.Rect.fromLTRB(50.8, 80, 549.8, 396.5);

Future<CaptureSample> docSample({
  double frameWidth = 180,
  double frameScale = 1,
  double dx = 0,
  double dy = 0,
  double gain = 1,
  int blur = 0,
}) async {
  final k = frameWidth / 499.0;
  final codec = await ui.instantiateImageCodec(
    File(_fixture).readAsBytesSync(),
    targetWidth: (600 * k).round(),
  );
  final frame = await codec.getNextFrame();
  final data = await frame.image.toByteData(format: ui.ImageByteFormat.rawRgba);
  final w = frame.image.width;
  final h = frame.image.height;
  var rgba = Uint8List.fromList(data!.buffer.asUint8List());
  for (var i = 0; i < blur; i++) {
    rgba = _boxBlur(rgba, w, h);
  }
  if (gain != 1) {
    for (var i = 0; i < rgba.length; i++) {
      if (i % 4 != 3) rgba[i] = (rgba[i] * gain).round().clamp(0, 255);
    }
  }
  final c = _frame600.center;
  final region = ui.Rect.fromCenter(
    center: ui.Offset((c.dx + dx) * k, (c.dy + dy) * k),
    width: _frame600.width * frameScale * k,
    height: _frame600.height * frameScale * k,
  );
  return CaptureSample(rgba: rgba, width: w, height: h, region: region);
}

Uint8List _boxBlur(Uint8List src, int w, int h) {
  final out = Uint8List.fromList(src);
  for (var y = 1; y < h - 1; y++) {
    for (var x = 1; x < w - 1; x++) {
      for (var c = 0; c < 3; c++) {
        var s = 0;
        for (var dy = -1; dy <= 1; dy++) {
          for (var dx = -1; dx <= 1; dx++) {
            s += src[((y + dy) * w + x + dx) * 4 + c];
          }
        }
        out[(y * w + x) * 4 + c] = s ~/ 9;
      }
    }
  }
  return out;
}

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
  bool allowGallery = false,
  Future<Float64List?> Function()? loadCascade,
  Size size = const Size(400, 800),
  double textScale = 1,
}) async {
  tester.view.physicalSize = Size(size.width * 2, size.height * 2);
  tester.view.devicePixelRatio = 2;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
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
                      allowGallery: allowGallery,
                      kind: kind,
                      title: kind == DriverCaptureKind.face
                          ? 'Foto de perfil'
                          : 'Frente del documento',
                      subject: 'Documento de identidad',
                      showPrep: showPrep,
                      openCamera: openCamera,
                      brightnessOf: brightnessOf ?? (_) async => 120,
                      loadCascade: loadCascade ?? () async => null,
                      analysisInterval: const Duration(milliseconds: 50),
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
      expect(session.framed, 1, reason: 'el documento se recorta al marco');
      expect(session.lastFrame!.isEmpty, isFalse);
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
      final session = _FakeSession(_jpg());
      await _open(
        tester,
        kind: DriverCaptureKind.face,
        onResult: (_) {},
        openCamera: ({required bool front}) async {
          frontAsked = front;
          return session;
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
      expect(session.framed, 0, reason: 'la selfie no se recorta');
      expect(session.shots, 1);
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

    testWidgets('por defecto no hay botón de galería: solo cámara', (
      tester,
    ) async {
      final session = _FakeSession(_jpg());
      await _open(
        tester,
        kind: DriverCaptureKind.documentFront,
        showPrep: false,
        onResult: (_) {},
        openCamera: ({required bool front}) async => session,
        pickFallback: (source) async => _jpg(4),
      );
      expect(find.byTooltip('Elegir de la galería'), findsNothing);
      expect(find.text('Galería'), findsNothing);
    });

    testWidgets('la galería solo aparece si se permite expresamente', (
      tester,
    ) async {
      XFile? result;
      ImageSource? asked;
      final session = _FakeSession(_jpg());
      await _open(
        tester,
        kind: DriverCaptureKind.documentFront,
        showPrep: false,
        allowGallery: true,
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

    testWidgets('textos centrados y grandes en 360 px con letra grande 1.5', (
      tester,
    ) async {
      await _open(
        tester,
        kind: DriverCaptureKind.documentFront,
        size: const Size(360, 640),
        textScale: 1.5,
        onResult: (_) {},
        openCamera: ({required bool front}) async => _FakeSession(_jpg()),
      );
      // Consejos: título y subtítulo centrados, título de 22 px o más.
      final title = find.text('Prepara tu documento');
      expect(tester.getCenter(title).dx, closeTo(180, 2));
      expect(
        tester.widget<Text>(title).style!.fontSize,
        greaterThanOrEqualTo(22),
      );
      expect(tester.widget<Text>(title).textAlign, TextAlign.center);
      expect(
        tester.getCenter(find.text('Vas a tomar el frente y el reverso.')).dx,
        closeTo(180, 2),
      );
      expect(
        tester
            .getSize(find.byKey(const Key('driver-guided-illustration')))
            .height,
        170,
      );
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Continuar'));
      await tester.pumpAndSettle();
      // Cámara: mensaje centrado y de 16 px o más.
      final msg = find.byKey(const Key('driver-guided-message'));
      expect(tester.getCenter(msg).dx, closeTo(180, 2));
      final msgText = tester.widget<Text>(
        find.descendant(of: msg, matching: find.byType(Text)),
      );
      expect(msgText.style!.fontSize, greaterThanOrEqualTo(16));
      expect(
        tester.getCenter(find.text('Documento de identidad')).dx,
        closeTo(180, 2),
      );
      expect(tester.takeException(), isNull);

      await tester.tap(find.byKey(const Key('driver-guided-shutter')));
      await tester.pumpAndSettle();
      // Revisión: pregunta centrada de 22 px.
      final q = find.text('¿Se lee todo?');
      expect(tester.getCenter(q).dx, closeTo(180, 2));
      expect(tester.widget<Text>(q).style!.fontSize, greaterThanOrEqualTo(22));
      expect(tester.takeException(), isNull);
    });

    testWidgets('a 400 px con letra normal no se desborda en ningún paso', (
      tester,
    ) async {
      await _open(
        tester,
        kind: DriverCaptureKind.face,
        size: const Size(400, 800),
        onResult: (_) {},
        openCamera: ({required bool front}) async => _FakeSession(_jpg()),
      );
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Continuar'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.tap(find.byKey(const Key('driver-guided-shutter')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });

  group('ayuda en vivo', () {
    late CaptureSample good;
    late CaptureSample dark;

    setUpAll(() async {
      // Se decodifican una vez (la prueba de widgets no deja correr el decodificador).
    });

    Future<void> load(WidgetTester tester) async {
      await tester.runAsync(() async {
        good = await docSample();
        dark = await docSample(gain: 0.25);
      });
    }

    Color frameColor(WidgetTester tester) {
      final paint = tester.widget<CustomPaint>(
        find.byKey(const Key('driver-guided-frame')),
      );
      return (paint.painter! as dynamic).color as Color;
    }

    Color shutterColor(WidgetTester tester) {
      final box = tester.widget<Container>(
        find.byKey(const Key('driver-guided-shutter')),
      );
      return (box.decoration! as BoxDecoration).color!;
    }

    testWidgets(
      'marco blanco al buscar, verde y «Listo» tras 3 mediciones buenas',
      (tester) async {
        await load(tester);
        await _open(
          tester,
          kind: DriverCaptureKind.documentFront,
          showPrep: false,
          onResult: (_) {},
          openCamera: ({required bool front}) async =>
              _FakeSession(_jpg(), samples: [good]),
        );
        for (var i = 0; i < 6; i++) {
          await tester.pump(const Duration(milliseconds: 60));
        }
        expect(frameColor(tester), ExpressColors.ok);
        expect(shutterColor(tester), ExpressColors.ok);
        expect(find.text('Listo, toma la foto'), findsOneWidget);
      },
    );

    testWidgets('con poca luz: marco ámbar, aviso corto y linterna resaltada', (
      tester,
    ) async {
      await load(tester);
      final session = _FakeSession(_jpg(), samples: [dark], torch: true);
      await _open(
        tester,
        kind: DriverCaptureKind.documentFront,
        showPrep: false,
        onResult: (_) {},
        openCamera: ({required bool front}) async => session,
      );
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 60));
      }
      expect(frameColor(tester), ExpressColors.blue);
      expect(find.text('Muy oscuro. Busca más luz'), findsOneWidget);
      final torch = tester.widget<IconButton>(
        find.byKey(const Key('driver-guided-torch')),
      );
      expect(
        torch.style!.backgroundColor!.resolve({}),
        ExpressColors.blue,
      );
      await tester.tap(find.byKey(const Key('driver-guided-torch')));
      await tester.pump();
      expect(session.torchOn, isTrue);
    });

    testWidgets('sin linterna en el navegador, el botón no aparece', (
      tester,
    ) async {
      await _open(
        tester,
        kind: DriverCaptureKind.documentFront,
        showPrep: false,
        onResult: (_) {},
        openCamera: ({required bool front}) async => _FakeSession(_jpg()),
      );
      expect(find.byKey(const Key('driver-guided-torch')), findsNothing);
    });

    testWidgets('en ámbar el botón de captura se puede tocar igual', (
      tester,
    ) async {
      await load(tester);
      XFile? result;
      await _open(
        tester,
        kind: DriverCaptureKind.documentFront,
        showPrep: false,
        onResult: (r) => result = r,
        openCamera: ({required bool front}) async =>
            _FakeSession(_jpg(), samples: [dark]),
      );
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 60));
      }
      expect(frameColor(tester), ExpressColors.blue);
      await tester.tap(find.byKey(const Key('driver-guided-shutter')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Usar esta foto'));
      await tester.pumpAndSettle();
      expect(result, isNotNull);
    });

    testWidgets(
      'cara: sin datos del detector la ayuda no bloquea ni dice «perfecto»',
      (tester) async {
        await load(tester);
        await _open(
          tester,
          kind: DriverCaptureKind.face,
          showPrep: false,
          loadCascade: () async => null,
          onResult: (_) {},
          openCamera: ({required bool front}) async =>
              _FakeSession(_jpg(), samples: [good]),
        );
        for (var i = 0; i < 6; i++) {
          await tester.pump(const Duration(milliseconds: 60));
        }
        expect(frameColor(tester), Colors.white);
        expect(find.text('Perfecto, toma la foto'), findsNothing);
        await tester.tap(find.byKey(const Key('driver-guided-shutter')));
        await tester.pumpAndSettle();
        expect(find.text('¿Se ve bien tu cara?'), findsOneWidget);
      },
    );

    testWidgets('si la lectura en vivo falla, la captura sigue funcionando', (
      tester,
    ) async {
      await _open(
        tester,
        kind: DriverCaptureKind.documentFront,
        showPrep: false,
        onResult: (_) {},
        openCamera: ({required bool front}) async => _ThrowingSession(_jpg()),
      );
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 60));
      }
      expect(tester.takeException(), isNull);
      await tester.tap(find.byKey(const Key('driver-guided-shutter')));
      await tester.pumpAndSettle();
      expect(find.text('¿Se lee todo?'), findsOneWidget);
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
