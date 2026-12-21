import 'package:flutter/material.dart';

import 'services/express_service.dart';

/// Displays the server-calculated fee before the user confirms cancellation.
/// The cancellation RPC compares this accepted fee against its transactional
/// quote and asks the user to review again if the zone rate changed.
Future<num?> confirmTripCancellationFee(
  BuildContext context,
  ExpressService service,
  String tripId,
) async {
  try {
    final quote = await service.cancellationFeeQuote(tripId);
    if (!context.mounted) return null;
    return await _confirmQuotedCancellationFee(context, quote);
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'No se pudo verificar el cobro de cancelación. Inténtalo otra vez.',
          ),
        ),
      );
    }
    return null;
  }
}

Future<num?> confirmRideRequestCancellationFee(
  BuildContext context,
  ExpressService service,
  String rideRequestId,
) async {
  try {
    final quote =
        await service.cancellationFeeQuoteForRideRequest(rideRequestId);
    if (!context.mounted) return null;
    return await _confirmQuotedCancellationFee(context, quote);
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'No se pudo verificar el cobro de cancelación. Inténtalo otra vez.',
          ),
        ),
      );
    }
    return null;
  }
}

/// Texto del cobro de cancelación (sin la pregunta final). Es el mismo para el
/// diálogo del conductor y para el aviso dentro de la hoja de motivos del pasajero.
String _cancellationFeeBody(Map<String, dynamic> quote, num fee) {
  final seconds = int.tryParse(quote['grace_seconds']?.toString() ?? '') ?? 0;
  final isPassenger = quote['role']?.toString() == 'passenger';
  final remaining = !isPassenger && seconds > 0
      ? ' Quedan ${(seconds ~/ 60)}:${(seconds % 60).toString().padLeft(2, '0')} para que termine el plazo de espera.'
      : '';
  final explanation = isPassenger ? 'El conductor ya aceptó el viaje. ' : '';
  return '${explanation}Se registrará una deuda de ${quote['currency'] ?? ''} ${_amount(fee)}.'
      '$remaining';
}

/// Cobro de cancelación de una cotización del servidor; 0 si no hay cobro.
num cancellationQuoteFee(Map<String, dynamic> quote) =>
    num.tryParse(quote['fee']?.toString() ?? '') ?? 0;

/// Aviso del cobro para mostrarlo dentro de la hoja de motivos, o null si la
/// cancelación no tiene cobro.
String? cancellationFeeNotice(Map<String, dynamic> quote) {
  final fee = cancellationQuoteFee(quote);
  if (fee <= 0) return null;
  return '${_cancellationFeeBody(quote, fee)} Al cancelar ahora aceptas este cobro.';
}

/// Pide la cotización del cobro al servidor. Si falla avisa y devuelve null.
Future<Map<String, dynamic>?> loadCancellationQuote(
  BuildContext context,
  Future<Map<String, dynamic>> Function() fetch,
) async {
  try {
    final quote = await fetch();
    return context.mounted ? quote : null;
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'No se pudo verificar el cobro de cancelación. Inténtalo otra vez.',
          ),
        ),
      );
    }
    return null;
  }
}

Future<num?> _confirmQuotedCancellationFee(
  BuildContext context,
  Map<String, dynamic> quote,
) async {
  final fee = cancellationQuoteFee(quote);
  if (fee <= 0) return 0;
  if (!context.mounted) return null;
  return await showDialog<num>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          icon: const Icon(Icons.warning_amber_rounded),
          title: const Text('Cancelar con cobro'),
          content: Text(
            '${_cancellationFeeBody(quote, fee)} ¿Quieres continuar?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Seguir esperando'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, fee),
              child: const Text('Cancelar y aceptar el cobro'),
            ),
          ],
        ),
      );
}

String _amount(num value) => value == value.roundToDouble()
    ? value.toStringAsFixed(0)
    : value.toStringAsFixed(2);
