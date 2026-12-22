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

/// Pregunta antes de retirar o entregar un pedido de restaurante, para que el
/// repartidor no lo haga por error. Devuelve `true` solo si confirma.
Future<bool> confirmRestaurantOrderStep(
  BuildContext context, {
  required String orderLabel,
  required bool pickup,
}) async {
  final pedido = orderLabel.isEmpty ? 'el pedido' : 'el pedido $orderLabel';
  return showDriverConfirm(
    context,
    icon: Icons.shopping_bag_rounded,
    title: pickup ? 'Retirar pedido' : 'Entregar pedido',
    message: pickup
        ? '¿Estás seguro de retirar $pedido?'
        : '¿Estás seguro de entregar $pedido?',
    okLabel: pickup ? 'Sí, retirar' : 'Sí, entregar',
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

/// Pide el código de entrega de 6 dígitos que ve el cliente. [submit] envía el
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
        submit: submit,
        onDone: (_) => Navigator.pop(context, true),
        onCancel: () => Navigator.pop(context, false),
      ),
    ],
  );
  return delivered == true;
}
