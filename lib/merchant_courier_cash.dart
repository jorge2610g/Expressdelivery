/// Reglas de cobro de un envío pedido por un restaurante («Solicitar repartidor»), tal como las ve el
/// conductor:
///  · [isCollect] (entregar y cobrar): paga el pedido al local al recoger y cobra al cliente
///    pedido + delivery; si el cliente paga con un monto mayor, se devuelve [change].
///  · solo entregar: el local ya cobró al cliente; el conductor cobra el delivery al local antes de
///    recoger y NO cobra nada al cliente.
class MerchantCourierCash {
  const MerchantCourierCash({
    required this.isCollect,
    required this.fee,
    this.order,
    this.paysWith,
  });

  final bool isCollect;

  /// Delivery: lo que gana el conductor.
  final double fee;

  /// Monto del pedido (solo «entregar y cobrar»).
  final double? order;

  /// Con cuánto paga el cliente (opcional).
  final double? paysWith;

  /// Total que el conductor cobra al cliente (0 en «solo entregar»).
  double get total => isCollect ? (order ?? 0) + fee : 0;

  /// Vuelto que debe devolver al cliente, si pagó con un monto mayor al total.
  double? get change {
    final p = paysWith;
    if (!isCollect || p == null || p <= 0 || p < total) return null;
    final c = p - total;
    return c > 0 ? c : null;
  }

  /// null si la solicitud no es de un restaurante. [ride] es la fila de `ride_requests`.
  static MerchantCourierCash? fromRide(Map<String, dynamic> ride, {double? fee}) {
    if (ride['merchant_courier'] != true) return null;
    double? num_(Object? v) => v == null ? null : double.tryParse(v.toString());
    final type = ride['merchant_service_type']?.toString();
    return MerchantCourierCash(
      isCollect: type == 'collect',
      fee: fee ?? num_(ride['proposed_fare']) ?? 0,
      order: num_(ride['merchant_order_amount']),
      paysWith: num_(ride['merchant_change_for']),
    );
  }
}

/// Lo que el conductor tiene que saber del dinero ANTES de aceptar un envío pedido por un
/// local. Null si el envío no es de un local. El mismo texto sale en la notificación
/// (`offerShopNote` de `express-push-dispatch`).
String? merchantCourierOfferText(
    Map<String, dynamic> ride, String Function(double amount) money) {
  final cash = MerchantCourierCash.fromRide(ride);
  if (cash == null) return null;
  if (!cash.isCollect) {
    return 'El local te paga ${money(cash.fee)} al recoger. No cobres al cliente.';
  }
  final order = cash.order;
  if (order == null || order <= 0) return null;
  return 'Adelantas ${money(order)} al local al recoger. '
      'Al entregar cobras ${money(cash.total)}.';
}

/// Aviso de dinero del envío en curso, según el tramo.
String? merchantCourierTripText(
  Map<String, dynamic> ride,
  String Function(double amount) money, {
  required bool toPickup,
  double? fee,
}) {
  final cash = MerchantCourierCash.fromRide(ride, fee: fee);
  if (cash == null) return null;
  if (!cash.isCollect) {
    return toPickup
        ? 'El local te paga ${money(cash.fee)} al recoger. No cobres al cliente.'
        : 'El local ya te pagó el envío. No cobres al cliente.';
  }
  final order = cash.order;
  if (order == null || order <= 0) return null;
  if (toPickup) {
    return 'Paga ${money(order)} al local al recoger. '
        'Al entregar cobras ${money(cash.total)}.';
  }
  final change = cash.change;
  return 'Cobra ${money(cash.total)} al cliente.'
      '${change == null ? '' : ' Paga con ${money(cash.paysWith!)}: devuélvele ${money(change)}.'}';
}

/// El servidor (`marketplace_merchant_request_courier`) guarda en `parcel_details` lo que
/// escribió el local: «El pedido estará listo en N min» y, al final, «Nota: …».
const _readyLine = 'El pedido estará listo en ';

/// Nota del local para el repartidor (referencias, piso, portón). Null si no escribió nada.
String? merchantCourierNote(Map<String, dynamic> ride) {
  if (ride['merchant_courier'] != true) return null;
  final details = ride['parcel_details']?.toString() ?? '';
  final ready = details.indexOf('\n$_readyLine');
  if (ready < 0) return null;
  const mark = '\nNota: ';
  final at = details.indexOf(mark, ready);
  if (at < 0) return null;
  final note = details.substring(at + mark.length).trim();
  return note.isEmpty ? null : note;
}

/// Hora a la que el local dijo que tendría listo el paquete. Null si ya estaba listo.
DateTime? merchantCourierReadyAt(Map<String, dynamic> ride) {
  if (ride['merchant_courier'] != true) return null;
  final details = ride['parcel_details']?.toString() ?? '';
  final match = RegExp('\n$_readyLine' r'(\d{1,3}) min').firstMatch(details);
  final minutes = int.tryParse(match?.group(1) ?? '') ?? 0;
  final created = DateTime.tryParse(ride['created_at']?.toString() ?? '');
  if (minutes <= 0 || created == null) return null;
  return created.toLocal().add(Duration(minutes: minutes));
}
