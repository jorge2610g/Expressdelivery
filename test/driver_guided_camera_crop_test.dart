import 'dart:typed_data';
import 'dart:ui' show Rect;

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:expressdelivery/driver_guided_camera_crop.dart';

void main() {
  test('recorta la foto a la zona pedida y la reduce', () {
    final src = img.Image(width: 4000, height: 3000);
    img.fill(src, color: img.ColorRgb8(0, 0, 255));
    img.fillRect(src,
        x1: 1000, y1: 750, x2: 3000, y2: 2250, color: img.ColorRgb8(255, 0, 0));
    final jpg = img.encodeJpg(src, quality: 90);
    final out = cropJpegBytes(jpg, const Rect.fromLTRB(0.25, 0.25, 0.75, 0.75));
    expect(out, isNotNull);
    final res = img.decodeJpg(Uint8List.fromList(out!))!;
    expect(res.width, 1600);
    expect(res.height, 1200);
    final p = res.getPixel(800, 600);
    expect(p.r > 200 && p.b < 80, isTrue);
  });

  test('una zona diminuta devuelve null para conservar la foto completa', () {
    final src = img.Image(width: 400, height: 300);
    final out = cropJpegBytes(img.encodeJpg(src), const Rect.fromLTRB(0, 0, 0.05, 0.05));
    expect(out, isNull);
  });
}
