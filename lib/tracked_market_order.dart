import 'package:shared_preferences/shared_preferences.dart';

import 'services/express_service.dart';

/// Pedido de restaurante que el cliente está viendo en el seguimiento, para
/// reabrirlo si recarga la web/app. Solo se restaura lo que el usuario veía.
const String trackedMarketOrderKey = 'tracked_market_order_id_v1';

/// Categoría del local del pedido rastreado (`restaurants`, `markets`). El
/// detalle del pedido no la trae, así que se guarda al crear el pedido.
const String trackedMarketOrderCategoryKey = 'tracked_market_order_category_v1';

/// Categoría que el cliente está viendo en Delivery; se usa al crear un pedido.
String? marketOrderCategoryHint;

/// Una entrega ligada a un pedido de restaurante (marketplace_order_id) no es
/// un envío de taxi: el inicio de pasajero la ignora.
Map<String, dynamic>? passengerActiveDeliveryOrNull(Object? raw) {
  if (raw is! Map) return null;
  final map = Map<String, dynamic>.from(raw);
  final orderId = map['marketplace_order_id'];
  if (orderId != null && orderId.toString().isNotEmpty) return null;
  return map;
}

bool marketOrderStatusIsDone(String? status) =>
    status == 'delivered' || status == 'cancelled';

/// Guarda el pedido rastreado. Con [categoryKey] guarda también la categoría;
/// sin ella conserva la ya guardada solo si es el mismo pedido.
Future<void> saveTrackedMarketOrder(String orderId, {String? categoryKey}) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    final sameOrder = prefs.getString(trackedMarketOrderKey) == orderId;
    await prefs.setString(trackedMarketOrderKey, orderId);
    if (categoryKey != null && categoryKey.isNotEmpty) {
      await prefs.setString(trackedMarketOrderCategoryKey, categoryKey);
    } else if (!sameOrder) {
      await prefs.remove(trackedMarketOrderCategoryKey);
    }
  } catch (_) {}
}

/// Borra el pedido guardado; con [onlyIfOrderId] solo si es ese mismo pedido.
Future<void> clearTrackedMarketOrder({String? onlyIfOrderId}) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    if (onlyIfOrderId != null &&
        prefs.getString(trackedMarketOrderKey) != onlyIfOrderId) {
      return;
    }
    await prefs.remove(trackedMarketOrderKey);
    await prefs.remove(trackedMarketOrderCategoryKey);
  } catch (_) {}
}

/// Pedido restaurable: id y, si el servidor la devuelve, la categoría del
/// local (`restaurants`, `markets`).
class RestorableMarketOrder {
  final String id;
  final String? categoryKey;
  const RestorableMarketOrder(this.id, this.categoryKey);
}

/// Devuelve el id guardado si el pedido sigue activo; si falló o terminó, lo
/// borra y devuelve null.
Future<String?> restorableTrackedMarketOrder(ExpressService service) async =>
    (await restorableTrackedMarketOrderInfo(service))?.id;

Future<RestorableMarketOrder?> restorableTrackedMarketOrderInfo(
  ExpressService service,
) async {
  String? id;
  try {
    final prefs = await SharedPreferences.getInstance();
    id = prefs.getString(trackedMarketOrderKey);
    if (id == null || id.isEmpty) return null;
    final detail = await service.marketplaceOrderDetail(id);
    final order = detail['order'];
    final status = order is Map ? order['status']?.toString() : null;
    if (order is! Map || status == null || marketOrderStatusIsDone(status)) {
      await clearTrackedMarketOrder();
      return null;
    }
    return RestorableMarketOrder(
      id,
      prefs.getString(trackedMarketOrderCategoryKey) ??
          marketOrderCategoryKey(detail),
    );
  } catch (_) {
    await clearTrackedMarketOrder();
    return null;
  }
}

/// Categoría del local del pedido si el detalle la trae; si no, null.
String? marketOrderCategoryKey(Map<String, dynamic> detail) {
  String? pick(Object? map) {
    if (map is! Map) return null;
    for (final key in const ['category_key', 'merchant_category_key']) {
      final value = map[key]?.toString();
      if (value != null && value.isNotEmpty) return value;
    }
    return null;
  }

  return pick(detail['order']) ?? pick(detail['merchant']) ?? pick(detail);
}
