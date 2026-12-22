import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final src = File('lib/video_style_home.dart').readAsStringSync();

  test('los viajes ofertados duran 30 s en la ventana del conductor', () {
    expect(src, contains('const int _driverBiddingPopupSeconds = 30;'));
    expect(src, contains('Duration(seconds: _driverBiddingPopupSeconds)'));
    expect(src,
        contains('startExpressAlertSound(durationSeconds: popupSeconds);'));
  });

  test('el envío ofertado dura 30 s; el pedido, 15 s o el turno del servidor', () {
    expect(src, contains('const int _driverOfferPopupSeconds = 15;'));
    expect(src, contains("""seconds: delivery['marketplace_order_id'] == null
                    ? _driverBiddingPopupSeconds
                    : _driverOfferPopupSeconds"""));
    expect(src, contains('driverDeliveryPopupRemaining = isAutomatic ? deliverySeconds : 0;'));
    expect(src, contains('var expiresAt = turnDeadline ??'));
    expect(src, contains('windowDeadline: driverRequestPopupExpiresAt'));
  });
}
