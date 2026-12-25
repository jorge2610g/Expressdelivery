import 'merchant_courier_cash.dart';
import 'package:flutter/material.dart';

import 'private_voice_call.dart';
import 'driver_service_sheets.dart';
import 'services/express_service.dart';
import 'trip_whatsapp.dart';
import 'voice_call_error_message.dart';

/// Las tres formas de contactar a la otra persona de un viaje o envío.
enum TripContactOption { internet, phone, whatsapp }

/// Interruptores resueltos (entorno + país + zona) que llegan en
/// `app_runtime_config().settings`. Cada opción se apaga por separado.
class TripContactSwitches {
  const TripContactSwitches({
    required this.internet,
    required this.phone,
    required this.whatsapp,
  });

  final bool internet;
  final bool phone;
  final bool whatsapp;

  /// Mientras la configuración no ha llegado se mantiene lo que la app ya
  /// ofrecía: llamada normal y WhatsApp, sin llamada por internet.
  static const TripContactSwitches beforeLoad =
      TripContactSwitches(internet: false, phone: true, whatsapp: true);

  factory TripContactSwitches.fromSettings(Map<dynamic, dynamic>? settings) {
    if (settings == null || settings.isEmpty) return beforeLoad;
    return TripContactSwitches(
      internet: settings['zego_calls_enabled'] == true,
      phone: settings['call_normal_enabled'] == true,
      whatsapp: settings['call_whatsapp_enabled'] == true,
    );
  }
}

/// Interruptores de contacto resueltos ahora para la cuenta en sesión.
Future<TripContactSwitches> freshTripContactSwitches(
  ExpressService service,
  TripContactSwitches fallback, {
  Duration timeout = const Duration(seconds: 4),
  Future<Map<String, dynamic>> Function()? loadConfig,
}) async {
  // Con mala señal no se espera minutos: pasado el límite se usa lo que ya
  // se tenía y la llamada sigue.
  try {
    final config = await (loadConfig?.call() ??
            service.runtimeConfig(forceRefresh: true))
        .timeout(timeout);
    final settings = config['settings'];
    if (settings is Map && settings.isNotEmpty) {
      return TripContactSwitches.fromSettings(settings);
    }
  } catch (_) {}
  return fallback;
}

/// Pedido de restaurante: lo pidió un local desde el portal web, así que nadie
/// contesta una llamada por internet. `merchant_courier` llega en la fila
/// completa de `ride_requests` que devuelve `my_current_country_trips_v2`.
bool tripIsRestaurantOrder(Map<String, dynamic> trip) {
  final ride = trip['ride_requests'];
  return ride is Map && ride['merchant_courier'] == true;
}

const Set<String> _contactStatuses = parcelContactStatuses;

/// Opciones que se pueden mostrar ahora. WhatsApp de taxi solo mientras el
/// conductor llega; en envíos, durante todo el trayecto.
List<TripContactOption> tripContactOptions({
  required TripContactSwitches switches,
  required String? status,
  required bool isParcel,
  bool toRecipient = false,
  bool isRestaurant = false,
}) {
  if (!_contactStatuses.contains(status)) return const [];
  return [
    // Restaurante: solo llamada normal y WhatsApp (el local usa la web).
    if (switches.internet && !toRecipient && !isRestaurant)
      TripContactOption.internet,
    if (switches.phone) TripContactOption.phone,
    if (switches.whatsapp &&
        (isParcel || tripWhatsAppStatuses.contains(status)))
      TripContactOption.whatsapp,
  ];
}

/// El botón «Llamar» solo existe si queda alguna opción encendida.
bool tripContactButtonVisible({
  required TripContactSwitches switches,
  required String? status,
  required bool isParcel,
  bool isRestaurant = false,
}) =>
    tripContactOptions(
            switches: switches,
            status: status,
            isParcel: isParcel,
            isRestaurant: isRestaurant)
        .isNotEmpty;

IconData _contactIcon(TripContactOption option) => switch (option) {
      TripContactOption.internet => Icons.wifi_calling_3_rounded,
      TripContactOption.phone => Icons.phone_rounded,
      TripContactOption.whatsapp => Icons.chat_rounded,
    };

