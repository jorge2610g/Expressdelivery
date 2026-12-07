import 'dart:math' as math;
import 'dart:typed_data';

/// Detector local de caras frontales (Viola-Jones, cascada Haar de OpenCV).
/// Port a Dart de supabase/functions/luxand-face-check/face_detector.mjs
/// (tracking.js v1.1.3, licencia BSD). Todo ocurre en el teléfono: no envía
/// nada. Los datos de la cascada se descargan una vez (ver driver_face_cascade).

/// Convierte el archivo face-min.js de tracking.js en la tabla del detector.
Float64List? parseFaceCascade(String text) {
  final m = RegExp(r'new Float64Array\(\[([^\]]*)\]\)').firstMatch(text);
  if (m == null) return null;
  final parts = m.group(1)!.split(',');
  final out = Float64List(parts.length);
  for (var i = 0; i < parts.length; i++) {
    final v = double.tryParse(parts[i]);
    if (v == null || !v.isFinite) return null;
    out[i] = v;
  }
  if (out.length < 10000 || out[0] != 20 || out[1] != 20) return null;
  return out;
}

class FaceBox {
  const FaceBox(this.x, this.y, this.width, this.height, this.total);
  final int x;
  final int y;
  final int width;
  final int height;

  /// Cuántas ventanas coincidieron (más es más seguro).
  final int total;

  double get centerX => x + width / 2;
  double get centerY => y + height / 2;

  @override
  String toString() => 'FaceBox($x,$y,${width}x$height,n=$total)';
}

class _Integrals {
  _Integrals(this.sat, this.sq, this.tilt);
  final Float64List sat;
  final Float64List sq;
  final Float64List tilt;
}

double _at(Float64List a, int i) => i < 0 ? 0 : a[i];

double _tiltAt(Float64List a, int i) =>
    i < 0 || i >= a.length ? double.nan : a[i];

_Integrals _integrals(Uint8List rgba, int w, int h) {
  final sat = Float64List(w * h);
  final sq = Float64List(w * h);
  final tilt = Float64List(w * h);
  for (var i = 0; i < h; i++) {
    for (var j = 0; j < w; j++) {
      final p4 = (i * w + j) * 4;
      final px =
          (rgba[p4] * 0.299 + rgba[p4 + 1] * 0.587 + rgba[p4 + 2] * 0.114)
              .toInt();
      final k = i * w + j;
      sat[k] = _at(sat, k - w) + _at(sat, k - 1) + px - _at(sat, k - w - 1);
      sq[k] = _at(sq, k - w) + _at(sq, k - 1) + px * px - _at(sq, k - w - 1);
      var above = 0;
      if (i > 0) {
        final a4 = p4 - w * 4;
        above = (rgba[a4] * 0.299 + rgba[a4 + 1] * 0.587 + rgba[a4 + 2] * 0.114)
            .toInt();
      }
      tilt[k] =
          _at(tilt, k - w - 1) +
          _at(tilt, k - w + 1) -
          _at(tilt, k - w - w) +
          px +
          above;
    }
  }
  return _Integrals(sat, sq, tilt);
}

bool _evalStages(
  Float64List data,
  _Integrals I,
  int i,
  int j,
  int w,
  int bw,
  int bh,
  double scale,
) {
  final inv = 1.0 / (bw * bh);
  final a = i * w + j;
  final b = a + bw;
  final d = a + bh * w;
  final c = d + bw;
  final mean = (I.sat[a] - I.sat[b] - I.sat[d] + I.sat[c]) * inv;
  final variance = (I.sq[a] - I.sq[b] - I.sq[d] + I.sq[c]) * inv - mean * mean;
  final sd = variance > 0 ? math.sqrt(variance) : 1.0;
  final length = data.length;
  var p = 2;
  while (p < length) {
    var stageSum = 0.0;
    final stageThreshold = data[p++];
    var nodes = data[p++].toInt();
    while (nodes-- > 0) {
      var rectsSum = 0.0;
      final tilted = data[p++];
      final rl = data[p++].toInt();
      for (var r = 0; r < rl; r++) {
        final left = (j + data[p++] * scale + 0.5).toInt();
        final top = (i + data[p++] * scale + 0.5).toInt();
        final rw = (data[p++] * scale + 0.5).toInt();
        final rh = (data[p++] * scale + 0.5).toInt();
        final weight = data[p++];
        if (tilted != 0) {
          final w1 = (left - rh + rw) + (top + rw + rh - 1) * w;
          final w2 = left + (top - 1) * w;
          final w3 = (left - rh) + (top + rh - 1) * w;
          final w4 = (left + rw) + (top + rw - 1) * w;
          rectsSum +=
              (_tiltAt(I.tilt, w1) +
                  _tiltAt(I.tilt, w2) -
                  _tiltAt(I.tilt, w3) -
                  _tiltAt(I.tilt, w4)) *
              weight;
        } else {
          final w1 = top * w + left;
          final w2 = w1 + rw;
          final w3 = w1 + rh * w;
          final w4 = w3 + rw;
          rectsSum +=
              (_tiltAt(I.sat, w1) - _tiltAt(I.sat, w2) - _tiltAt(I.sat, w3) + _tiltAt(I.sat, w4)) *
              weight;
        }
      }
      final nodeThreshold = data[p++];
      final nodeLeft = data[p++];
      final nodeRight = data[p++];
      stageSum += rectsSum * inv < nodeThreshold * sd ? nodeLeft : nodeRight;
    }
    if (stageSum < stageThreshold) return false;
  }
  return true;
}

