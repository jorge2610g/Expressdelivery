/// Cómo se le pone precio a un viaje.
///
/// «Precio fijo» no sale solo: aparece, y sin las otras filas, cuando hay un
/// motivo (orden del propietario, 2026-12-27). Sin motivo se ve «Tú eliges tu
/// precio» y, con [rideRequestModesKey] encendido, «Tarifa propuesta por el
/// conductor». Los envíos y los servicios con un solo precio no usan estas
/// reglas.
library;

/// Interruptor de las formas nuevas de pedir.
const rideRequestModesKey = 'ride_request_modes_enabled';

/// `pricing_mode` de un viaje sin precio: lo pone el conductor en su oferta.
const driverOfferPricingMode = 'driver_offer';

/// Solicitud que todavía no tiene precio.
bool rideAwaitsDriverPrice(Map<String, dynamic> ride) =>
    ride['pricing_mode'] == driverOfferPricingMode &&
    ride['proposed_fare'] == null;

/// `pricing_mode` de «Pedir sin destino»: Express solo conecta. Sin destino,
/// precio, PIN, forma de pago ni montos.
const agreedPricingMode = 'agreed';

bool rideIsAgreed(Map<String, dynamic> ride) =>
    ride['pricing_mode'] == agreedPricingMode;

/// El viaje trae su solicitud en `ride_requests`.
bool tripIsAgreed(Map<String, dynamic> trip) {
  final ride = trip['ride_requests'];
  return ride is Map && ride['pricing_mode'] == agreedPricingMode;
}

/// Aviso dentro de la tarjeta del viaje, al pasajero y al conductor.
const agreedTalkNotice =
    'Ya están conectados. Acuerden el destino y el precio.';

/// Lo que ve el conductor donde irían el destino y el monto.
const agreedDestinationLabel = 'Sin destino';
const agreedPriceLabel = 'lo acuerdan ustedes';

/// Lo que ve el conductor donde iría el monto.
const driverOwnPriceLabel = 'Pon tu precio';

/// Botón del conductor para una solicitud sin precio.
const driverOwnPriceButton = 'Ofrecer mi precio';

String ridePriceMode({
  /// Cupón puesto, validándose o guardado para ponerlo al llegar la tarifa.
  required bool coupon,

  /// Paga con billetera o tiene encendida la billetera mixta.
  required bool wallet,

  /// Viaje programado en una zona que los cobra a precio fijo.
  required bool scheduledFixed,

  /// Moto Plus solo existe a precio fijo.
  required bool motoPlus,
}) =>
    coupon || wallet || scheduledFixed || motoPlus ? 'fixed' : 'offer';

/// Lo más bajo que se puede ofrecer: un paso de la moneda.
double rideFareStep(String currency) =>
    currency.toUpperCase() == 'CLP' ? 100.0 : 0.50;
