import 'dart:async';
import 'dart:io' show File;
import 'dart:math' as math;

import 'package:camera/camera.dart';
import 'package:flutter/widgets.dart';

import 'driver_capture_analysis.dart';
import 'driver_capture_crop.dart';
import 'driver_guided_camera_crop.dart';
import 'driver_guided_camera_sampling.dart';
import 'driver_guided_camera_types.dart';

/// Cámara en vivo del teléfono para la captura guiada (misma pantalla con marco
/// que la web). Si no hay cámara o no se da el permiso, devuelve null y la
/// captura guiada usa la cámara del sistema como antes.
Future<DriverCameraSession?> openDriverBrowserCamera({
  required bool front,
}) async {
  CameraController? controller;
  try {
    final cameras = await availableCameras();
    if (cameras.isEmpty) return null;
    final wanted = front ? CameraLensDirection.front : CameraLensDirection.back;
    final description = cameras.firstWhere(
      (c) => c.lensDirection == wanted,
      orElse: () => cameras.first,
    );
    controller = CameraController(
      description,
      ResolutionPreset.veryHigh,
      enableAudio: false,
      imageFormatGroup: ImageFormatGroup.yuv420,
    );
    await controller.initialize();
    final session = _NativeCameraSession(controller, description, front);
    await session._startStream();
    return session;
  } catch (_) {
    try {
      await controller?.dispose();
    } catch (_) {}
    return null;
  }
}

class _NativeCameraSession extends DriverCameraSession {
  _NativeCameraSession(this._controller, this._description, this._front);

  final CameraController _controller;
  final CameraDescription _description;
  final bool _front;
  CameraImage? _latest;
  bool _closed = false;
  bool _streaming = false;

  Future<void> _startStream() async {
    try {
      await _controller.startImageStream((image) => _latest = image);
      _streaming = true;
    } catch (_) {
      // Sin fotogramas la ayuda en vivo no analiza, pero la foto se puede sacar.
      _streaming = false;
    }
  }

  @override
  Widget buildPreview() {
    final size = _controller.value.previewSize;
    if (size == null) return const SizedBox.shrink();
    // El sensor entrega la imagen acostada: de pie, ancho y alto se intercambian.
    final child = SizedBox(
      width: size.height,
      height: size.width,
      child: CameraPreview(_controller),
    );
    return ClipRect(
      child: FittedBox(fit: BoxFit.cover, child: child),
    );
  }

  @override
  Future<XFile?> capture() async {
    if (_closed || !_controller.value.isInitialized) return null;
    try {
      if (_streaming) {
        await _controller.stopImageStream();
        _streaming = false;
      }
      final file = await _controller.takePicture();
      return XFile(file.path);
    } catch (_) {
      return null;
    } finally {
      if (!_closed) await _startStream();
    }
  }

  @override
  Future<XFile?> captureFramed({
    required Size stage,
    required Rect frame,
  }) async {
    final photo = await capture();
    if (photo == null) return null;
    try {
      final preview = _controller.value.previewSize;
      if (preview == null) return photo;
      // La foto sale con la misma proporción que la vista previa. El cálculo del
      // recorte usa la vista previa enderezada y se pasa a fracciones de la foto.
      final previewUpright = Size(preview.height, preview.width);
      final region = documentCropRect(
        video: previewUpright,
        stage: stage,
        frame: frame,
        mirrored: _front,
      );
      if (region == null) return photo;
      final normalized = Rect.fromLTRB(
        region.left / previewUpright.width,
        region.top / previewUpright.height,
        region.right / previewUpright.width,
        region.bottom / previewUpright.height,
      );
      final out =
          '${File(photo.path).parent.path}/doc-${DateTime.now().microsecondsSinceEpoch}.jpg';
      final ok = await cropJpegToNormalized(photo.path, out, normalized);
      return ok ? XFile(out) : photo;
    } catch (_) {
      return photo;
    }
  }

  @override
  Future<CaptureSample?> sample({
    required Size stage,
    required Rect frame,
    required bool face,
  }) async {
    final image = _latest;
    if (_closed || image == null || image.planes.isEmpty) return null;
    final rotation = _description.sensorOrientation % 360;
    final upright = uprightSize(image.width, image.height, rotation);
    final window = samplingWindow(
      upright: upright,
      stage: stage,
      frame: frame,
      mirrored: _front,
      face: face,
    );
    if (window == null) return null;
    final w = math.max(8, (window.crop.width * window.scale).round());
    final h = math.max(8, (window.crop.height * window.scale).round());
    final plane = image.planes.first;
    final rgba = grayRgbaFromYPlane(
      y: plane.bytes,
      srcWidth: image.width,
      srcHeight: image.height,
      rowStride: plane.bytesPerRow,
      rotation: rotation,
      crop: window.crop,
      outWidth: w,
      outHeight: h,
    );
    if (rgba == null) return null;
    return CaptureSample(rgba: rgba, width: w, height: h, region: window.region);
  }

  @override
  bool get torchSupported =>
      !_front && _description.lensDirection == CameraLensDirection.back;

  @override
  Future<bool> setTorch(bool on) async {
    if (_closed || !torchSupported) return false;
    try {
      await _controller.setFlashMode(on ? FlashMode.torch : FlashMode.off);
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  void dispose() {
    if (_closed) return;
    _closed = true;
    _latest = null;
    unawaited(() async {
      try {
        if (_streaming) await _controller.stopImageStream();
      } catch (_) {}
      try {
        await _controller.dispose();
      } catch (_) {}
    }());
  }
}
