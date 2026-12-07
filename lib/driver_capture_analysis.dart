import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Rect;

import 'driver_face_detector.dart';

/// Análisis en vivo de la cámara de la captura guiada. Todo ocurre en el
/// teléfono sobre un fotograma pequeño: no se envía nada a ningún servidor.
/// Es una ayuda para el conductor, nunca un candado: los umbrales son
/// estimaciones y la foto siempre se puede tomar.

/// Fotograma reducido. [region] es el marco (rectángulo del documento o
/// rectángulo que contiene al óvalo) en píxeles de este fotograma.
class CaptureSample {
  const CaptureSample({
    required this.rgba,
    required this.width,
    required this.height,
    required this.region,
  });

  final Uint8List rgba;
  final int width;
  final int height;
  final Rect region;
}

enum CaptureLevel { searching, ready, warn }

class CaptureAssessment {
  const CaptureAssessment(this.level, this.message, {this.dark = false});

  final CaptureLevel level;

  /// Texto corto para el conductor; null = usar el texto de siempre.
  final String? message;

  /// Poca luz: sirve para resaltar la linterna.
  final bool dark;

  static const searching = CaptureAssessment(CaptureLevel.searching, null);

  @override
  bool operator ==(Object other) =>
      other is CaptureAssessment &&
      other.level == level &&
      other.message == message &&
      other.dark == dark;

  @override
  int get hashCode => Object.hash(level, message, dark);

  @override
  String toString() => 'CaptureAssessment($level, $message, dark=$dark)';
}

// ---- Umbrales (estimaciones, sin probar en teléfonos reales) ----

/// Brillo medio (0 a 255) dentro del marco por debajo del cual hay poca luz.
const double kCaptureDarkLuma = 45;

/// Varianza del Laplaciano (fotograma con el marco de ~180 px de ancho) por
/// debajo de la cual la imagen se considera borrosa.
const double kCaptureBlurVariance = 60;

/// Diferencia media entre dos mediciones seguidas (0 a 255) por encima de la
/// cual el teléfono se está moviendo.
const double kCaptureShakeDiff = 14;

/// Un borde cuenta si cambia al menos esto de brillo entre píxeles vecinos.
const double kCaptureEdgeStrength = 12;

/// Tolerancia de colocación del documento, en fracción del marco.
const double kCaptureFitTolerance = 0.11;

/// Desplazamiento (fracción del marco) desde el cual se avisa «Acércate» o
/// «Aleja un poco».
const double kCaptureSizeHint = 0.09;

/// Ajustes del detector de caras para la ayuda en vivo: no busca caras más
/// chicas que ~37 px (el óvalo mide ~170 px de alto) y se detiene en 250 mil
/// ventanas para no frenar la cámara.
const double kFaceDetectInitialScale = 1.5;
const int kFaceDetectMaxWindows = 250000;

Uint8List captureGray(Uint8List rgba) {
  final out = Uint8List(rgba.length ~/ 4);
  for (var i = 0, p = 0; i < out.length; i++, p += 4) {
    out[i] = (rgba[p] * 0.299 + rgba[p + 1] * 0.587 + rgba[p + 2] * 0.114)
        .round();
  }
  return out;
}

double captureMeanLuma(Uint8List gray, int w, int h, Rect r) {
  final x0 = r.left.floor().clamp(0, w - 1);
  final x1 = r.right.ceil().clamp(x0 + 1, w);
  final y0 = r.top.floor().clamp(0, h - 1);
  final y1 = r.bottom.ceil().clamp(y0 + 1, h);
  var sum = 0;
  for (var y = y0; y < y1; y++) {
    for (var x = x0; x < x1; x++) {
      sum += gray[y * w + x];
    }
  }
  return sum / ((x1 - x0) * (y1 - y0));
}

/// Varianza del Laplaciano dentro de [r]: mide la nitidez.
double captureLaplacianVariance(Uint8List gray, int w, int h, Rect r) {
  final x0 = r.left.floor().clamp(1, w - 2);
  final x1 = r.right.ceil().clamp(x0 + 1, w - 1);
  final y0 = r.top.floor().clamp(1, h - 2);
  final y1 = r.bottom.ceil().clamp(y0 + 1, h - 1);
  var n = 0;
  var sum = 0.0;
  var sumSq = 0.0;
  for (var y = y0; y < y1; y++) {
    for (var x = x0; x < x1; x++) {
      final i = y * w + x;
      final l =
          4 * gray[i] - gray[i - 1] - gray[i + 1] - gray[i - w] - gray[i + w];
      sum += l;
      sumSq += l * l;
      n++;
    }
  }
  if (n == 0) return 0;
  final mean = sum / n;
  return sumSq / n - mean * mean;
}

