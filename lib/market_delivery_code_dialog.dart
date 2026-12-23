import 'package:flutter/material.dart';

import 'driver_notice_sheet.dart';
import 'driver_service_sheets.dart';

/// Número corto del pedido de restaurante, el mismo que muestra la tarjeta del
/// repartidor: `#` y los 6 primeros caracteres del pedido en mayúsculas.
String restaurantOrderLabel(Map<String, dynamic> delivery) {
  final raw = (delivery['marketplace_order_id'] ?? delivery['id'] ?? '')
      .toString()
      .trim();
  if (raw.isEmpty) return '';
  final short = raw.length > 6 ? raw.substring(0, 6) : raw;
  return '#${short.toUpperCase()}';
}

/// Pregunta antes de retirar un pedido, para que el repartidor no lo haga por
/// error. Devuelve `true` solo si confirma. La entrega no pregunta: pide el código.
Future<bool> confirmRestaurantOrderStep(
  BuildContext context, {
  required String orderLabel,
}) async {
  final pedido = orderLabel.isEmpty ? 'el pedido' : 'el pedido $orderLabel';
  return showDriverConfirm(
    context,
    icon: Icons.shopping_bag_rounded,
    title: 'Retirar pedido',
    message: '¿Estás seguro de retirar $pedido?',
    okLabel: 'Sí, retirar',
  );
}

/// Pago con el local antes de retirar: el repartidor paga los productos ([driverPays]) o el
/// local le paga su delivery. Verdadero = ya está pagado.
Future<bool> confirmShopPayment(
  BuildContext context, {
  required String orderLabel,
  required bool driverPays,
  required String amount,
  required String collect,
}) async {
  final pedido = orderLabel.isEmpty ? 'el pedido' : 'el pedido $orderLabel';
  final paid = await showDriverConfirm(
    context,
    icon: Icons.payments_rounded,
    title: driverPays ? '¿Ya le pagaste al local?' : '¿El local ya te pagó?',
    message: driverPays
        ? 'Antes de retirar $pedido, confirma que pagaste los productos.'
        : 'Antes de retirar $pedido, confirma que el local te pagó tu delivery.',
    body: DriverAmountBox(
      label: driverPays ? 'Pagas al local' : 'Tu delivery',
      value: amount,
      detail: driverPays ? 'Al entregar cobras $collect al cliente.' : '',
    ),
    okLabel: driverPays ? 'Sí, ya le pagué' : 'Sí, ya me pagó',
    noLabel: 'No, todavía no',
    dismissible: false,
  );
  if (paid || driverPays || !context.mounted) return paid;
  return showDriverConfirm(
    context,
    icon: Icons.storefront_rounded,
    title: 'Pide tu pago al local',
    message: 'Pídele $amount por tu delivery antes de retirar el pedido. '
        'Cuando te pague, confírmalo aquí.',
    okLabel: 'Ya me pagó',
  );
}

/// Mensaje para el repartidor según la respuesta del servidor al código.
/// `null` significa que el pedido quedó entregado.
String? marketDeliveryCodeMessage(Map<String, dynamic> result) {
  if (result['ok'] == true) return null;
  return switch (result['reason']?.toString()) {
    'no_code' =>
      'El cliente todavía no tiene su código. Pídele que abra «Código de entrega» en su app.',
    'too_many' =>
      'Demasiados códigos incorrectos. Espera unos minutos y vuelve a intentarlo.',
    _ => 'El código no coincide. Pídeselo nuevamente al cliente.',
  };
}

/// Pide el código de entrega de 6 dígitos que ve el cliente. Al completar el
/// último dígito se envía solo. [submit] envía el
/// código y devuelve `null` si el pedido quedó entregado o el mensaje de error
/// para mostrar. Devuelve `true` solo cuando el pedido quedó entregado.
Future<bool> showMarketDeliveryCodeDialog(
  BuildContext context, {
  required String orderLabel,
  required Future<String?> Function(String code) submit,
}) async {
  final delivered = await showDriverSheet<bool>(
    context,
    plain: true,
    dismissible: false,
    builder: (context) => [
      DriverCodeForm(
        title: 'Código de entrega',
        message: orderLabel.isEmpty
            ? 'Pide al cliente el código de 6 dígitos que ve en su app.'
            : 'Pide al cliente el código de 6 dígitos del pedido $orderLabel.',
        length: 6,
        okLabel: 'Entregar',
        incompleteError: 'El código tiene 6 dígitos.',
        autoSubmit: true,
        submit: submit,
        onDone: (_) => Navigator.pop(context, true),
        onCancel: () => Navigator.pop(context, false),
      ),
    ],
  );
  return delivered == true;
}
