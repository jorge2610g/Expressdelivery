import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show Rect;

import 'package:flutter/foundation.dart' show compute;
import 'package:image/image.dart' as img;

import 'driver_photo_upload.dart';

/// Recorta la foto JPEG a la zona [normalized] (fracciones 0..1 de la foto ya
/// enderezada), la reduce al lado máximo de las fotos del conductor y guarda el
/// resultado en [outPath]. Devuelve false si algo falla y entonces quien llama
/// conserva la foto completa. Corre en un aislado: decodificar una foto de
/// varios megapíxeles bloquearía la pantalla.
Future<bool> cropJpegToNormalized(
  String inPath,
  String outPath,
  Rect normalized,
) async {
  try {
    return await compute(_cropTask, <Object>[
      inPath,
      outPath,
      normalized.left,
      normalized.top,
      normalized.right,
      normalized.bottom,
    ]);
  } catch (_) {
    return false;
  }
}

bool _cropTask(List<Object> a) {
  try {
    final bytes = File(a[0] as String).readAsBytesSync();
    final out = cropJpegBytes(
      bytes,
      Rect.fromLTRB(a[2] as double, a[3] as double, a[4] as double, a[5] as double),
    );
    if (out == null) return false;
    File(a[1] as String).writeAsBytesSync(out, flush: true);
    return true;
  } catch (_) {
    return false;
  }
}

/// Parte pura y probable: recorte + reducción + codificación JPEG.
List<int>? cropJpegBytes(List<int> bytes, Rect normalized) {
  final decoded = img.decodeJpg(Uint8List.fromList(bytes));
  if (decoded == null) return null;
  final upright = img.bakeOrientation(decoded);
  final w = upright.width;
  final h = upright.height;
  final x = (normalized.left * w).round().clamp(0, w - 1);
  final y = (normalized.top * h).round().clamp(0, h - 1);
  final cw = (normalized.width * w).round().clamp(1, w - x);
  final ch = (normalized.height * h).round().clamp(1, h - y);
  if (cw < 64 || ch < 64) return null;
  var cropped = img.copyCrop(upright, x: x, y: y, width: cw, height: ch);
  final longest = cw > ch ? cw : ch;
  if (longest > kDriverPhotoMaxSide) {
    cropped = cw >= ch
        ? img.copyResize(cropped, width: kDriverPhotoMaxSide)
        : img.copyResize(cropped, height: kDriverPhotoMaxSide);
  }
  return img.encodeJpg(cropped, quality: kDriverPhotoQuality);
}
