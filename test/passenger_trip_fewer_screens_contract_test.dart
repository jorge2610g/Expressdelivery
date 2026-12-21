import 'dart:io';

import 'package:expressdelivery/cancellation_fee_confirmation.dart';
import 'package:flutter_test/flutter_test.dart';

/// Pasajero con viaje en curso: menos pantallas y diálogos, misma funcionalidad.
void main() {
  final home = File('lib/video_style_home.dart').readAsStringSync();
  final call = File('lib/private_voice_call.dart').readAsStringSync();

  test('el cobro de cancelación va dentro de la hoja de motivos', () {
    final notice = cancellationFeeNotice({
      'fee': 500,
      'currency': 'CLP',
      'role': 'passenger',
    });
    expect(notice, contains('El conductor ya aceptó el viaje.'));
    expect(notice, contains('CLP 500'));
    expect(cancellationFeeNotice({'fee': 0, 'role': 'passenger'}), isNull);
    expect(home, contains('feeNotice: cancellationFeeNotice(quote)'));
    final cancel = home.substring(
      home.indexOf('Future<void> _cancelActiveTrip('),
      home.indexOf('Future<void> _cancelActiveDelivery('),
    );
    expect(cancel, isNot(contains('confirmTripCancellationFee')));
    expect(cancel, contains('confirmedFee: confirmedFee'));
  });

  test('«Llamada normal» elegida en la hoja llama directo, sin diálogo', () {
    expect(call, contains('confirm: false'));
    expect(call, contains('final call = !confirm ? true'));
  });

  test('fin de viaje: una sola hoja con estrellas, sombrilla y comentario', () {
    expect(home, contains('class _ExpressRatingSheet'));
    expect(home, contains("ValueKey('rating-umbrella-question')"));
    expect(home, isNot(contains('class _ExpressRatingDialog')));
    final rate = home.substring(
      home.indexOf('Future<void> _ratePending(Map<String, dynamic> pending) async {\n    final umbrellaTripId'),
    );
    expect(rate.substring(0, 900), isNot(contains('_askUmbrellaIfPending')));
  });

  test('Waze está entre las acciones visibles de la tarjeta', () {
    expect(home, contains("label: 'Waze', onTap: onMap"));
    expect(home, isNot(contains('_TripWazeTile')));
  });

  test('el QR de pago se abre en hoja, no en pantalla', () {
    final qr = File('lib/trip_payment_qr.dart').readAsStringSync();
    expect(qr, contains('showTripPaymentQrSheet('));
    expect(qr, isNot(contains('TripPaymentQrScreen')));
    expect(home, contains("ValueKey('passenger-pay-with-qr')"));
  });
}