String _contactTitle(TripContactOption option) => switch (option) {
      TripContactOption.internet => 'Llamada gratis por internet',
      TripContactOption.phone => 'Llamada normal',
      TripContactOption.whatsapp => 'Mensaje por WhatsApp',
    };

String _contactSubtitle(TripContactOption option) => switch (option) {
      TripContactOption.internet => 'Dentro de Express, sin costo',
      TripContactOption.phone => 'Con el teléfono de tu equipo',
      TripContactOption.whatsapp => 'Abre WhatsApp con el mensaje listo',
    };

Future<TripContactOption?> _showContactSheet(
  BuildContext context,
  List<TripContactOption> options, {
  required bool asDriver,
}) {
  if (asDriver) {
    return showDriverOptions<TripContactOption>(
      context,
      title: 'Llamar',
      options: [
        for (final option in options)
          DriverSheetOption(
            option,
            key: ValueKey('trip-contact-${option.name}'),
            icon: _contactIcon(option),
            title: _contactTitle(option),
            subtitle: _contactSubtitle(option),
            color: option == TripContactOption.whatsapp
                ? const Color(0xFF1FA855)
                : null,
          ),
      ],
    );
  }
  return showModalBottomSheet<TripContactOption>(
    context: context,
    showDragHandle: true,
    builder: (sheetContext) => SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Llamar',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(height: 10),
            for (final option in options)
              ListTile(
                key: ValueKey('trip-contact-${option.name}'),
                leading: Icon(
                  _contactIcon(option),
                  color: option == TripContactOption.whatsapp
                      ? const Color(0xFF1FA855)
                      : null,
                ),
                title: Text(_contactTitle(option)),
                subtitle: Text(_contactSubtitle(option)),
                onTap: () => Navigator.pop(sheetContext, option),
              ),
          ],
        ),
      ),
    ),
  );
}

Future<bool?> _askRecipient(BuildContext context, String senderName,
        String recipientName) =>
    showDriverOptions<bool>(
      context,
      title: '¿A quién quieres contactar?',
      options: [
        DriverSheetOption(
          false,
          icon: Icons.person_rounded,
          title: 'Al remitente',
          subtitle: senderName,
        ),
        DriverSheetOption(
          true,
          icon: Icons.inventory_2_rounded,
          title: 'Al destinatario',
          subtitle: recipientName,
        ),
      ],
    );

/// Botón «Llamar»: abre la ventana con las opciones encendidas. Con una sola
/// opción la ejecuta directo, sin ventana.
Future<void> openTripContact({
  required BuildContext context,
  required ExpressService service,
  required Map<String, dynamic> trip,
  required bool asDriver,
  required TripContactSwitches switches,
}) async {
  final status = trip['status']?.toString();
  final isParcel = tripIsParcelForContact(trip);
  final ride = trip['ride_requests'];
  final contacts =
      ride is Map ? Map<String, dynamic>.from(ride) : const <String, dynamic>{};
  final recipientPhone =
      contacts['parcel_recipient_phone']?.toString().trim() ?? '';

  var toRecipient = false;
  if (asDriver && isParcel && recipientPhone.isNotEmpty) {
    final wantsRecipient = await _askRecipient(
      context,
      contacts['parcel_sender_name']?.toString().trim() ?? '',
      contacts['parcel_recipient_name']?.toString().trim() ?? '',
    );
    if (wantsRecipient == null || !context.mounted) return;
    toRecipient = wantsRecipient;
  }

  // La configuración guardada en el teléfono no es por cuenta: tras cambiar
  // de cuenta puede traer los interruptores de la anterior. Al tocar «Llamar»
  // se pide la resuelta para esta cuenta; si falla, se usa la que ya había.
  switches = await freshTripContactSwitches(service, switches);
  if (!context.mounted) return;

  final options = tripContactOptions(
    switches: switches,
    status: status,
    isParcel: isParcel,
    toRecipient: toRecipient,
    isRestaurant: tripIsRestaurantOrder(trip),
  );
  if (options.isEmpty) return;
  final choice =
      options.length == 1 ? options.first : await _showContactSheet(context, options, asDriver: asDriver);
  if (choice == null || !context.mounted) return;

  final voice = ExpressPrivateVoiceCall.instance;
  // Envío de empresa: quien entrega es el contacto del punto de recogida, no la cuenta que
  // lo pidió desde el portal.
  final senderPhone = asDriver &&
          !toRecipient &&
          merchantShipment(contacts) != null
      ? contacts['parcel_sender_phone']?.toString().trim() ?? ''
      : '';

  switch (choice) {
    case TripContactOption.internet:
      await voice.startTripCall(
        context: context,
        service: service,
        trip: trip,
        askMethod: false,
        allowPhoneFallback: switches.phone,
      );
    case TripContactOption.phone:
      if (senderPhone.isNotEmpty) {
        await voice.dialExternalNumber(context, senderPhone);
      } else if (toRecipient) {
        await voice.dialExternalNumber(context, recipientPhone);
      } else {
        await voice.callCounterpartByPhone(context: context, trip: trip);
      }
    case TripContactOption.whatsapp:
      await openTripWhatsApp(
        context,
        trip,
        asDriver: asDriver,
        phoneOverride: senderPhone.isNotEmpty
            ? senderPhone
            : toRecipient ? recipientPhone : null,
        toRecipient: toRecipient,
      );
  }
}

