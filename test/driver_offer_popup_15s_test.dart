import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final src = File('lib/video_style_home.dart').readAsStringSync();

  test('los viajes ofertados duran 30 s en la ventana del conductor', () {
    expect(src, contains('const int _driverBiddingPopupSeconds = 30;'));
    expect(src, contains('Duration(seconds: _driverBiddingPopupSeconds)'));
    expect(src,
        contains('startExpressAlertSound(durationSeconds: sequentialDispatch ? 15 : 30);'));
  });

  test('la ventana de envíos y pedidos dura 15 segundos, no 30', () {
    expect(src, contains('const int _driverOfferPopupSeconds = 15;'));
    expect(src, contains('Duration(seconds: _driverOfferPopupSeconds)'));
    expect(src, contains('driverDeliveryPopupRemaining = automatic ? _driverOfferPopupSeconds : 0;'));
    expect(src, contains('windowDeadline: driverRequestPopupExpiresAt'));
  });
}
