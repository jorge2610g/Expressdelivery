import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Rect, Size;

/// Fotograma pequeño en grises (RGBA) tomado de la capa Y de un video YUV.
///
/// [rotation] son los grados (0, 90, 180 o 270) que hay que girar la imagen del
/// sensor para verla derecha. [crop] está en coordenadas de la imagen ya
/// derecha. Devuelve null si los datos no alcanzan.
Uint8List? grayRgbaFromYPlane({
  required Uint8List y,
  required int srcWidth,
  required int srcHeight,
  required int rowStride,
  required int rotation,
  required Rect crop,
  required int outWidth,
  required int outHeight,
}) {
  if (srcWidth <= 0 || srcHeight <= 0 || outWidth <= 0 || outHeight <= 0) {
    return null;
  }
  if (rowStride < srcWidth || y.length < rowStride * (srcHeight - 1) + srcWidth) {
    return null;
  }
  if (crop.width <= 0 || crop.height <= 0) return null;
  final out = Uint8List(outWidth * outHeight * 4);
  for (var j = 0; j < outHeight; j++) {
    final v = crop.top + (j + 0.5) * crop.height / outHeight;
    for (var i = 0; i < outWidth; i++) {
      final u = crop.left + (i + 0.5) * crop.width / outWidth;
      final int xs;
      final int ys;
      switch (rotation) {
        case 90:
          xs = v.floor();
          ys = srcHeight - 1 - u.floor();
        case 180:
          xs = srcWidth - 1 - u.floor();
          ys = srcHeight - 1 - v.floor();
        case 270:
          xs = srcWidth - 1 - v.floor();
          ys = u.floor();
        default:
          xs = u.floor();
          ys = v.floor();
      }
      final cx = xs.clamp(0, srcWidth - 1);
      final cy = ys.clamp(0, srcHeight - 1);
      final g = y[cy * rowStride + cx];
      final o = (j * outWidth + i) * 4;
      out[o] = g;
      out[o + 1] = g;
      out[o + 2] = g;
      out[o + 3] = 255;
    }
  }
  return out;
}

/// Tamaño de la imagen ya derecha según el giro del sensor.
Size uprightSize(int srcWidth, int srcHeight, int rotation) =>
    (rotation == 90 || rotation == 270)
        ? Size(srcHeight.toDouble(), srcWidth.toDouble())
        : Size(srcWidth.toDouble(), srcHeight.toDouble());

/// Zona de la imagen derecha que corresponde al marco de la pantalla, más un
/// margen. La vista llena la pantalla recortando (cover); la cámara frontal se
/// ve como espejo. Devuelve el recorte, el marco dentro de él y el factor de
/// escala pedido para que el marco mida [targetFrameSide] píxeles.
({Rect crop, Rect region, double scale})? samplingWindow({
  required Size upright,
  required Size stage,
  required Rect frame,
  required bool mirrored,
  required bool face,
}) {
  final vw = upright.width;
  final vh = upright.height;
  if (vw <= 0 || vh <= 0 || stage.isEmpty || frame.isEmpty) return null;
  final cover = math.max(stage.width / vw, stage.height / vh);
  final ox = (stage.width - vw * cover) / 2;
  final oy = (stage.height - vh * cover) / 2;
  var left = (frame.left - ox) / cover;
  var right = (frame.right - ox) / cover;
  final top = (frame.top - oy) / cover;
  final bottom = (frame.bottom - oy) / cover;
  if (mirrored) {
    final l = vw - right;
    right = vw - left;
    left = l;
  }
  final fw = right - left;
  final fh = bottom - top;
  if (!(fw > 0) || !(fh > 0)) return null;
  final margin = face ? 0.3 : 0.35;
  final cl = math.max(0.0, left - fw * margin);
  final ct = math.max(0.0, top - fh * margin);
  final cr = math.min(vw, right + fw * margin);
  final cb = math.min(vh, bottom + fh * margin);
  if (cr - cl < 8 || cb - ct < 8) return null;
  final k = face ? 170 / fh : 180 / fw;
  return (
    crop: Rect.fromLTRB(cl, ct, cr, cb),
    region: Rect.fromLTRB(
      (left - cl) * k,
      (top - ct) * k,
      (right - cl) * k,
      (bottom - ct) * k,
    ),
    scale: k,
  );
}
