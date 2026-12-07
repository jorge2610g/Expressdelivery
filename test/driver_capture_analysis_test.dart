import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:expressdelivery/driver_capture_analysis.dart';
import 'package:expressdelivery/driver_face_detector.dart';
import 'package:flutter_test/flutter_test.dart';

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

CaptureAssessment feed(CaptureAssistant a, CaptureSample s, int times) {
  var out = a.current;
  for (var i = 0; i < times; i++) {
    out = a.update(s);
  }
  return out;
}

void main() {
  group('análisis del documento (foto real)', () {
    testWidgets('el documento bien puesto da brillo, nitidez y 4 bordes', (
      t,
    ) async {
      await t.runAsync(() async {
        for (final fw in [140.0, 160.0, 180.0, 200.0, 220.0]) {
          final s = await docSample(frameWidth: fw);
          final g = captureGray(s.rgba);
          final luma = captureMeanLuma(g, s.width, s.height, s.region);
          final lap = captureLaplacianVariance(g, s.width, s.height, s.region);
          expect(
            luma,
            inInclusiveRange(kCaptureDarkLuma, 140),
            reason: 'fw=$fw',
          );
          expect(lap, greaterThan(kCaptureBlurVariance * 2), reason: 'fw=$fw');
          final fit = analyzeDocumentFit(s.rgba, s.width, s.height, s.region);
          expect(fit.fits, isTrue, reason: 'fw=$fw offsets=${fit.offsets}');
        }
      });
    });

    testWidgets('con el marco movido o sin documento no dice «listo»', (
      t,
    ) async {
      await t.runAsync(() async {
        for (final c in [
          (1.0, 250.0, 0.0),
          (1.0, 0.0, 150.0),
          (1.3, 0.0, 0.0),
          (0.75, 0.0, 0.0),
        ]) {
          final s = await docSample(frameScale: c.$1, dx: c.$2, dy: c.$3);
          final fit = analyzeDocumentFit(s.rgba, s.width, s.height, s.region);
          expect(fit.fits, isFalse, reason: '$c ${fit.offsets}');
        }
      });
    });

    testWidgets('marco más chico que el documento: «Aleja un poco»', (t) async {
      await t.runAsync(() async {
        final s = await docSample(frameScale: 0.75);
        final a = CaptureAssistant(face: false);
        final out = feed(a, s, 3);
        expect(out.level, CaptureLevel.warn);
        expect(out.message, 'Aleja un poco');
      });
    });

    testWidgets('una imagen borrosa se mide con menos nitidez', (t) async {
      await t.runAsync(() async {
        final sharp = await docSample();
        final blurry = await docSample(blur: 3);
        double lap(CaptureSample s) => captureLaplacianVariance(
          captureGray(s.rgba),
          s.width,
          s.height,
          s.region,
        );
        expect(lap(blurry), lessThan(lap(sharp) / 4));
        expect(lap(blurry), lessThan(kCaptureBlurVariance * 2));
      });
    });
  });

  group('estados con estabilidad', () {
    testWidgets('«listo» pide 3 mediciones seguidas y la luz baja pone ámbar', (
      t,
    ) async {
      await t.runAsync(() async {
        final good = await docSample();
        final a = CaptureAssistant(face: false);
        expect(a.update(good), CaptureAssessment.searching);
        expect(a.update(good), CaptureAssessment.searching);
        final ready = a.update(good);
        expect(ready.level, CaptureLevel.ready);
        expect(ready.message, 'Listo, toma la foto');

        final dark = await docSample(gain: 0.25);
        // Una sola medición mala no apaga el verde.
        expect(a.update(dark).level, CaptureLevel.ready);
        final warn = a.update(dark);
        expect(warn.level, CaptureLevel.warn);
        expect(warn.message, 'Muy oscuro. Busca más luz');
        expect(warn.dark, isTrue);
      });
    });

    testWidgets('si el teléfono se mueve avisa que lo mantenga quieto', (
      t,
    ) async {
      await t.runAsync(() async {
        final a = CaptureAssistant(face: false);
        final one = await docSample();
        final shifted = await docSample(dx: 0.0, gain: 1);
        // Dos fotogramas muy distintos seguidos (se simula con otro brillo/escena).
        final other = CaptureSample(
          rgba: Uint8List.fromList(
            List<int>.generate(
              one.rgba.length,
              (i) => i % 4 == 3 ? 255 : (i ~/ 4 % 7) * 30 + 40,
            ),
          ),
          width: one.width,
          height: one.height,
          region: one.region,
        );
        a.update(shifted);
        a.update(other);
        final out = a.update(shifted);
        final out2 = a.update(other);
        expect([
          out.message,
          out2.message,
        ], contains('Mantén quieto el teléfono'));
      });
    });
  });

  group('detector de caras (port a Dart)', () {
    // Resultado de la versión original (face_detector.mjs) sobre la misma imagen.
    test('da lo mismo que el detector original', () {
      final cascade = parseFaceCascade(
        File('test/fixtures/tracking_face_cascade_1.1.3.js').readAsStringSync(),
      )!;
      final gray = File(
        'test/fixtures/faces_gray_300x173.bin',
      ).readAsBytesSync();
      final rgba = Uint8List(300 * 173 * 4);
      for (var i = 0; i < 300 * 173; i++) {
        rgba[i * 4] = rgba[i * 4 + 1] = rgba[i * 4 + 2] = gray[i];
        rgba[i * 4 + 3] = 255;
      }
      final faces = detectFaces(rgba, 300, 173, cascade)
        ..sort((a, b) => a.x.compareTo(b.x));
      expect(
        faces
            .map((f) => '${f.x},${f.y},${f.width},${f.height},${f.total}')
            .toList(),
        ['18,35,61,61,2', '98,58,66,66,3', '220,23,61,61,4'],
      );
      final big = detectFaces(rgba, 300, 173, cascade, initialScale: 2)
        ..sort((a, b) => a.x.compareTo(b.x));
      expect(
        big
            .map((f) => '${f.x},${f.y},${f.width},${f.height},${f.total}')
            .toList(),
        ['16,36,60,60,4', '215,19,67,67,3'],
      );
    });

    test('rechaza una cascada dañada', () {
      expect(parseFaceCascade('nada'), isNull);
      expect(parseFaceCascade('new Float64Array([1,2,3])'), isNull);
    });
  });

  group('óvalo de la cara', () {
    late Float64List cascade;
    late Uint8List rgba;
    const w = 300;
    const h = 173;

    setUpAll(() {
      cascade = parseFaceCascade(
        File('test/fixtures/tracking_face_cascade_1.1.3.js').readAsStringSync(),
      )!;
      final gray = File(
        'test/fixtures/faces_gray_300x173.bin',
      ).readAsBytesSync();
      rgba = Uint8List(w * h * 4);
      for (var i = 0; i < w * h; i++) {
        rgba[i * 4] = rgba[i * 4 + 1] = rgba[i * 4 + 2] = gray[i];
        rgba[i * 4 + 3] = 255;
      }
    });

    FaceFinder finder() =>
        (r, ww, hh) => detectFaces(
          r,
          ww,
          hh,
          cascade,
          initialScale: kFaceDetectInitialScale,
          maxWindows: kFaceDetectMaxWindows,
        );

    // Recorte de 105x125 con una sola cara (la del medio) y el óvalo alrededor.
    CaptureSample crop({required ui.Rect oval}) {
      const x0 = 80, y0 = 30, cw = 105, ch = 125;
      final out = Uint8List(cw * ch * 4);
      for (var y = 0; y < ch; y++) {
        for (var x = 0; x < cw; x++) {
          final s = ((y0 + y) * w + x0 + x) * 4;
          final d = (y * cw + x) * 4;
          out.setRange(d, d + 4, rgba.sublist(s, s + 4));
        }
      }
      return CaptureSample(rgba: out, width: cw, height: ch, region: oval);
    }

    test(
      'una cara bien centrada y de buen tamaño da «Perfecto, toma la foto»',
      () {
        final a = CaptureAssistant(face: true, faceFinder: finder());
        final s = crop(
          oval: ui.Rect.fromCenter(
            center: const ui.Offset(51, 61),
            width: 77,
            height: 100,
          ),
        );
        final out = feed(a, s, 3);
        expect(out.level, CaptureLevel.ready);
        expect(out.message, 'Perfecto, toma la foto');
      },
    );

    test('cara descentrada: «Centra tu cara»', () {
      final a = CaptureAssistant(face: true, faceFinder: finder());
      final s = crop(
        oval: ui.Rect.fromCenter(
          center: const ui.Offset(85, 61),
          width: 77,
          height: 100,
        ),
      );
      final out = feed(a, s, 2);
      expect(out.message, 'Centra tu cara');
      expect(out.level, CaptureLevel.warn);
    });

    test('cara chica en el óvalo: «Acércate»; muy grande: «Aleja un poco»', () {
      var a = CaptureAssistant(face: true, faceFinder: finder());
      var out = feed(
        a,
        crop(
          oval: ui.Rect.fromCenter(
            center: const ui.Offset(51, 61),
            width: 150,
            height: 200,
          ),
        ),
        2,
      );
      expect(out.message, 'Acércate');
      a = CaptureAssistant(face: true, faceFinder: finder());
      out = feed(
        a,
        crop(
          oval: ui.Rect.fromCenter(
            center: const ui.Offset(51, 61),
            width: 50,
            height: 62,
          ),
        ),
        2,
      );
      expect(out.message, 'Aleja un poco');
    });

    test(
      'sin detector (sin red) nunca dice «perfecto» ni bloquea: solo busca',
      () {
        final a = CaptureAssistant(face: true);
        final s = crop(
          oval: ui.Rect.fromCenter(
            center: const ui.Offset(51, 61),
            width: 77,
            height: 100,
          ),
        );
        final out = feed(a, s, 5);
        expect(out.level, CaptureLevel.searching);
      },
    );

    test('con poca luz avisa aunque no haya detector', () {
      final a = CaptureAssistant(face: true);
      final base = crop(
        oval: ui.Rect.fromCenter(
          center: const ui.Offset(51, 61),
          width: 77,
          height: 100,
        ),
      );
      final dark = CaptureSample(
        rgba: Uint8List.fromList(
          List<int>.generate(
            base.rgba.length,
            (i) => i % 4 == 3 ? 255 : base.rgba[i] ~/ 6,
          ),
        ),
        width: base.width,
        height: base.height,
        region: base.region,
      );
      final out = feed(a, dark, 2);
      expect(out.level, CaptureLevel.warn);
      expect(out.message, 'Muy oscuro. Busca más luz');
    });

    test('dos caras seguidas: pide que salga solo una persona', () {
      final a = CaptureAssistant(face: true, faceFinder: finder());
      // Imagen completa: 3 caras.
      final s = CaptureSample(
        rgba: rgba,
        width: w,
        height: h,
        region: ui.Rect.fromCenter(
          center: const ui.Offset(131, 91),
          width: 77,
          height: 100,
        ),
      );
      final out = feed(a, s, 2);
      expect(out.message, 'Que salgas solo tú en la foto');
    });
  });
}
