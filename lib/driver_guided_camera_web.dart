// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use
import 'dart:async';
import 'dart:html' as html;
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui_web' as ui_web;

import 'package:flutter/widgets.dart';
import 'package:image_picker/image_picker.dart';

import 'driver_capture_analysis.dart';
import 'driver_capture_crop.dart';
import 'driver_guided_camera_types.dart';
import 'driver_photo_upload.dart';

int _viewCounter = 0;

/// Abre la cámara del navegador. Devuelve null si no hay cámara, si el permiso
/// se niega o si el navegador no la ofrece: quien llama cae al selector.
Future<DriverCameraSession?> openDriverBrowserCamera({
  required bool front,
}) async {
  try {
    final devices = html.window.navigator.mediaDevices;
    if (devices == null) return null;
    final stream = await devices.getUserMedia(<String, dynamic>{
      'audio': false,
      'video': <String, dynamic>{
        'facingMode': front
            ? 'user'
            : <String, dynamic>{'ideal': 'environment'},
        'width': <String, dynamic>{'ideal': 1920},
        'height': <String, dynamic>{'ideal': 1080},
      },
    });
    final video = html.VideoElement()
      ..autoplay = true
      ..muted = true
      ..srcObject = stream
      ..setAttribute('playsinline', 'true')
      ..style.width = '100%'
      ..style.height = '100%'
      ..style.objectFit = 'cover'
      ..style.pointerEvents = 'none'
      // La vista previa de la cámara frontal se ve como espejo, como en un espejo.
      ..style.transform = front ? 'scaleX(-1)' : 'none';
    try {
      await video.play();
    } catch (_) {
      // Algunos navegadores reproducen solos al tener el flujo.
    }
    return _BrowserCameraSession(stream, video, front);
  } catch (_) {
    return null;
  }
}

class _BrowserCameraSession extends DriverCameraSession {
  _BrowserCameraSession(this._stream, this._video, this._front)
    : _viewType = 'express-driver-camera-${_viewCounter++}' {
    ui_web.platformViewRegistry.registerViewFactory(
      _viewType,
      (int _) => _video,
    );
  }

  final html.MediaStream _stream;
  final html.VideoElement _video;
  final bool _front;
  html.CanvasElement? _probe;
  bool? _torchOk;
  final String _viewType;
  bool _closed = false;

  @override
  Widget buildPreview() => HtmlElementView(viewType: _viewType);

  @override
  Future<XFile?> capture() => _grab(null);

  @override
  Future<XFile?> captureFramed({
    required Size stage,
    required Rect frame,
  }) async {
    // El recorte necesita el tamaño real del video: se espera igual que en
    // capture() y, si no se puede calcular, queda el fotograma completo.
    return _grab((video) => documentCropRect(
      video: video,
      stage: stage,
      frame: frame,
      mirrored: _front,
    ));
  }

  Future<XFile?> _grab(Rect? Function(Size video)? crop) async {
    if (_closed) return null;
    for (
      var i = 0;
      i < 20 && (_video.videoWidth == 0 || _video.videoHeight == 0);
      i++
    ) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    final width = _video.videoWidth;
    final height = _video.videoHeight;
    if (width == 0 || height == 0) return null;
    Rect? region;
    try {
      region = crop?.call(Size(width.toDouble(), height.toDouble()));
    } catch (_) {
      region = null;
    }
    // Sin recorte, el fotograma completo.
    final sx = region?.left ?? 0.0;
    final sy = region?.top ?? 0.0;
    final sw = region?.width ?? width.toDouble();
    final sh = region?.height ?? height.toDouble();
    // Misma reducción que el selector: lado máximo y calidad acotados.
    final scale = kDriverPhotoMaxSide / (sw > sh ? sw : sh);
    final factor = scale < 1 ? scale : 1.0;
    final canvas = html.CanvasElement(
      width: math.max(1, (sw * factor).round()),
      height: math.max(1, (sh * factor).round()),
    );
    canvas.context2D.drawImageScaledFromSource(
      _video,
      sx,
      sy,
      sw,
      sh,
      0,
      0,
      canvas.width!,
      canvas.height!,
    );
    final blob = await canvas.toBlob('image/jpeg', kDriverPhotoQuality / 100);
    final reader = html.FileReader()..readAsArrayBuffer(blob);
    await reader.onLoadEnd.first;
    final result = reader.result;
    final Uint8List bytes;
    if (result is Uint8List) {
      bytes = result;
    } else if (result is ByteBuffer) {
      bytes = result.asUint8List();
    } else {
      return null;
    }
    return XFile.fromData(bytes, name: 'foto.jpg', mimeType: 'image/jpeg');
  }

