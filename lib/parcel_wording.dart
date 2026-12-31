/// Cómo le dice el PASAJERO a un envío según el país: en Panamá «mandado», en el
/// resto «envío». Solo cambia textos; las claves ('delivery', 'parcel') no.
///
/// Para algo de un viaje concreto manda su moneda (USD = Panamá, la única ciudad
/// en dólares; CLP y BOB = no); sin moneda, el país de la zona que se está viendo.
class ExpressParcelWording {
  const ExpressParcelWording._();

  /// País (`country_code`) de la zona del pasajero; null = sin zona.
  static String? zoneCountry;

  /// [context] es la respuesta del contexto de zona. Sin cobertura no hay país.
  static void seeZone(Map<dynamic, dynamic> context) {
    final zone = context['zone'];
    final code = context['inside_coverage'] != false && zone is Map
        ? zone['country_code']?.toString().trim().toUpperCase()
        : null;
    zoneCountry = code == null || code.isEmpty ? null : code;
  }

  /// Portada del pasajero. No cambia nada si no dice qué zona se está viendo
  /// (sin ubicación, o cambio de país sin confirmar).
  static void seeLanding(Map<dynamic, dynamic>? data) {
    if (data == null ||
        !data.containsKey('inside_coverage') ||
        data['country_change_declined'] == true ||
        data['location_unavailable'] == true) {
      return;
    }
    seeZone(data);
  }

  /// Al cerrar sesión o cambiar de cuenta.
  static void forget() => zoneCountry = null;

  /// Moneda de un viaje (o de su solicitud), sin inventar una si falta.
  static Object? currencyOf(Map<dynamic, dynamic>? row) {
    final ride = row?['ride_requests'];
    return (ride is Map ? ride['currency'] : null) ?? row?['currency'];
  }

  static bool isPanama({Object? currency}) =>
      switch (currency?.toString().trim().toUpperCase()) {
        'USD' => true,
        'CLP' || 'BOB' => false,
        _ => zoneCountry == 'PA',
      };
}

String parcelNoun({Object? currency}) =>
    ExpressParcelWording.isPanama(currency: currency) ? 'mandado' : 'envío';

String parcelNounCap({Object? currency}) =>
    ExpressParcelWording.isPanama(currency: currency) ? 'Mandado' : 'Envío';

String parcelNouns({Object? currency}) => '${parcelNoun(currency: currency)}s';

String parcelNounsCap({Object? currency}) =>
    '${parcelNounCap(currency: currency)}s';

/// Pregunta del buscador de la dirección de entrega.
String parcelWhereTo() => ExpressParcelWording.isPanama()
    ? '¿A dónde lo llevamos?'
    : '¿A dónde enviamos?';
