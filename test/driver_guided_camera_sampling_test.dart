import 'dart:typed_data';
import 'dart:ui';

import 'package:expressdelivery/driver_guided_camera_sampling.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Imagen del sensor de 4x2 (acostada) con valores 0..7.
  final y = Uint8List.fromList([0, 1, 2, 3, 4, 5, 6, 7]);

  Uint8List gray(Uint8List rgba) =>
      Uint8List.fromList([for (var i = 0; i < rgba.length; i += 4) rgba[i]]);

  test('sin giro copia la imagen tal cual', () {
    final out = grayRgbaFromYPlane(
      y: y, srcWidth: 4, srcHeight: 2, rowStride: 4, rotation: 0,
      crop: const Rect.fromLTWH(0, 0, 4, 2), outWidth: 4, outHeight: 2,
    )!;
    expect(gray(out), [0, 1, 2, 3, 4, 5, 6, 7]);
  });

  test('giro de 90° deja la imagen de pie (2 de ancho por 4 de alto)', () {
    final out = grayRgbaFromYPlane(
      y: y, srcWidth: 4, srcHeight: 2, rowStride: 4, rotation: 90,
      crop: const Rect.fromLTWH(0, 0, 2, 4), outWidth: 2, outHeight: 4,
    )!;
    // Fila de arriba de la imagen derecha = columna izquierda del sensor, de abajo hacia arriba.
    expect(gray(out), [4, 0, 5, 1, 6, 2, 7, 3]);
  });

  test('giro de 270° es el inverso del de 90°', () {
    final out = grayRgbaFromYPlane(
      y: y, srcWidth: 4, srcHeight: 2, rowStride: 4, rotation: 270,
      crop: const Rect.fromLTWH(0, 0, 2, 4), outWidth: 2, outHeight: 4,
    )!;
    expect(gray(out), [3, 7, 2, 6, 1, 5, 0, 4]);
  });

  test('respeta el ancho de fila (rowStride) mayor que el ancho', () {
    final padded = Uint8List.fromList([0, 1, 2, 3, 99, 99, 4, 5, 6, 7, 99, 99]);
    final out = grayRgbaFromYPlane(
      y: padded, srcWidth: 4, srcHeight: 2, rowStride: 6, rotation: 0,
      crop: const Rect.fromLTWH(0, 0, 4, 2), outWidth: 4, outHeight: 2,
    )!;
    expect(gray(out), [0, 1, 2, 3, 4, 5, 6, 7]);
  });

  test('datos que no alcanzan devuelven null', () {
    expect(
      grayRgbaFromYPlane(
        y: Uint8List(3), srcWidth: 4, srcHeight: 2, rowStride: 4, rotation: 0,
        crop: const Rect.fromLTWH(0, 0, 4, 2), outWidth: 4, outHeight: 2,
      ),
      isNull,
    );
  });

  test('ventana de muestreo: marco centrado dentro de la vista', () {
    final w = samplingWindow(
      upright: const Size(1080, 1920),
      stage: const Size(360, 640),
      frame: const Rect.fromLTWH(30, 200, 300, 190),
      mirrored: false,
      face: false,
    )!;
    expect(w.crop.left, greaterThanOrEqualTo(0));
    expect(w.crop.right, lessThanOrEqualTo(1080));
    expect(w.region.width, closeTo(180, 0.5));
  });

  test('cámara frontal refleja el marco de izquierda a derecha', () {
    final a = samplingWindow(
      upright: const Size(1080, 1920), stage: const Size(360, 640),
      frame: const Rect.fromLTWH(10, 200, 100, 190), mirrored: false, face: true,
    )!;
    final b = samplingWindow(
      upright: const Size(1080, 1920), stage: const Size(360, 640),
      frame: const Rect.fromLTWH(10, 200, 100, 190), mirrored: true, face: true,
    )!;
    expect(b.crop.left, greaterThan(a.crop.left));
  });
}
