import 'dart:io';

import 'package:expressdelivery/coupon_payment_policy.dart';
import 'package:expressdelivery/driver_offer_wait_policy.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime.utc(2026, 12, 18, 12);
  late String home;
  setUpAll(() => home = File('lib/video_style_home.dart').readAsStringSync());

  group('espera de oferta del conductor', () {
    test('pasajero rechaza: aviso y cierre', () {
      expect(
        driverOfferWaitEndMessage(
          offerStatus: 'declined',
          rideStatus: 'offers_received',
          offerExpiresAt: now.add(const Duration(seconds: 20)),
          now: now,
        ),
        'El pasajero rechazó tu oferta.',
      );
    });
    test('pendiente o elegida: sigue esperando', () {
      expect(driverOfferWaitEndMessage(
          offerStatus: 'pending', rideStatus: 'offers_received', now: now),
          isNull);
      expect(driverOfferWaitEndMessage(
          offerStatus: 'selected', rideStatus: 'driver_selected', now: now),
          isNull);
    });
    test('cancelada, tomada por otro y vencida', () {
      expect(
        driverOfferWaitEndMessage(
            offerStatus: 'pending', rideStatus: 'cancelled', now: now),
        'El pasajero canceló la solicitud.');
      expect(
        driverOfferWaitEndMessage(
            offerStatus: 'declined', rideStatus: 'driver_selected', now: now),
        'La solicitud fue asignada a otro conductor.');
      expect(
        driverOfferWaitEndMessage(
            offerStatus: 'pending', rideStatus: 'expired', now: now),
        'La solicitud venció.');
    });
    test('oferta vencida por tiempo no es un rechazo', () {
      expect(
        driverOfferWaitEndMessage(
          offerStatus: 'declined',
          rideStatus: 'offers_received',
          offerExpiresAt: now.subtract(const Duration(seconds: 1)),
          now: now,
        ),
        isNull);
    });
    test('contrato: la espera vigila el estado y la notificación', () {
      expect(home, contains('_checkDriverOfferStatus()'));
      expect(home, contains("type == 'ride_offer_declined'"));
      expect(home, contains('driverOfferWaitEndMessage('));
      expect(home, contains('driverOfferPendingOfferId = offer'));
    });
  });

  group('✕ de la tarjeta y vuelta a primer plano', () {
    test('al volver a primer plano se refresca la lista de inmediato', () {
      final i = home.indexOf('final restoreDone = _restoreNativeFloatingOfferOpen()');
      expect(i, greaterThan(0));
      final block = home.substring(i, i + 600);
      expect(block, contains('_refreshDriverHome()'));
    });
    test('descartar en ofertado no quita la fila de la lista', () {
      final i = home.indexOf('void _declineFloatingOffer(');
      final end = home.indexOf('void _onNotificationOfferFocus');
      final body = home.substring(i, end);
      // Solo el precio fijo rechazado se retira de la lista.
      expect(body, contains('if (!dismissOnly && !isDelivery && isSequential)'));
      expect(RegExp(r'_dropUnavailableRide').allMatches(body).length, 1);
    });
  });

  group('cupones y método de pago', () {
    test('solo efectivo y QR del conductor admiten cupón', () {
      expect(couponAppliesToPayment('cash'), isTrue);
      expect(couponAppliesToPayment('driver_qr'), isTrue);
      expect(couponAppliesToPayment('wallet'), isFalse);
    });
    test('con billetera la lista se consulta como efectivo y se marca', () {
      expect(couponListingPayment('wallet'), 'cash');
      expect(couponListingPayment('driver_qr'), 'driver_qr');
      final marked = markCouponsForPayment([
        {'code': 'A1'}
      ], 'wallet');
      expect(marked.single['cash_only'], isTrue);
      expect(markCouponsForPayment([
        {'code': 'A1'}
      ], 'cash').single.containsKey('cash_only'), isFalse);
    });
    test('contrato: cambiar el pago recarga los cupones', () {
      expect(home, contains('_onPaymentChangedForCoupons();'));
      expect(home, contains('paymentMethod: couponListingPayment(payment)'));
      expect(home, contains('couponCashOnlyNote'));
    });
  });
}
