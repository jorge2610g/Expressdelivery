/// Reglas de cobro de un envío pedido por un restaurante («Solicitar repartidor»), tal como las ve el
/// conductor:
///  · [isCollect] (entregar y cobrar): paga el pedido al local al recoger y cobra al cliente
///    pedido + delivery; si el cliente paga con un monto mayor, se devuelve [change].
///  · solo entregar: el local ya cobró al cliente; el conductor cobra el delivery al local antes de
///    recoger y NO cobra nada al cliente.
///
/// Un envío de empresa trae además `merchant_shipment` (quién paga el envío y, si hay, el valor
/// del paquete) y manda sobre las columnas anteriores, que quedan para las apps viejas.
class MerchantCourierCash {
  const MerchantCourierCash({
    required this.isCollect,
    required this.fee,
    this.order,
    this.paysWith,
    this.payer,
    this.packageValue,
  });

  final bool isCollect;

  /// Delivery: lo que gana el conductor.
  final double fee;

  /// Monto del pedido (solo «entregar y cobrar»).
  final double? order;

  /// Con cuánto paga el cliente (opcional).
  final double? paysWith;

  /// Envío de empresa: `company` o `recipient`. Null en un pedido de local.
  final String? payer;

  /// Envío de empresa: valor del paquete que el conductor adelanta y cobra al entregar.
  final double? packageValue;

  bool get isShipment => payer != null;

  /// Envío de empresa: lo que la empresa paga al conductor al recoger.
  double get companyPays => payer == 'company' ? fee : 0;

  /// Total que el conductor cobra al cliente (0 en «solo entregar»).
  double get total => isShipment
      ? (packageValue ?? 0) + (payer == 'recipient' ? fee : 0)
      : isCollect
          ? (order ?? 0) + fee
          : 0;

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
    final price = fee ?? num_(ride['proposed_fare']) ?? 0;
    final shipment = merchantShipment(ride);
    if (shipment != null) {
      final payer = shipment['payer'] == 'recipient' ? 'recipient' : 'company';
      final value = num_(shipment['package_value']) ?? 0;
      return MerchantCourierCash(
        isCollect: payer == 'recipient' || value > 0,
        fee: price,
        payer: payer,
        packageValue: value > 0 ? value : null,
      );
    }
    final type = ride['merchant_service_type']?.toString();
    return MerchantCourierCash(
      isCollect: type == 'collect',
      fee: price,
      order: num_(ride['merchant_order_amount']),
      paysWith: num_(ride['merchant_change_for']),
    );
  }
}

/// Datos del envío de empresa (`ride_requests.merchant_shipment`). Null si no lo es.
Map<String, dynamic>? merchantShipment(Map<String, dynamic> ride) {
  final raw = ride['merchant_shipment'];
  return ride['merchant_courier'] == true && raw is Map
      ? Map<String, dynamic>.from(raw)
      : null;
}

/// «Sobre», «Pequeño» o «Mediano», como los elige la empresa.
String merchantShipmentSize(Object? size) => switch (size) {
      'small' => 'Sobre',
      'medium' => 'Pequeño',
      'large' => 'Mediano',
      _ => '',
    };

/// «Documentos · Sobre». Null si no es un envío de empresa.
String? merchantShipmentParcel(Map<String, dynamic> ride) {
  final shipment = merchantShipment(ride);
  if (shipment == null) return null;
  final text = [
    shipment['description']?.toString().trim() ?? '',
    merchantShipmentSize(shipment['size']),
  ].where((part) => part.isNotEmpty).join(' · ');
  return text.isEmpty ? null : text;
}

/// Referencia de la dirección de entrega que escribió la empresa.
String? merchantShipmentReference(Map<String, dynamic> ride) {
  final text = merchantShipment(ride)?['reference']?.toString().trim() ?? '';
  return text.isEmpty ? null : text;
}

/// «Recoge de Carla Suárez · +591 712 45890». Null si no es un envío de empresa.
String? merchantShipmentSender(Map<String, dynamic> ride) {
  if (merchantShipment(ride) == null) return null;
  final text = [
    ride['parcel_sender_name']?.toString().trim() ?? '',
    ride['parcel_sender_phone']?.toString().trim() ?? '',
  ].where((part) => part.isNotEmpty).join(' · ');
  return text.isEmpty ? null : 'Recoge de $text';
}

