import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Contratos de geometría de la PR #262 (menú del conductor y cuadro de espera).
/// La verificación visual se hace en los emuladores con capturas.
void main() {
  late String home;

  setUpAll(() {
    home = File('lib/video_style_home.dart').readAsStringSync();
  });

  String section(String start, int length) {
    final index = home.indexOf(start);
    expect(index, isNonNegative, reason: 'missing $start');
    return home.substring(index, index + length);
  }

  test('driver menu sheet is allowed to grow with its content', () {
    expect(section('void _showDriverMenu() {', 1200), contains('showDriverSheet<void>('));
    final source = File('lib/driver_notice_sheet.dart').readAsStringSync();
    final menu = source.substring(source.indexOf('Future<T?> showDriverSheet<T>('));
    expect(menu, contains('isScrollControlled: true,'));
    expect(menu, contains('SingleChildScrollView('));
    expect(menu, isNot(contains('ListView(shrinkWrap')));
  });

  test('waiting card has symmetric horizontal margins', () {
    final card = section('class _DriverOfferWaitingOverlay', 4000);
    expect(card, contains('EdgeInsets.all(driverRequestCardMargin)'));
    expect(card, isNot(contains('EdgeInsets.only(left: 16, right: 72)')));
  });
}
