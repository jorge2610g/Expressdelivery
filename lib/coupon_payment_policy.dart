/// Regla del servidor (validate_benefit_coupon / available_coupons_v1): un
/// cupón solo se aplica con pago en efectivo o QR del conductor. Con billetera
/// el servidor responde «no válido», así que la lista llegaba vacía y los
/// cupones desaparecían. La app ahora lista los cupones consultando como
/// efectivo y los marca «solo efectivo» cuando el método elegido no aplica.
bool couponAppliesToPayment(String? payment) =>
    payment == 'cash' || payment == 'driver_qr';

/// Método de pago con el que se consulta la lista de cupones disponibles.
String couponListingPayment(String? payment) =>
    couponAppliesToPayment(payment) ? payment! : 'cash';

/// Copia la lista marcando `cash_only` en cada cupón si el método de pago
/// elegido no admite cupones.
List<Map<String, dynamic>> markCouponsForPayment(
  List<Map<String, dynamic>> coupons,
  String? payment,
) {
  final restricted = !couponAppliesToPayment(payment);
  return [
    for (final c in coupons)
      restricted ? <String, dynamic>{...c, 'cash_only': true} : c,
  ];
}

const String couponCashOnlyNote = 'Este cupón es solo para efectivo';

/// Pago al recargar los servicios (al entrar o al confirmar la recogida): el
/// preferido del perfil, salvo que sea la billetera y el pasajero ya eligió su
/// precio o un cupón, que no la admiten. Sin esto volvía sola a billetera y a
/// precio fijo, y el servidor rechazaba el viaje por saldo.
String passengerPaymentOnReload({
  required String? preferred,
  required String current,
  required List<String> allowed,
  required bool walletAllowed,
}) {
  if (preferred != null &&
      allowed.contains(preferred) &&
      (walletAllowed || preferred != 'wallet')) {
    return preferred;
  }
  return allowed.contains(current) ? current : allowed.first;
}
