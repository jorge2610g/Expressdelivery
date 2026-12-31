import 'parcel_wording.dart';

/// Presentation-only logic for the passenger service selector.
/// The real vehicle category and fare quote remain unchanged for parcels.
List<Map<String, dynamic>> expressPassengerServiceCards(
  List<Map<String, dynamic>> taxiServices, {
  required bool parcelAvailable,
}) {
  final cards = taxiServices
      .where((service) {
        final key = service['service_key']?.toString();
        return key != 'parcel' && key != 'delivery';
      })
      .map((service) => Map<String, dynamic>.from(service))
      .toList();
  if (parcelAvailable) {
    cards.add({
      'service_key': 'parcel',
      'name': parcelNounsCap(),
      'vehicle_type': 'parcel',
      'enabled': true,
      'passenger_visible': true,
    });
  }
  return cards;
}

/// La zona ofrece Envíos según `services` del contexto de la zona. Es la única
/// lectura de este dato: la usan la pantalla y `createRideRequest`.
bool passengerParcelAvailable(Object? services) =>
    services is List &&
    services.whereType<Map>().any((service) =>
        service['service_key']?.toString() == 'parcel' &&
        service['enabled'] == true &&
        service['passenger_visible'] == true);

/// Comprobación previa a publicar la solicitud. Un envío lleva la categoría del
/// vehículo (p. ej. moto), pero no depende de que ese viaje exista en la zona.
bool passengerZoneAllowsPublishing({
  required bool parcel,
  required Object? services,
  required String category,
}) {
  if (parcel) return passengerParcelAvailable(services);
  return services is List &&
      services.whereType<Map>().any((service) =>
          service['service_key']?.toString() == category &&
          service['enabled'] != false &&
          service['passenger_visible'] != false);
}

/// La zona atiende lo que se pide. Los envíos no dependen de los viajes: una
/// ciudad puede tener solo Envíos y [rideServices] llega vacío. Con [category]
/// se exige además que ese servicio de viaje siga disponible.
bool passengerZoneTakesRequest({
  required bool parcel,
  required bool parcelAvailable,
  required List<Map<String, dynamic>> rideServices,
  String? category,
}) {
  if (parcel) return parcelAvailable;
  if (category == null) return rideServices.isNotEmpty;
  return rideServices.any((service) =>
      service['service_key']?.toString() == category &&
      service['coming_soon'] != true);
}

String expressSelectedPassengerServiceKey(String serviceType, String category) =>
    serviceType == 'delivery' ? 'parcel' : category;

/// Envíos: el remitente sale ya escrito con los datos de la cuenta que pide, sin
/// quedar fijo. `null` = no se toca nada: si la persona ya usó cualquiera de los
/// dos campos, no se mezcla su contacto con el de la cuenta. Un dato que falta
/// queda vacío.
({String name, String phone})? parcelSenderPrefill({
  required Map<String, dynamic>? account,
  required bool nameTouched,
  required bool phoneTouched,
}) {
  if (account == null || nameTouched || phoneTouched) return null;
  return (
    name: account['full_name']?.toString().trim() ?? '',
    phone: account['phone']?.toString().trim() ?? '',
  );
}

/// Etiqueta de demanda autorizada por el propietario: "Demanda x1", "Demanda x1.5",
/// "Demanda x2", "Demanda x2.5", "Demanda x3". La palabra es fija; cambia el
/// multiplicador. Punto decimal y sin ".0" en enteros. Normal = 1; nunca vacía.
String expressDemandMultiplierBadge(num? rawMultiplier) {
  final multiplier = rawMultiplier?.toDouble();
  if (multiplier == null || !multiplier.isFinite || multiplier <= 0 ||
      (multiplier - 1).abs() < 0.005) {
    return 'Demanda x1';
  }
  final rounded = multiplier.toStringAsFixed(2)
      .replaceFirst(RegExp(r'\.?0+$'), '');
  return 'Demanda x$rounded';
}


/// Presentation-only parcel services. Each renders through the EXACT same
/// _RideServiceSlots and _RideServiceSlotButton as Taxi. Authorizing a driver
/// for these categories remains strictly a backend responsibility.
/// Vehículos de Envíos activos en la ciudad (`parcel_vehicles` del contexto).
/// Sin ese dato (servidor anterior) se muestran todos; si llega vacío, solo Moto.
List<Map<String, dynamic>> expressParcelCardsFor(Object? active) {
  if (active is! List) return expressParcelVehicleCards;
  final keys = active.map((e) => e.toString()).toSet();
  final cards = [
    for (final card in expressParcelVehicleCards)
      if (keys.contains(card['service_key'])) card,
  ];
  return cards.isEmpty ? [expressParcelVehicleCards.first] : cards;
}

const List<Map<String, dynamic>> expressParcelVehicleCards = [
  {
    'service_key': 'moto',
    'name': 'Moto',
    'vehicle_type': 'motorcycle',
    'enabled': true,
    'passenger_visible': true,
  },
  {
    'service_key': 'auto',
    'name': 'Auto',
    'vehicle_type': 'car',
    'enabled': true,
    'passenger_visible': true,
  },
  {
    'service_key': 'carga',
    'name': 'Carga',
    'vehicle_type': 'cargo',
    'enabled': true,
    'passenger_visible': true,
  },
];
