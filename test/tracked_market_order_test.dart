import 'dart:io';

import 'package:expressdelivery/tracked_market_order.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('una entrega de pedido de restaurante no es envío activo de taxi', () {
    expect(
      passengerActiveDeliveryOrNull({'id': 'd1', 'marketplace_order_id': 'o1'}),
      isNull,
    );
    expect(passengerActiveDeliveryOrNull(null), isNull);
    expect(
      passengerActiveDeliveryOrNull({'id': 'd2', 'marketplace_order_id': null}),
      {'id': 'd2', 'marketplace_order_id': null},
    );
  });

  test('el inicio de pasajero usa el filtro único', () {
    final home = File('lib/video_style_home.dart').readAsStringSync();
    final shell = File('lib/connected_experience.dart').readAsStringSync();
    expect(home, isNot(contains("mapOrNull(state['active_delivery'])")));
    expect(
      RegExp("passengerActiveDeliveryOrNull\\(state\\['active_delivery'\\]\\)")
          .allMatches(home)
          .length,
      greaterThanOrEqualTo(4),
    );
    expect(shell, contains("passengerActiveDeliveryOrNull(initial?['active_delivery'])"));
  });

  test('persistencia y restauración del seguimiento del pedido', () {
    final page = File('lib/express_delivery_v2_page.dart').readAsStringSync();
    final shell = File('lib/connected_experience.dart').readAsStringSync();
    expect(page, contains('saveTrackedMarketOrder('));
    expect(page, contains('clearTrackedMarketOrder(onlyIfOrderId: widget.orderId)'));
    expect(page, contains('marketOrderStatusIsDone'));
    expect(page, contains('restoreOrderId'));
    expect(shell, contains('restorableTrackedMarketOrderInfo(widget.service)'));
    expect(shell, contains("selectedHomeModule = 'market'"));
    expect(marketOrderStatusIsDone('delivered'), isTrue);
    expect(marketOrderStatusIsDone('cancelled'), isTrue);
    expect(marketOrderStatusIsDone('preparing'), isFalse);
  });

  test('categoría del local del pedido rastreado', () {
    expect(
      marketOrderCategoryKey({'order': {'status': 'x', 'category_key': 'markets'}}),
      'markets',
    );
    expect(
      marketOrderCategoryKey({'order': {'status': 'x'}, 'merchant': {'category_key': 'restaurants'}}),
      'restaurants',
    );
    expect(marketOrderCategoryKey({'order': {'status': 'x'}}), isNull);
  });

  test('la categoría se guarda con el pedido y se conserva solo para el mismo', () async {
    SharedPreferences.setMockInitialValues({});
    await saveTrackedMarketOrder('o1', categoryKey: 'markets');
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(trackedMarketOrderCategoryKey), 'markets');
    await saveTrackedMarketOrder('o1');
    expect(prefs.getString(trackedMarketOrderCategoryKey), 'markets');
    await saveTrackedMarketOrder('o2');
    expect(prefs.getString(trackedMarketOrderCategoryKey), isNull);
    await saveTrackedMarketOrder('o3', categoryKey: 'markets');
    await clearTrackedMarketOrder();
    expect(prefs.getString(trackedMarketOrderCategoryKey), isNull);
  });
}