/// Los cuatro casos antes de entregar. [advance] es la primera palabra cuando solo se adelanta
/// el paquete.
String _shipmentPickupText(
  MerchantCourierCash cash,
  String Function(double amount) money, {
  required String advance,
}) {
  final value = cash.packageValue;
  if (cash.payer == 'company') {
    return value == null
        ? 'La empresa te paga ${money(cash.fee)} al recoger. No cobres al destinatario.'
        : 'Al recoger la empresa te paga ${money(cash.fee)} y tú le pagas '
            '${money(value)} del paquete. Al entregar cobras ${money(cash.total)}.';
  }
  return value == null
      ? 'No hay pagos al recoger. Al entregar cobras ${money(cash.total)} al destinatario.'
      : '$advance ${money(value)} del paquete a la empresa al recoger. '
          'Al entregar cobras ${money(cash.total)}.';
}

/// Ventana «Confirmar recogida» de un envío de empresa.
String merchantShipmentPickupConfirm(
    MerchantCourierCash cash, String Function(double amount) money) {
  const done = 'Confirma cuando tengas el paquete';
  final value = cash.packageValue;
  if (cash.payer == 'company') {
    return value == null
        ? 'La empresa te paga el envío: ${money(cash.fee)}. $done y el pago. '
            'Al entregar no cobres al destinatario.'
        : 'La empresa te paga el envío (${money(cash.fee)}) y tú le pagas el paquete '
            '(${money(value)}). $done. Al entregar cobras ${money(cash.total)}.';
  }
  return value == null
      ? 'No hay pagos al recoger. $done. '
          'Al entregar cobras ${money(cash.total)} al destinatario.'
      : 'Paga a la empresa el paquete: ${money(value)}. $done. '
          'Al entregar cobras ${money(cash.total)} al destinatario.';
}

/// Detalle de la ventana que cierra un envío de empresa.
String merchantShipmentDeliveryDetail(
    MerchantCourierCash cash, String Function(double amount) money) {
  if (cash.total <= 0) {
    return 'La empresa ya te pagó el envío (${money(cash.fee)}). '
        'No recibas dinero del destinatario.';
  }
  final parts = [
    if (cash.packageValue != null) 'paquete ${money(cash.packageValue!)}',
    if (cash.payer == 'recipient') 'envío ${money(cash.fee)}',
  ].join(' + ');
  return '${parts[0].toUpperCase()}${parts.substring(1)}. '
      'Verifica que recibiste el efectivo antes de continuar.';
}

/// Lo que el conductor tiene que saber del dinero ANTES de aceptar un envío pedido por un
/// local. Null si el envío no es de un local. El mismo texto sale en la notificación
/// (`offerShopNote` de `express-push-dispatch`).
String? merchantCourierOfferText(
    Map<String, dynamic> ride, String Function(double amount) money) {
  final cash = MerchantCourierCash.fromRide(ride);
  if (cash == null) return null;
  if (cash.isShipment) {
    return _shipmentPickupText(cash, money, advance: 'Adelantas');
  }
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
  if (cash.isShipment) {
    if (toPickup) return _shipmentPickupText(cash, money, advance: 'Paga');
    return cash.total > 0
        ? 'Cobra ${money(cash.total)} al destinatario.'
        : 'La empresa ya te pagó el envío. No cobres al destinatario.';
  }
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
/// escribió el local: «El pedido estará listo en N min» y, al final, «Nota: …». Un envío de
/// empresa dice «paquete» y además trae la nota aparte en `merchant_shipment`.
final _readyLine = RegExp(r'\nEl (?:pedido|paquete) estará listo en (\d{1,3}) min');

/// Nota del local para el repartidor (referencias, piso, portón). Null si no escribió nada.
String? merchantCourierNote(Map<String, dynamic> ride) {
  if (ride['merchant_courier'] != true) return null;
  final shipment = merchantShipment(ride);
  if (shipment != null) {
    final note = shipment['notes']?.toString().trim() ?? '';
    return note.isEmpty ? null : note;
  }
  final details = ride['parcel_details']?.toString() ?? '';
  final ready = _readyLine.firstMatch(details);
  if (ready == null) return null;
  const mark = '\nNota: ';
  final at = details.indexOf(mark, ready.end);
  if (at < 0) return null;
  final note = details.substring(at + mark.length).trim();
  return note.isEmpty ? null : note;
}

/// Hora a la que el local dijo que tendría listo el paquete. Null si ya estaba listo.
DateTime? merchantCourierReadyAt(Map<String, dynamic> ride) {
  if (ride['merchant_courier'] != true) return null;
  final details = ride['parcel_details']?.toString() ?? '';
  final match = _readyLine.firstMatch(details);
  final minutes = int.tryParse(match?.group(1) ?? '') ?? 0;
  final created = DateTime.tryParse(ride['created_at']?.toString() ?? '');
  if (minutes <= 0 || created == null) return null;
  return created.toLocal().add(Duration(minutes: minutes));
}