/// El cliente llama al repartidor solo cuando ya tiene su pedido y va hacia él;
/// antes, solo chat. Vale para el estado del delivery (`picked_up`,
/// `in_transit`) y el del pedido (`picked_up`, `delivering`). El repartidor
/// llama siempre, y los viajes y envíos (`trips`) no usan esta regla.
bool customerCanCallCourier(String? status) =>
    const {'picked_up', 'in_transit', 'delivering'}.contains(status);

/// Botón «Llamar» de un pedido de restaurante / envío activo (cliente <-> repartidor):
/// mismas opciones y mismos interruptores que el taxi (internet y llamada normal;
/// sin WhatsApp). Sirve para ambos sentidos: [asDriver] solo indica quién llama.
Future<void> openDeliveryContact({
  required BuildContext context,
  required ExpressService service,
  required String deliveryId,
  required String customerId,
  required String courierId,
  TripContactSwitches switches = TripContactSwitches.beforeLoad,
  bool asDriver = false,
  Future<String?> Function()? loadStatus,
}) async {
  if (deliveryId.isEmpty || customerId.isEmpty || courierId.isEmpty) return;
  // La pantalla puede haber quedado vieja: si quien llama es el cliente se mira
  // el estado de ahora. Sin respuesta, decide el servidor.
  if (service.userId == customerId) {
    String? status;
    try {
      status = await (loadStatus?.call() ?? service.deliveryStatus(deliveryId))
          .timeout(const Duration(seconds: 4));
    } catch (_) {}
    if (!context.mounted) return;
    if (status != null && !customerCanCallCourier(status)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text(customerCallTooEarlyMessage)),
      );
      return;
    }
  }
  final target = deliveryCallTarget(
    deliveryId: deliveryId,
    customerId: customerId,
    courierId: courierId,
  );
  switches = await freshTripContactSwitches(service, switches);
  if (!context.mounted) return;
  final options = <TripContactOption>[
    if (switches.internet) TripContactOption.internet,
    if (switches.phone) TripContactOption.phone,
  ];
  if (options.isEmpty) return;
  final choice =
      options.length == 1 ? options.first : await _showContactSheet(context, options, asDriver: asDriver);
  if (choice == null || !context.mounted) return;
  final voice = ExpressPrivateVoiceCall.instance;
  if (choice == TripContactOption.internet) {
    await voice.startTripCall(
      context: context,
      service: service,
      trip: target,
      askMethod: false,
      allowPhoneFallback: switches.phone,
    );
  } else {
    await voice.callCounterpartByPhone(context: context, trip: target);
  }
}