class _Rect {
  _Rect(this.x, this.y, this.width, this.height);
  final int x;
  final int y;
  final int width;
  final int height;
}

List<FaceBox> _merge(List<_Rect> rects) {
  final parent = List<int>.generate(rects.length, (i) => i);
  int find(int x) {
    while (parent[x] != x) {
      parent[x] = parent[parent[x]];
      x = parent[x];
    }
    return x;
  }

  for (var i = 0; i < rects.length; i++) {
    for (var j = i + 1; j < rects.length; j++) {
      final a = rects[i];
      final b = rects[j];
      final x1 = a.x > b.x ? a.x : b.x;
      final y1 = a.y > b.y ? a.y : b.y;
      final x2 = (a.x + a.width) < (b.x + b.width)
          ? a.x + a.width
          : b.x + b.width;
      final y2 = (a.y + a.height) < (b.y + b.height)
          ? a.y + a.height
          : b.y + b.height;
      if (x2 <= x1 || y2 <= y1) continue;
      final ov = (x2 - x1) * (y2 - y1);
      if (ov / (a.width * a.height) >= 0.5 &&
          ov / (b.width * b.height) >= 0.5) {
        parent[find(i)] = find(j);
      }
    }
  }
  final groups = <int, List<int>>{};
  for (var i = 0; i < rects.length; i++) {
    final g = groups.putIfAbsent(find(i), () => [0, 0, 0, 0, 0]);
    g[0]++;
    g[1] += rects[i].x;
    g[2] += rects[i].y;
    g[3] += rects[i].width;
    g[4] += rects[i].height;
  }
  return [
    for (final g in groups.values)
      FaceBox(
        (g[1] / g[0]).round(),
        (g[2] / g[0]).round(),
        (g[3] / g[0]).round(),
        (g[4] / g[0]).round(),
        g[0],
      ),
  ];
}

/// Busca caras en una imagen RGBA de [w]x[h]. [maxWindows] acota el tiempo.
List<FaceBox> detectFaces(
  Uint8List rgba,
  int w,
  int h,
  Float64List cascade, {
  double initialScale = 1.0,
  double scaleFactor = 1.25,
  double stepSize = 1.5,
  int minNeighbors = 2,
  int maxWindows = 4000000,
}) {
  final I = _integrals(rgba, w, h);
  final rects = <_Rect>[];
  var scale = initialScale * scaleFactor;
  var bw = (scale * cascade[0]).toInt();
  var bh = (scale * cascade[1]).toInt();
  var windows = 0;
  while (bw < w && bh < h) {
    final step = (scale * stepSize + 0.5).toInt();
    for (var i = 0; i < h - bh; i += step) {
      for (var j = 0; j < w - bw; j += step) {
        if (++windows > maxWindows) {
          return _merge(rects).where((f) => f.total >= minNeighbors).toList();
        }
        if (_evalStages(cascade, I, i, j, w, bw, bh, scale)) {
          rects.add(_Rect(j, i, bw, bh));
        }
      }
    }
    scale *= scaleFactor;
    bw = (scale * cascade[0]).toInt();
    bh = (scale * cascade[1]).toInt();
  }
  return _merge(rects).where((f) => f.total >= minNeighbors).toList();
}
