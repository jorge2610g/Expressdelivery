import 'dart:io';

import 'package:expressdelivery/express_delivery_v2_page.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('un pedido entregado se califica una sola vez', () {
    const order = {'id': 'a', 'status': 'delivered'};
    expect(marketOrderCanBeRated(order), isTrue);
    expect(marketOrderCanBeRated({...order, 'reviewed': true}), isFalse);
    expect(marketOrderCanBeRated(order, reviewed: true), isFalse);
    expect(marketOrderCanBeRated(order, reviewed: false), isTrue);
    expect(marketOrderCanBeRated({'status': 'delivering'}), isFalse);
  });

  test('el detalle del pedido tiene un solo botón de calificar', () {
    final src = File('lib/express_delivery_v2_page.dart').readAsStringSync();
    final detail = src.substring(src.indexOf('class MarketOrderDetailPage'));
    expect(detail, isNot(contains("Text('Calificar pedido')")));
  });

  test('cerrar sesión da de baja los avisos antes de salir', () {
    for (final path in [
      'lib/mobile_main.dart',
      'lib/web_main.dart',
      'lib/restaurant_portal_web.dart',
    ]) {
      final src = File(path).readAsStringSync();
      final stop = src.indexOf('await stopPushBeforeSignOut();');
      expect(stop, greaterThan(0), reason: path);
      expect(src.indexOf('auth.signOut(', stop) - stop, lessThan(120),
          reason: path);
    }
  });
}
