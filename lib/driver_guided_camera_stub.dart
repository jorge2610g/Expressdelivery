import 'driver_guided_camera_types.dart';

/// Fuera de la web no hay cámara en vivo: quien llama cae al selector de fotos
/// del teléfono.
Future<DriverCameraSession?> openDriverBrowserCamera({
  required bool front,
}) async => null;