/// Resultado de buscar el borde de un lado del marco.
class _Side {
  const _Side(this.found, this.offset);
  final bool found;

  /// Distancia (px) del borde hallado al lado del marco; negativa = fuera.
  final double offset;
}

/// Busca una línea recta de borde cerca de un lado del marco.
/// [horizontal]: lado superior o inferior. [pos]: posición del lado (y o x).
/// [from]..[to]: tramo del lado que se revisa. [band]: cuánto se busca a cada lado.
_Side _findSide(
  Uint8List rgba,
  int w,
  int h, {
  required bool horizontal,
  required double pos,
  required double from,
  required double to,
  required double band,
}) {
  final a0 = from.round();
  final a1 = to.round();
  final b0 = math.max(1, (pos - band).round());
  final b1 = math.min((horizontal ? h : w) - 2, (pos + band).round());
  if (a1 - a0 < 8 || b1 - b0 < 3) return const _Side(false, 0);
  final points = <(int, int)>[];
  var total = 0;
  for (var a = a0; a <= a1; a++) {
    if (a < 1 || a > (horizontal ? w : h) - 2) continue;
    total++;
    // Se miran todos los cambios de brillo de la franja y, entre los fuertes,
    // se prefiere el más cercano al lado del marco (así el texto del
    // documento no le gana al borde).
    final grads = <int>[];
    var best = 0;
    for (var b = b0; b <= b1; b++) {
      // Cambio de color más fuerte entre los dos lados del punto (rojo, verde
      // o azul): así se ve un documento gris sobre fondo de otro color aunque
      // tengan el mismo brillo.
      int px(int bb, int c) {
        var s = 0;
        for (var d = -1; d <= 1; d++) {
          final x = horizontal ? (a + d).clamp(0, w - 1) : bb;
          final y = horizontal ? bb : (a + d).clamp(0, h - 1);
          s += rgba[(y * w + x) * 4 + c];
        }
        return s ~/ 3;
      }

      var grad = 0;
      for (var c = 0; c < 3; c++) {
        final d = (px(b + 1, c) - px(b - 1, c)).abs();
        if (d > grad) grad = d;
      }
      grads.add(grad);
      if (grad > best) best = grad;
    }
    if (best >= kCaptureEdgeStrength) {
      var bestAt = -1;
      var bestDist = 1 << 30;
      for (var i = 0; i < grads.length; i++) {
        if (grads[i] >= best * 0.6 && grads[i] >= kCaptureEdgeStrength) {
          final dist = ((b0 + i) - pos).abs().round();
          if (dist < bestDist) {
            bestDist = dist;
            bestAt = b0 + i;
          }
        }
      }
      if (bestAt >= 0) points.add((a, bestAt));
    }
  }
  if (total == 0 || points.length < total * 0.5) return const _Side(false, 0);
  return _fitLine(points, total, (a0 + a1) / 2, pos);
}

/// Ajusta una recta a los puntos de borde (con un poco de inclinación
/// permitida) y exige que la mayoría de los puntos caigan sobre ella.
_Side _fitLine(List<(int, int)> pts, int total, double mid, double pos) {
  var inliers = pts;
  double slope = 0;
  double intercept = 0;
  for (var round = 0; round < 3; round++) {
    final n = inliers.length;
    if (n < 4) return const _Side(false, 0);
    var sx = 0.0, sy = 0.0, sxx = 0.0, sxy = 0.0;
    for (final p in inliers) {
      sx += p.$1;
      sy += p.$2;
      sxx += p.$1 * p.$1;
      sxy += p.$1 * p.$2;
    }
    final den = n * sxx - sx * sx;
    slope = den == 0 ? 0 : (n * sxy - sx * sy) / den;
    intercept = (sy - slope * sx) / n;
    inliers = pts
        .where((p) => (p.$2 - (slope * p.$1 + intercept)).abs() <= 2.5)
        .toList();
  }
  if (inliers.length < total * 0.5 || slope.abs() > 0.12)
    return const _Side(false, 0);
  return _Side(true, slope * mid + intercept - pos);
}