  /// Fotograma pequeño de la zona del marco (más un margen) para la ayuda en
  /// vivo. El marco del documento mide ~180 px de ancho en el fotograma y el de
  /// la cara ~170 px de alto.
  @override
  Future<CaptureSample?> sample({
    required Size stage,
    required Rect frame,
    required bool face,
  }) async {
    if (_closed) return null;
    final vw = _video.videoWidth.toDouble();
    final vh = _video.videoHeight.toDouble();
    if (vw == 0 || vh == 0 || stage.isEmpty || frame.isEmpty) return null;
    // La vista recorta el video para llenar la pantalla (cover).
    final cover = math.max(stage.width / vw, stage.height / vh);
    final ox = (stage.width - vw * cover) / 2;
    final oy = (stage.height - vh * cover) / 2;
    var left = (frame.left - ox) / cover;
    var right = (frame.right - ox) / cover;
    final top = (frame.top - oy) / cover;
    final bottom = (frame.bottom - oy) / cover;
    if (_front) {
      // La vista de la cámara frontal se muestra como espejo.
      final l = vw - right;
      right = vw - left;
      left = l;
    }
    final fw = right - left;
    final fh = bottom - top;
    final margin = face ? 0.3 : 0.35;
    final cl = math.max(0.0, left - fw * margin);
    final ct = math.max(0.0, top - fh * margin);
    final cr = math.min(vw, right + fw * margin);
    final cb = math.min(vh, bottom + fh * margin);
    if (cr - cl < 8 || cb - ct < 8) return null;
    final k = face ? 170 / fh : 180 / fw;
    final w = math.max(8, ((cr - cl) * k).round());
    final h = math.max(8, ((cb - ct) * k).round());
    var canvas = _probe;
    if (canvas == null || canvas.width != w || canvas.height != h) {
      canvas = _probe = html.CanvasElement(width: w, height: h);
    }
    final ctx = canvas.context2D;
    ctx.imageSmoothingQuality = 'high';
    ctx.drawImageScaledFromSource(_video, cl, ct, cr - cl, cb - ct, 0, 0, w, h);
    final data = ctx.getImageData(0, 0, w, h).data;
    final rgba = Uint8List.fromList(
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
    );
    return CaptureSample(
      rgba: rgba,
      width: w,
      height: h,
      region: Rect.fromLTRB(
        (left - cl) * k,
        (top - ct) * k,
        (right - cl) * k,
        (bottom - ct) * k,
      ),
    );
  }

  JSObject? get _track {
    final tracks = _stream.getVideoTracks();
    return tracks.isEmpty ? null : tracks.first as JSObject;
  }

  @override
  bool get torchSupported {
    final cached = _torchOk;
    if (cached != null) return cached;
    var ok = false;
    try {
      final track = _track;
      if (track != null && track.has('getCapabilities')) {
        final caps = track.callMethod<JSObject?>('getCapabilities'.toJS);
        ok = caps != null && caps.has('torch');
      }
    } catch (_) {
      ok = false;
    }
    return _torchOk = ok;
  }

  @override
  Future<bool> setTorch(bool on) async {
    if (_closed || !torchSupported) return false;
    try {
      final track = _track!;
      final advanced = <JSAny?>[
        <String, Object>{'torch': on}.jsify(),
      ].toJS;
      final constraints = JSObject()..['advanced'] = advanced;
      await track
          .callMethod<JSPromise<JSAny?>>('applyConstraints'.toJS, constraints)
          .toDart;
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  void dispose() {
    if (_closed) return;
    _closed = true;
    for (final track in _stream.getTracks()) {
      track.stop();
    }
    _video.srcObject = null;
  }
}
