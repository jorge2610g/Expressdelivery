import 'package:flutter/widgets.dart';
import 'package:image_picker/image_picker.dart';

/// Cámara abierta para la captura guiada.
abstract class DriverCameraSession {
  /// Vista en vivo de la cámara.
  Widget buildPreview();

  /// Saca la foto ya reducida (lado máximo y calidad acotados).
  Future<XFile?> capture();

  /// Apaga la cámara.
  void dispose();
}

/// Abre la cámara; devuelve null si no hay cámara o no se puede usar.
typedef DriverCameraOpener =
    Future<DriverCameraSession?> Function({required bool front});