/// Cómo está colocado el documento respecto al marco.
class DocumentFit {
  const DocumentFit(this.sides, this.offsets);

  /// Lados (arriba, abajo, izquierda, derecha) donde se halló un borde recto.
  final int sides;

  /// Desplazamientos relativos al tamaño del marco (positivo = hacia dentro).
  final List<double?> offsets;

  bool get fits =>
      sides == 4 &&
      offsets.every((o) => o != null && o.abs() <= kCaptureFitTolerance);

  /// El documento se ve más chico que el marco (al menos dos lados claramente
  /// por dentro y ninguno por fuera).
  bool get tooSmall {
    final o = offsets.whereType<double>();
    return o.where((v) => v > kCaptureSizeHint).length >= 2 &&
        o.every((v) => v > -kCaptureSizeHint * 0.5);
  }

  /// El documento se sale del marco.
  bool get tooBig {
    final o = offsets.whereType<double>();
    return o.where((v) => v < -kCaptureSizeHint).length >= 2 &&
        o.every((v) => v < kCaptureSizeHint * 0.5);
  }
}

DocumentFit _fitWithBand(
  Uint8List rgba,
  int w,
  int h,
  Rect f,
  double bandFraction,
) {
  final bandV = f.height * bandFraction;
  final bandH = f.width * bandFraction;
  final trimX = f.width * 0.12;
  final trimY = f.height * 0.12;
  final top = _findSide(
    rgba,
    w,
    h,
    horizontal: true,
    pos: f.top,
    from: f.left + trimX,
    to: f.right - trimX,
    band: bandV,
  );
  final bottom = _findSide(
    rgba,
    w,
    h,
    horizontal: true,
    pos: f.bottom,
    from: f.left + trimX,
    to: f.right - trimX,
    band: bandV,
  );
  final left = _findSide(
    rgba,
    w,
    h,
    horizontal: false,
    pos: f.left,
    from: f.top + trimY,
    to: f.bottom - trimY,
    band: bandH,
  );
  final right = _findSide(
    rgba,
    w,
    h,
    horizontal: false,
    pos: f.right,
    from: f.top + trimY,
    to: f.bottom - trimY,
    band: bandH,
  );
  // Positivo = el borde del documento queda dentro del marco.
  final offsets = <double?>[
    top.found ? top.offset / f.height : null,
    bottom.found ? -bottom.offset / f.height : null,
    left.found ? left.offset / f.width : null,
    right.found ? -right.offset / f.width : null,
  ];
  final sides = [top, bottom, left, right].where((s) => s.found).length;
  return DocumentFit(sides, offsets);
}

/// Primero una franja angosta alrededor del marco (para saber si el documento
/// está bien puesto) y, si no, una más ancha para saber si está lejos o se sale.
DocumentFit analyzeDocumentFit(Uint8List rgba, int w, int h, Rect f) {
  final near = _fitWithBand(rgba, w, h, f, 0.2);
  if (near.fits) return near;
  final wide = _fitWithBand(rgba, w, h, f, 0.32);
  return wide.sides >= near.sides ? wide : near;
}

/// Mini fotograma en gris del marco, para comparar con la medición anterior.
Uint8List _thumb(
  Uint8List gray,
  int w,
  int h,
  Rect r, {
  int tw = 32,
  int th = 20,
}) {
  final out = Uint8List(tw * th);
  for (var y = 0; y < th; y++) {
    for (var x = 0; x < tw; x++) {
      final sx = (r.left + (x + 0.5) * r.width / tw).floor().clamp(0, w - 1);
      final sy = (r.top + (y + 0.5) * r.height / th).floor().clamp(0, h - 1);
      out[y * tw + x] = gray[sy * w + sx];
    }
  }
  return out;
}

/// Detector de caras: recibe RGBA y devuelve las caras halladas.
typedef FaceFinder = List<FaceBox> Function(Uint8List rgba, int w, int h);

class _Raw {
  const _Raw(this.level, this.message, this.dark);
  final CaptureLevel level;
  final String? message;
  final bool dark;
  bool same(_Raw o) =>
      level == o.level && message == o.message && dark == o.dark;
}

