import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'driver_guided_capture.dart';
import 'driver_photo_upload.dart';

export 'driver_guided_capture.dart' show DriverCaptureKind;

/// Toma una foto sin salir de Express. Abrir la cámara del teléfono es pasar a
/// otra aplicación: con poca memoria Android cierra Express (o el navegador) y
/// al guardar la foto ya no hay a dónde volver (propietario, 2026-12-28). La del
/// teléfono queda solo como respaldo, si la cámara no abre o se niega el permiso.
///
/// [hint] es el consejo sobre la imagen. Con [review] en false devuelve la foto
/// sin preguntar (quien llama ya tiene su propia revisión).
Future<XFile?> takeInAppPhoto(
  BuildContext context, {
  required String title,
  required String hint,
  DriverCaptureKind kind = DriverCaptureKind.object,
  bool review = true,
}) =>
    showDriverGuidedCapture(
      context,
      kind: kind,
      title: title,
      subject: hint,
      showPrep: false,
      review: review,
      pickFallback: (source) => pickDriverPhoto(
        ImagePicker(),
        source: source,
        frontCamera: kind == DriverCaptureKind.face,
      ),
    );
