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
