import 'dart:math' as math;
import 'dart:ui';

/// Zona del fotograma de la cámara que quedó dentro del marco guía, más un
/// margen pequeño, en píxeles reales del video. Nula si el cálculo no es
/// confiable (el marco se sale del video o queda muy pequeño): quien llama
/// guarda entonces el fotograma completo.
///
/// [video] es el tamaño real del video, [stage] el de la vista en pantalla y
/// [frame] el marco en coordenadas de la vista. La vista llena la pantalla
/// recortando el video (cover). [mirrored] es la cámara frontal, que se ve
/// como espejo. [margin] es la fracción del marco que se añade por lado.
Rect? documentCropRect({
  required Size video,
  required Size stage,
  required Rect frame,
  bool mirrored = false,
  double margin = 0.05,
  double minFraction = 0.3,
}) {
  final vw = video.width;
  final vh = video.height;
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
  // El marco debe caer (casi) por completo dentro del video.
  final tolX = fw * 0.02;
  final tolY = fh * 0.02;
  if (left < -tolX || top < -tolY || right > vw + tolX || bottom > vh + tolY) {
    return null;
  }
  final cl = math.max(0.0, left - fw * margin);
  final ct = math.max(0.0, top - fh * margin);
  final cr = math.min(vw, right + fw * margin);
  final cb = math.min(vh, bottom + fh * margin);
  // Lo que se ve en pantalla, en píxeles del video.
  final visibleW = math.min(vw, stage.width / cover);
  final visibleH = math.min(vh, stage.height / cover);
  if (cr - cl < visibleW * minFraction || cb - ct < visibleH * minFraction) {
    return null;
  }
  if (cr - cl < 64 || cb - ct < 64) return null;
  return Rect.fromLTRB(cl, ct, cr, cb);
}
