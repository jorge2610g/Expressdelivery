/// Precio de un viaje cuando el servicio admite oferta y precio fijo (orden del
/// propietario, 2026-12-25): el pasajero ofrece su precio y el viaje pasa a
/// precio fijo solo mientras haya un motivo. Los envíos no usan esta regla.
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
