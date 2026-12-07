// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use
import 'dart:async';
import 'dart:html' as html;
import 'dart:typed_data';
import 'dart:ui_web' as ui_web;

import 'package:flutter/widgets.dart';
import 'package:image_picker/image_picker.dart';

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
    return _BrowserCameraSession(stream, video);
  } catch (_) {
    return null;
  }
}

class _BrowserCameraSession implements DriverCameraSession {
  _BrowserCameraSession(this._stream, this._video)
    : _viewType = 'express-driver-camera-${_viewCounter++}' {
    ui_web.platformViewRegistry.registerViewFactory(
      _viewType,
      (int _) => _video,
    );
  }

  final html.MediaStream _stream;
  final html.VideoElement _video;
  final String _viewType;
  bool _closed = false;

  @override
  Widget buildPreview() => HtmlElementView(viewType: _viewType);

  @override
  Future<XFile?> capture() async {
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
    // Misma reducción que el selector: lado máximo y calidad acotados.
    final scale = kDriverPhotoMaxSide / (width > height ? width : height);
    final factor = scale < 1 ? scale : 1.0;
    final canvas = html.CanvasElement(
      width: (width * factor).round(),
      height: (height * factor).round(),
    );
    canvas.context2D.drawImageScaled(
      _video,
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
