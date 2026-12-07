import 'package:flutter/widgets.dart';
import 'package:image_picker/image_picker.dart';

import 'driver_capture_analysis.dart';

/// Cámara abierta para la captura guiada.
abstract class DriverCameraSession {
  /// Vista en vivo de la cámara.
  Widget buildPreview();

  /// Saca la foto ya reducida (lado máximo y calidad acotados).
  Future<XFile?> capture();

  /// Foto de un documento: solo la zona que quedó dentro del [frame] (en
  /// coordenadas de [stage]) más un margen pequeño. Si no se puede calcular
  /// con confianza, devuelve el fotograma completo como [capture].
  Future<XFile?> captureFramed({
    required Size stage,
    required Rect frame,
  }) => capture();

  /// Fotograma pequeño de la zona del marco para la ayuda en vivo. [stage] es
  /// el tamaño de la vista y [frame] el marco, ambos en pantalla. Nulo si no se
  /// puede leer. No sale del teléfono.
  Future<CaptureSample?> sample({
    required Size stage,
    required Rect frame,
    required bool face,
  }) async => null;

  /// La cámara tiene linterna que el navegador deja encender.
  bool get torchSupported => false;

  /// Enciende o apaga la linterna. Devuelve si quedó como se pidió.
  Future<bool> setTorch(bool on) async => false;

  /// Apaga la cámara.
  void dispose();
}

/// Abre la cámara; devuelve null si no hay cámara o no se puede usar.
typedef DriverCameraOpener =
    Future<DriverCameraSession?> Function({required bool front});
