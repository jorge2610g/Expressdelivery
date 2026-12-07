import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';

import 'package:expressdelivery/driver_capture_crop.dart';

void main() {
  const video = Size(1920, 1080);

  test('marco centrado, video mas ancho que la vista (cover)', () {
    // Vista 400x400: cover = 400/1080; se ve 1080x1080 centrado en el video.
    const stage = Size(400, 400);
    final r = documentCropRect(
      video: video,
      stage: stage,
      frame: const Rect.fromLTWH(40, 100, 320, 200),
    )!;
    // Marco en video: ancho 320/0.37037=864, alto 540, centrado en (960,540).
    expect(r.center.dx, closeTo(960, 0.5));
    expect(r.center.dy, closeTo(540, 0.5));
    expect(r.width, closeTo(864 * 1.1, 0.5));
    expect(r.height, closeTo(540 * 1.1, 0.5));
  });

  test('marco desplazado hacia arriba a la izquierda', () {
    const stage = Size(400, 400);
    final r = documentCropRect(
      video: video,
      stage: stage,
      frame: const Rect.fromLTWH(20, 20, 200, 120),
    )!;
    final k = 1080 / 400;
    final ox = (1920 - 400 * k) / 2;
    expect(r.left, closeTo(ox + 20 * k - 200 * k * 0.05, 0.5));
    expect(r.top, closeTo(20 * k - 120 * k * 0.05, 0.5));
  });

  test('video mas alto que la vista', () {
    const tall = Size(1080, 1920);
    const stage = Size(400, 400);
    final r = documentCropRect(
      video: tall,
      stage: stage,
      frame: const Rect.fromLTWH(40, 100, 320, 200),
    )!;
    final k = 1080 / 400;
    expect(r.center.dx, closeTo(540, 0.5));
    expect(r.center.dy, closeTo(960, 0.5));
    expect(r.width, closeTo(320 * k * 1.1, 0.5));
  });

  test('el margen no se sale de la imagen', () {
    const stage = Size(400, 400);
    final r = documentCropRect(
      video: video,
      stage: stage,
      frame: const Rect.fromLTWH(0, 0, 400, 400),
    )!;
    expect(r.top, 0);
    expect(r.bottom, 1080);
    expect(r.left, greaterThanOrEqualTo(0));
    expect(r.right, lessThanOrEqualTo(1920));
  });

  test('camara frontal: se invierte horizontalmente', () {
    const stage = Size(400, 400);
    const frame = Rect.fromLTWH(20, 100, 200, 150);
    final a = documentCropRect(video: video, stage: stage, frame: frame)!;
    final b = documentCropRect(
      video: video,
      stage: stage,
      frame: frame,
      mirrored: true,
    )!;
    expect(b.center.dx, closeTo(1920 - a.center.dx, 0.5));
    expect(b.width, closeTo(a.width, 0.001));
  });

  test('cae a nulo si el marco se sale del video', () {
    expect(
      documentCropRect(
        video: video,
        stage: const Size(400, 400),
        frame: const Rect.fromLTWH(-200, 0, 300, 300),
      ),
      isNull,
    );
  });

  test('cae a nulo si el marco es muy pequeno o los datos son invalidos', () {
    const stage = Size(400, 400);
    expect(
      documentCropRect(
        video: video,
        stage: stage,
        frame: const Rect.fromLTWH(100, 100, 60, 40),
      ),
      isNull,
    );
    expect(
      documentCropRect(
        video: const Size(0, 0),
        stage: stage,
        frame: const Rect.fromLTWH(10, 10, 300, 200),
      ),
      isNull,
    );
    expect(
      documentCropRect(
        video: video,
        stage: Size.zero,
        frame: const Rect.fromLTWH(10, 10, 300, 200),
      ),
      isNull,
    );
  });
}
