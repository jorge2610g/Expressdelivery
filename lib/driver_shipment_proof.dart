import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'driver_service_sheets.dart';
import 'services/express_service.dart';

/// Las dos fotos de un envío de empresa: al recoger y al entregar.
enum ShipmentPhotoStage { pickup, delivery }

/// Fotos en cualquier envío (de empresa o pedido en la app); no en viajes, fletes ni en las
/// solicitudes de repartidor de un restaurante.
bool shipmentNeedsPhotos(Object? ride) =>
    ride is Map &&
    ride['service_mode'] == 'parcel' &&
    (ride['merchant_shipment'] != null ||
        (ride['merchant_courier'] != true &&
            ride['merchant_service_type'] == null));

/// Motivos cuando no se puede tomar la foto; los ve la empresa.
const shipmentPhotoSkipReasons = [
  'La cámara no funciona',
  'No me dejan tomar la foto',
  'No hay señal',
  'Otro motivo',
];

/// [proceed]: se puede avanzar. [sendLater]: la foto quedó sin enviar y se puede reintentar.
typedef ShipmentPhotoResult = ({
  bool proceed,
  Future<void> Function()? sendLater,
});

/// La foto es necesaria para avanzar, pero nunca deja trabado el envío: si no se puede tomar,
/// se elige un motivo; si no se puede enviar, se reintenta con la misma foto o se sigue.
/// [noPhoto] devuelve el motivo, `''` para volver a la cámara o `null` para no avanzar.
Future<ShipmentPhotoResult> captureShipmentPhoto<T>({
  required Future<T?> Function() take,
  required Future<void> Function(T photo) save,
  required Future<void> Function(String reason) skip,
  required Future<String?> Function() noPhoto,
  required Future<bool> Function() retryUpload,
}) async {
  Future<void> record(String reason) async {
    try {
      await skip(reason);
    } catch (_) {} // Sin red el motivo se pierde, el envío no.
  }

  T? photo;
  while (true) {
    if (photo == null) {
      try {
        photo = await take();
      } catch (_) {}
    }
    final taken = photo;
    if (taken == null) {
      final reason = await noPhoto();
      if (reason == null) return (proceed: false, sendLater: null);
      if (reason.isEmpty) continue;
      await record(reason);
      return (proceed: true, sendLater: null);
    }
    try {
      await save(taken);
      return (proceed: true, sendLater: null);
    } catch (_) {
      if (await retryUpload()) continue;
      await record('No hay señal');
      return (proceed: true, sendLater: () => save(taken));
    }
  }
}

/// Reintentos de la foto de entrega después de terminar (el servidor la admite 30 minutos).
Future<void> retryShipmentPhoto(
  Future<void> Function() send, {
  List<Duration> waits = const [
    Duration(seconds: 10),
    Duration(minutes: 1),
    Duration(minutes: 5),
  ],
}) async {
  for (final wait in waits) {
    await Future<void>.delayed(wait);
    try {
      await send();
      return;
    } catch (_) {}
  }
}

Future<ShipmentPhotoResult> captureDriverShipmentPhoto(BuildContext context,
    ExpressService service, String tripId, ShipmentPhotoStage stage) {
  final pickup = stage == ShipmentPhotoStage.pickup;
  return captureShipmentPhoto<XFile>(
    // Solo cámara: no se puede elegir una foto de la galería.
    take: () => ImagePicker().pickImage(
      source: ImageSource.camera,
      preferredCameraDevice: CameraDevice.rear,
      imageQuality: 70,
      maxWidth: 1600,
    ),
    save: (photo) async => service
        .saveShipmentPhoto(tripId, stage.name, await photo.readAsBytes())
        .timeout(const Duration(seconds: 40)),
    skip: (reason) => service
        .skipShipmentPhoto(tripId, stage.name, reason)
        .timeout(const Duration(seconds: 15)),
    noPhoto: () async {
      if (!context.mounted) return null;
      final retake = await showDriverOptions<bool>(
        context,
        title: pickup ? 'Falta la foto de recogida' : 'Falta la foto de entrega',
        options: const [
          DriverSheetOption(true,
              icon: Icons.photo_camera_rounded, title: 'Tomar la foto'),
          DriverSheetOption(false,
              icon: Icons.no_photography_rounded,
              title: 'No puedo tomar la foto'),
        ],
      );
      if (retake == null) return null;
      if (retake || !context.mounted) return '';
      return showDriverOptions<String>(
        context,
        title: '¿Por qué no puedes tomarla?',
        options: [
          for (final reason in shipmentPhotoSkipReasons)
            DriverSheetOption(reason,
                icon: Icons.chevron_right_rounded, title: reason),
        ],
      );
    },
    retryUpload: () async =>
        context.mounted &&
        await showDriverConfirm(
          context,
          dismissible: false,
          icon: Icons.cloud_off_rounded,
          title: 'No se pudo enviar la foto',
          message: pickup
              ? 'Revisa tu señal. La foto sigue guardada para reintentar.'
              : 'Revisa tu señal. Si sigues, se volverá a enviar sola.',
          okLabel: 'Reintentar',
          noLabel: 'Seguir sin esperar',
        ),
  );
}
