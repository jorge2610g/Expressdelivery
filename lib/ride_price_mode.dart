/// Precio de un viaje cuando el servicio admite oferta y precio fijo.
///
/// Los dos precios se muestran juntos, para elegir, solo si el precio fijo es
/// estrictamente más barato que la oferta mínima (orden del propietario,
/// 2026-12-26). Si no, se ve una sola fila: la oferta, o el precio fijo mientras
/// haya un motivo. Los envíos no usan estas reglas.
bool showBothRidePrices({
  /// Tarifa fija cotizada.
  required double? fixedAmount,

  /// Tarifa sugerida de la oferta, nunca el monto que editó el pasajero.
  required double? offerAmount,
}) =>
    fixedAmount != null &&
    offerAmount != null &&
    fixedAmount > 0 &&
    fixedAmount < offerAmount;

String ridePriceMode({
  /// Cupón puesto, validándose o guardado para ponerlo al llegar la tarifa.
  required bool coupon,

  /// Paga con billetera o tiene encendida la billetera mixta.
  required bool wallet,

  /// Viaje programado en una zona que los cobra a precio fijo.
  required bool scheduledFixed,

  /// Moto Plus solo existe a precio fijo.
  required bool motoPlus,

  /// Fila que tocó el pasajero. Solo se pasa con los dos precios a la vista;
  /// un motivo para precio fijo manda sobre ella.
  String? picked,
}) =>
    coupon || wallet || scheduledFixed || motoPlus || picked == 'fixed'
        ? 'fixed'
        : 'offer';
