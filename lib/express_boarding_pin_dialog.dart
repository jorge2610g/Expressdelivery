import 'package:flutter/material.dart';

import 'driver_notice_sheet.dart';
import 'driver_service_sheets.dart';

/// Pide al conductor el PIN de abordaje de 4 dígitos que muestra el pasajero.
/// Devuelve el PIN validado o `null` si el conductor cancela.
Future<String?> showExpressBoardingPinDialog(BuildContext context) {
  return showDriverSheet<String>(
    context,
    plain: true,
    dismissible: false,
    builder: (context) => [
      DriverCodeForm(
        title: 'PIN de abordaje',
        message: 'Pide al pasajero su PIN de 4 dígitos.',
        length: 4,
        okLabel: 'Iniciar viaje',
        incompleteError: 'El PIN debe tener 4 dígitos.',
        onDone: (pin) => Navigator.pop(context, pin),
        onCancel: () => Navigator.pop(context),
      ),
    ],
  );
}
