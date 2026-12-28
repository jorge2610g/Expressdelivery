import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'driver_service_sheets.dart';
import 'services/express_service.dart';
import 'in_app_camera.dart';

/// Las dos fotos de un envío o de un pedido: al recoger y al entregar.
enum ShipmentPhotoStage { pickup, delivery }

/// Fotos en cualquier envío (de empresa, pedido en la app o repartidor que pide un
/// restaurante); no en viajes ni fletes.
bool shipmentNeedsPhotos(Object? ride) =>
    ride is Map && ride['service_mode'] == 'parcel';

/// Motivos cuando no se puede tomar la foto; los ve quien tiene derecho a ver esa etapa.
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
/// [review] muestra la foto antes de enviarla: `true` la usa, `false` toma otra y `null`
/// no avanza.
Future<ShipmentPhotoResult> captureShipmentPhoto<T>({
  required Future<T?> Function() take,
  required Future<bool?> Function(T photo) review,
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

  Future<T?> shoot() async {
    try {
      return await take();
    } catch (_) {
      return null;
    }
  }

  T? photo;
  var accepted = false; // Al reintentar el envío no se vuelve a revisar.
  while (true) {
    photo ??= await shoot();
    final taken = photo;
    if (taken == null) {
      final reason = await noPhoto();
      if (reason == null) return (proceed: false, sendLater: null);
      if (reason.isEmpty) continue;
      await record(reason);
      return (proceed: true, sendLater: null);
    }
    if (!accepted) {
      final use = await review(taken);
      if (use == null) return (proceed: false, sendLater: null);
      if (!use) {
        // Si cancela la cámara, se queda la foto anterior.
        photo = await shoot() ?? taken;
        continue;
      }
      accepted = true;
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
        ExpressService service, String tripId, ShipmentPhotoStage stage) =>
    _captureDriverPhoto(
      context,
      stage,
      order: false,
      save: (bytes) => service.saveShipmentPhoto(tripId, stage.name, bytes),
      skip: (reason) => service.skipShipmentPhoto(tripId, stage.name, reason),
    );

/// Las mismas fotos en un pedido de restaurante o súper.
Future<ShipmentPhotoResult> captureDriverOrderPhoto(BuildContext context,
        ExpressService service, String deliveryId, ShipmentPhotoStage stage) =>
    _captureDriverPhoto(
      context,
      stage,
      order: true,
      save: (bytes) => service.saveOrderPhoto(deliveryId, stage.name, bytes),
      skip: (reason) => service.skipOrderPhoto(deliveryId, stage.name, reason),
    );

Future<ShipmentPhotoResult> _captureDriverPhoto(
  BuildContext context,
  ShipmentPhotoStage stage, {
  required bool order,
  required Future<void> Function(Uint8List bytes) save,
  required Future<void> Function(String reason) skip,
}) {
  final pickup = stage == ShipmentPhotoStage.pickup;
  return captureShipmentPhoto<XFile>(
    // Solo cámara: no se puede elegir una foto de la galería.
    take: () async => context.mounted
        ? takeInAppPhoto(
            context,
            title: pickup ? 'Foto de recogida' : 'Foto de entrega',
            hint: 'Que se vea el ${order ? 'pedido' : 'paquete'} completo',
            review: false, // La revisión es la de abajo.
          )
        : null,
    review: (photo) async {
      Uint8List? bytes;
      try {
        bytes = await photo.readAsBytes();
      } catch (_) {} // Sin vista previa igual puede usarla o tomar otra.
      if (!context.mounted) return null;
      return showDriverPhotoReview(
        context,
        title: pickup ? 'Revisa la foto de recogida' : 'Revisa la foto de entrega',
        message: 'Comprueba que se vea bien el ${order ? 'pedido' : 'paquete'}.',
        photo: bytes,
      );
    },
    save: (photo) async =>
        save(await photo.readAsBytes()).timeout(const Duration(seconds: 40)),
    skip: (reason) => skip(reason).timeout(const Duration(seconds: 15)),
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