/// Evalúa cada fotograma y evita que el estado parpadee: «listo» pide 3
/// mediciones buenas seguidas; los avisos y volver a buscar, 2.
class CaptureAssistant {
  CaptureAssistant({required this.face, this.faceFinder});

  /// true = óvalo de cara; false = marco de documento.
  final bool face;

  /// Detector de caras. Null = sin detector (solo luz y movimiento).
  FaceFinder? faceFinder;

  CaptureAssessment _shown = CaptureAssessment.searching;
  CaptureAssessment get current => _shown;

  Uint8List? _prevThumb;
  _Raw? _candidate;
  int _count = 0;

  CaptureAssessment update(CaptureSample s) {
    final raw = _measure(s);
    final asNow = CaptureAssessment(raw.level, raw.message, dark: raw.dark);
    if (asNow == _shown) {
      _candidate = null;
      _count = 0;
      return _shown;
    }
    if (_candidate != null && _candidate!.same(raw)) {
      _count++;
    } else {
      _candidate = raw;
      _count = 1;
    }
    final need = raw.level == CaptureLevel.ready ? 3 : 2;
    if (_count >= need) {
      _shown = asNow;
      _candidate = null;
      _count = 0;
    }
    return _shown;
  }

  _Raw _measure(CaptureSample s) {
    final gray = captureGray(s.rgba);
    final w = s.width;
    final h = s.height;
    final region = s.region;
    final luma = captureMeanLuma(gray, w, h, region);
    final dark = luma < kCaptureDarkLuma;

    final thumb = _thumb(gray, w, h, region);
    var shaky = false;
    final prev = _prevThumb;
    if (prev != null) {
      var diff = 0;
      for (var i = 0; i < thumb.length; i++) {
        diff += (thumb[i] - prev[i]).abs();
      }
      shaky = diff / thumb.length > kCaptureShakeDiff;
    }
    _prevThumb = thumb;

    if (dark) return _Raw(CaptureLevel.warn, 'Muy oscuro. Busca más luz', true);
    if (shaky)
      return const _Raw(CaptureLevel.warn, 'Mantén quieto el teléfono', false);

    if (face) return _measureFace(s, luma);

    final blur = captureLaplacianVariance(gray, w, h, region);
    if (blur < kCaptureBlurVariance) {
      return const _Raw(CaptureLevel.warn, 'Mantén quieto el teléfono', false);
    }
    final fit = analyzeDocumentFit(s.rgba, w, h, region);
    if (fit.fits)
      return const _Raw(CaptureLevel.ready, 'Listo, toma la foto', false);
    if (fit.tooSmall) return const _Raw(CaptureLevel.warn, 'Acércate', false);
    if (fit.tooBig)
      return const _Raw(CaptureLevel.warn, 'Aleja un poco', false);
    return const _Raw(CaptureLevel.searching, null, false);
  }

  _Raw _measureFace(CaptureSample s, double luma) {
    final finder = faceFinder;
    if (finder == null) {
      // Sin detector no se puede saber si hay una cara: solo se ayuda con la luz.
      return const _Raw(CaptureLevel.searching, null, false);
    }
    final faces = finder(s.rgba, s.width, s.height)
      ..sort((a, b) => (b.width * b.total).compareTo(a.width * a.total));
    if (faces.isEmpty) return const _Raw(CaptureLevel.searching, null, false);
    if (faces.length > 1 && faces[1].width >= faces[0].width * 0.6) {
      return const _Raw(
        CaptureLevel.warn,
        'Que salgas solo tú en la foto',
        false,
      );
    }
    final f = faces.first;
    final oval = s.region;
    final ratio = f.height / oval.height;
    final dx = (f.centerX - oval.center.dx) / oval.width;
    final dy = (f.centerY - oval.center.dy) / oval.height;
    if (ratio < 0.38) return const _Raw(CaptureLevel.warn, 'Acércate', false);
    if (ratio > 0.95)
      return const _Raw(CaptureLevel.warn, 'Aleja un poco', false);
    if (dx.abs() > 0.18 || dy.abs() > 0.2) {
      return const _Raw(CaptureLevel.warn, 'Centra tu cara', false);
    }
    return const _Raw(CaptureLevel.ready, 'Perfecto, toma la foto', false);
  }
}
