import '../parcel_wording.dart';
import 'dart:async';
import '../local_store_link.dart';
import 'dart:typed_data';
import 'package:flutter/foundation.dart' show ValueNotifier;

import '../driver_accept_entry_policy.dart';
import '../driver_photo_check.dart';
import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../app_error_reporter.dart';
import '../core/runtime_channel.dart';
import '../core/supabase_client.dart';
import '../core/local_cache.dart';
import '../map_provider.dart';
import '../whatsapp_ride_intent.dart';
import '../live_rows.dart';
import '../passenger_service_presentation.dart';
import '../ride_price_mode.dart';

Future<String> _requireReadableRouteAddress({
  required String label,
  required String side,
  required double? latitude,
  required double? longitude,
}) async {
  final cleaned = label.trim();
  if (!isExpressPlaceholderAddress(cleaned)) return cleaned;
  if (latitude != null && longitude != null) {
    final resolved = await ExpressMapProvider.reverseGeocodeLocationLabelCached(
      point: LatLng(latitude, longitude),
    );
    if (!isExpressPlaceholderAddress(resolved)) return resolved!.trim();

    // The selected coordinates are authoritative. A temporary reverse
    // geocoder outage must not discard a correctly selected route or make the
    // passenger repeat the map flow. Persist an explicit coordinate fallback
    // so the request can proceed and remain traceable until a readable label
    // is available from the geocoder.
    return '${side == 'recogida' ? 'Origen' : 'Destino'} · '
        '${latitude.toStringAsFixed(5)}, ${longitude.toStringAsFixed(5)}';
  }
  throw StateError(
    'Selecciona una dirección identificable para el punto de $side.',
  );
}

/// Error de la Edge `merchant-mercadopago` con un mensaje ya seguro para mostrar al dueño.
class MerchantMpException implements Exception {
  MerchantMpException(this.message);
  final String message;
  @override
  String toString() => message;
}

class ExpressService {
  static Map<String, dynamic>? _preloadedPassengerHomeState;
  static String? _preloadedPassengerUserId;

  static const Duration _configFreshFor = Duration(seconds: 45);
  static const Duration _configUsableFor = Duration(minutes: 10);
  static Future<Map<String, dynamic>>? _runtimeConfigRefresh;
  static final Map<String, Future<List<Map<String, dynamic>>>>
      _serviceCatalogRefreshes =
      <String, Future<List<Map<String, dynamic>>>>{};

  Map<String, dynamic>? _myUserMemory;
  DateTime? _myUserMemoryAt;
  Map<String, dynamic>? _myDriverProfileMemory;
  List<Map<String, dynamic>>? _myVehiclesMemory;
  DateTime? _myVehiclesMemoryAt;

  bool _memoryFresh(DateTime? savedAt, Duration ttl) {
    if (savedAt == null) return false;
    return DateTime.now().toUtc().difference(savedAt) <= ttl;
  }

  String get userId {
    final id = supabase.auth.currentUser?.id;
    if (id == null) throw StateError('Sesión no disponible.');
    return id;
  }

  String get runtimeChannel => ExpressRuntimeChannel.name;

  /// Secciones del inicio de Restaurante y Súper, solo del que esté activo.
  Future<Map<String, dynamic>> passengerHomeFeedV1({
    String? zoneId,
    double? lat,
    double? lng,
  }) async {
    final row = await supabase.rpc(
      'passenger_home_feed_v1',
      params: {
        'p_channel': runtimeChannel,
        'p_zone_id': zoneId,
        'p_lat': lat,
        'p_lng': lng,
      },
    );
    return row is Map ? Map<String, dynamic>.from(row) : <String, dynamic>{};
  }

  Future<Map<String, dynamic>> marketplaceHome({
    double? latitude,
    double? longitude,
  }) async {
    final row = await supabase.rpc(
      'marketplace_home',
      params: {
        'p_channel': runtimeChannel,
        'p_lat': latitude,
        'p_lng': longitude,
      },
    );
    return row is Map
        ? Map<String, dynamic>.from(row)
        : <String, dynamic>{};
  }

  /// Nivel del conductor (Inicio, Pro, Élite) con sus métricas de los últimos días y lo que le falta para subir.
  /// Documentos del conductor vencidos o que vencen en 30 días.
  Future<List<Map<String, dynamic>>> driverExpirationNotices() async {
    final rows = await supabase.rpc('my_driver_expiration_notices');
    return [
      for (final row in rows as List? ?? const [])
        if (row is Map) Map<String, dynamic>.from(row),
    ];
  }

  Future<Map<String, dynamic>> myDriverLevel() async {
    final row = await supabase.rpc(
      'my_driver_level_v1',
      params: {'p_channel': runtimeChannel},
    );
    return row is Map ? Map<String, dynamic>.from(row) : <String, dynamic>{};
  }

  Future<Map<String, dynamic>> myDriverPrioritySummary() async {
    final row = await supabase.rpc(
      'my_driver_priority_summary',
      params: {'p_channel': runtimeChannel},
    );
    return row is Map
        ? Map<String, dynamic>.from(row)
        : <String, dynamic>{};
  }

  Future<Map<String, dynamic>> marketplaceMerchantDetail(
    String merchantId,
  ) async {
    final row = await supabase.rpc(
      'marketplace_merchant_detail',
      params: {
        'p_merchant_id': merchantId,
        'p_channel': runtimeChannel,
      },
    );
    return row is Map
        ? Map<String, dynamic>.from(row)
        : <String, dynamic>{};
  }

  /// Interruptor por alcance `marketplace_veripagos_real_test_enabled`: en Prueba, en
  /// Iquique, el pago por transferencia se convierte en un QR real de Veripagos por 1 Bs.
  /// Si no se puede leer, se asume apagado.
  Future<bool> marketplaceVeripagosRealTestEnabled({String? zoneId}) async {
    try {
      final on = await supabase.rpc(
        'feature_switch_enabled_v1',
        params: {
          'p_key': 'marketplace_veripagos_real_test_enabled',
          if (zoneId != null && zoneId.isNotEmpty) 'p_zone': zoneId,
        },
      );
      return on == true;
    } catch (_) {
      return false;
    }
  }

  Future<Map<String, dynamic>> marketplaceQuote({
    required String merchantId,
    required List<Map<String, dynamic>> items,
    double distanceKm = 0,
    double tip = 0,
    bool priority = false,
  }) async {
    final row = await supabase.rpc(
      'marketplace_quote_order',
      params: {
        'p_merchant_id': merchantId,
        'p_items': items,
        'p_distance_km': distanceKm,
        'p_tip': tip,
        'p_priority': priority,
        'p_channel': runtimeChannel,
      },
    );
    return row is Map
        ? Map<String, dynamic>.from(row)
        : <String, dynamic>{};
  }

  Future<Map<String, dynamic>> marketplaceCreateOrder({
    required String merchantId,
    required List<Map<String, dynamic>> items,
    required String paymentMethod,
    required String dropoffAddress,
    double? dropoffLatitude,
    double? dropoffLongitude,
    double distanceKm = 0,
    double tip = 0,
    bool priority = false,
    String? customerNote,
  }) async {
    final dynamic row;
    try {
      row = await supabase.rpc(
      'marketplace_create_order',
      params: {
        'p_merchant_id': merchantId,
        'p_items': items,
        'p_distance_km': distanceKm,
        'p_tip': tip,
        'p_priority': priority,
        'p_payment_method': paymentMethod,
        'p_dropoff_address': dropoffAddress,
        'p_dropoff_lat': dropoffLatitude,
        'p_dropoff_lng': dropoffLongitude,
        'p_customer_note': customerNote,
        'p_channel': runtimeChannel,
      },
    );
    } catch (e) {
      _noteWaitSuspension(e);
      rethrow;
    }
    return row is Map
        ? Map<String, dynamic>.from(row)
        : <String, dynamic>{};
  }

  Future<List<Map<String, dynamic>>> marketplaceMyOrders({
    int limit = 30,
  }) async {
    final row = await supabase.rpc(
      'marketplace_my_orders',
      params: {'p_limit': limit},
    );
    if (row is! List) return const [];
    return row
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  Future<Map<String, dynamic>> marketplaceOrderDetail(
    String orderId,
  ) async {
    final row = await supabase.rpc(
      'marketplace_order_detail',
      params: {'p_order_id': orderId},
    );
    return row is Map
        ? Map<String, dynamic>.from(row)
        : <String, dynamic>{};
  }

  Future<Map<String, dynamic>> marketplaceAcceptTransferOrder(String orderId) async {
    final row = await supabase.rpc('marketplace_merchant_accept_transfer',
      params: {'p_order_id': orderId});
    return row is Map ? Map<String,dynamic>.from(row) : <String,dynamic>{};
  }

  Future<Map<String, dynamic>> marketplaceSendOrderMessage({
    required String orderId,
    String? body,
    String? attachmentUrl,
    String messageType = 'text',
  }) async {
    final row = await supabase.rpc(
      'marketplace_send_order_message',
      params: {
        'p_order_id': orderId,
        'p_body': body,
        'p_attachment_url': attachmentUrl,
        'p_message_type': messageType,
      },
    );
    return row is Map
        ? Map<String, dynamic>.from(row)
        : <String, dynamic>{};
  }

  // ---- Pagos del restaurante (interruptor marketplace_merchant_payments_enabled) ----

  Map<String, dynamic> _asRpcMap(Object? row) =>
      row is Map ? Map<String, dynamic>.from(row) : <String, dynamic>{};

  /// Pagos del local. Si el servidor aún no tiene la función o falla, devuelve
  /// `feature_enabled=false` para que todo se vea como antes.
  Future<Map<String, dynamic>> marketplaceMerchantPaymentsGet(
      String merchantId) async {
    try {
      final row = await supabase.rpc('marketplace_merchant_payments_get',
          params: {'p_merchant_id': merchantId, 'p_channel': runtimeChannel});
      return _asRpcMap(row);
    } catch (_) {
      return <String, dynamic>{'feature_enabled': false};
    }
  }

  Future<void> marketplaceMerchantPaymentsSet({
    required String merchantId,
    required bool cashEnabled,
    required bool transferEnabled,
  }) async {
    await supabase.rpc('marketplace_merchant_payments_set', params: {
      'p_merchant_id': merchantId,
      'p_cash_enabled': cashEnabled,
      'p_transfer_enabled': transferEnabled,
      'p_channel': runtimeChannel,
    });
  }

  /// Estado de Mercado Pago del local. Nunca trae el token. Ante cualquier error:
  /// `available=false` (la tarjeta se oculta).
  Future<Map<String, dynamic>> marketplaceMerchantMpStatus(
      String merchantId) async {
    try {
      final row = await supabase.rpc('marketplace_merchant_mp_status',
          params: {'p_merchant_id': merchantId, 'p_channel': runtimeChannel});
      return _asRpcMap(row);
    } catch (_) {
      return <String, dynamic>{'feature_enabled': false, 'available': false};
    }
  }

  Future<Map<String, dynamic>> _merchantMpCall(
      String action, String merchantId, [Map<String, dynamic>? extra]) async {
    try {
      final response = await supabase.functions.invoke('merchant-mercadopago',
          body: {
            'action': action,
            'merchant_id': merchantId,
            'channel': runtimeChannel,
            ...?extra,
          });
      final data = _asRpcMap(response.data);
      if (data['error'] != null) {
        throw MerchantMpException(data['error'].toString());
      }
      return data;
    } on FunctionException catch (e) {
      final d = e.details;
      final msg = d is Map ? d['error']?.toString() : null;
      throw MerchantMpException(msg ?? 'No se pudo completar la acción.');
    }
  }

  /// Conecta (o cambia) la cuenta. El token solo viaja hacia la Edge; no se guarda en la app.
  Future<Map<String, dynamic>> marketplaceMerchantMpConnect(
          String merchantId, String accessToken) =>
      _merchantMpCall('connect', merchantId, {'access_token': accessToken});

  Future<void> marketplaceMerchantMpDisconnect(String merchantId) async {
    await _merchantMpCall('disconnect', merchantId);
  }

  Future<void> marketplaceMerchantBankAccountUpsert({
    required String merchantId,
    String? accountId,
    required String label,
    String? bankName,
    String? accountType,
    required String accountNumber,
    String? holderName,
    String? holderTaxId,
    String? email,
    bool active = true,
  }) async {
    await supabase.rpc('marketplace_merchant_bank_account_upsert', params: {
      'p_merchant_id': merchantId,
      'p_account_id': accountId,
      'p_label': label,
      'p_bank_name': bankName,
      'p_account_type': accountType,
      'p_account_number': accountNumber,
      'p_holder_name': holderName,
      'p_holder_tax_id': holderTaxId,
      'p_email': email,
      'p_active': active,
      'p_channel': runtimeChannel,
    });
  }

  Future<void> marketplaceMerchantBankAccountDelete(
      String merchantId, String accountId) async {
    await supabase.rpc('marketplace_merchant_bank_account_delete', params: {
      'p_merchant_id': merchantId,
      'p_account_id': accountId,
      'p_channel': runtimeChannel,
    });
  }

  Future<void> marketplaceMerchantQuickReplyUpsert({
    required String merchantId,
    String? replyId,
    required String body,
  }) async {
    await supabase.rpc('marketplace_merchant_quick_reply_upsert', params: {
      'p_merchant_id': merchantId,
      'p_reply_id': replyId,
      'p_body': body,
      'p_channel': runtimeChannel,
    });
  }

  Future<void> marketplaceMerchantQuickReplyDelete(
      String merchantId, String replyId) async {
    await supabase.rpc('marketplace_merchant_quick_reply_delete', params: {
      'p_merchant_id': merchantId,
      'p_reply_id': replyId,
      'p_channel': runtimeChannel,
    });
  }

  // ---- Editor de producto (mismo interruptor que Pagos) ----

  /// Producto completo con grupos y opciones. Si el interruptor está apagado o
  /// falla, devuelve `feature_enabled=false` y el portal usa el diálogo de siempre.
  Future<Map<String, dynamic>> marketplaceProductEditorGet(
      String merchantId, String? productId) async {
    try {
      final row = await supabase.rpc('marketplace_product_editor_get', params: {
        'p_merchant_id': merchantId,
        'p_product_id': productId,
        'p_channel': runtimeChannel,
      });
      return _asRpcMap(row);
    } catch (_) {
      return <String, dynamic>{'feature_enabled': false};
    }
  }

  Future<Map<String, dynamic>> marketplaceProductEditorSave({
    required String merchantId,
    String? productId,
    required String categoryId,
    required String name,
    required String description,
    required num price,
    required bool active,
    required String imageUrl,
    required bool isFeatured,
    num? promoPrice,
    DateTime? promoStart,
    DateTime? promoEnd,
    String? promoLabel,
  }) async {
    final row = await supabase.rpc('marketplace_product_editor_save', params: {
      'p_merchant_id': merchantId,
      'p_product_id': productId,
      'p_category_id': categoryId,
      'p_name': name,
      'p_description': description,
      'p_price': price,
      'p_active': active,
      'p_image_url': imageUrl,
      'p_is_featured': isFeatured,
      'p_promo_price': promoPrice,
      'p_promo_start_at': promoStart?.toUtc().toIso8601String(),
      'p_promo_end_at': promoEnd?.toUtc().toIso8601String(),
      // Vacío quita la etiqueta; null (no enviado) la deja como está.
      if (promoLabel != null) 'p_promo_label': promoLabel,
      'p_channel': runtimeChannel,
    });
    return _asRpcMap(row);
  }

  /// Guarda el grupo con todas sus opciones. Devuelve la lista de grupos al día.
  Future<Map<String, dynamic>> marketplaceProductEditorGroupUpsert({
    required String merchantId,
    required String productId,
    String? groupId,
    required String name,
    required bool required,
    required int min,
    required int max,
    required int free,
    required bool active,
    required List<Map<String, dynamic>> options,
  }) async {
    final row = await supabase
        .rpc('marketplace_product_editor_group_upsert', params: {
      'p_merchant_id': merchantId,
      'p_product_id': productId,
      'p_group_id': groupId,
      'p_name': name,
      'p_required': required,
      'p_min': min,
      'p_max': max,
      'p_free': free,
      'p_active': active,
      'p_options': options,
      'p_channel': runtimeChannel,
    });
    return _asRpcMap(row);
  }

  Future<Map<String, dynamic>> marketplaceProductEditorGroupDelete(
      String merchantId, String groupId) async {
    final row = await supabase
        .rpc('marketplace_product_editor_group_delete', params: {
      'p_merchant_id': merchantId,
      'p_group_id': groupId,
      'p_channel': runtimeChannel,
    });
    return _asRpcMap(row);
  }

  Future<Map<String, dynamic>> marketplaceProductEditorGroupsReorder(
      String merchantId, String productId, List<String> groupIds) async {
    final row = await supabase
        .rpc('marketplace_product_editor_groups_reorder', params: {
      'p_merchant_id': merchantId,
      'p_product_id': productId,
      'p_group_ids': groupIds,
      'p_channel': runtimeChannel,
    });
    return _asRpcMap(row);
  }

  Future<void> marketplaceProductEditorSetRecommended(
      String merchantId, String productId, List<String> ids) async {
    await supabase.rpc('marketplace_product_editor_set_recommended', params: {
      'p_merchant_id': merchantId,
      'p_product_id': productId,
      'p_recommended_ids': ids,
      'p_channel': runtimeChannel,
    });
  }

  /// Para el checkout antiguo: ¿algún producto exige elegir opciones?
  /// Si la consulta falla devuelve false (se conserva el comportamiento anterior).
  Future<bool> marketplaceProductsRequireOptions(List<String> productIds) async {
    try {
      final r = await supabase.rpc('marketplace_products_require_options',
          params: {'p_product_ids': productIds});
      return r == true;
    } catch (_) {
      return false;
    }
  }

  Future<Map<String, dynamic>> marketplaceMerchantSendBankAccount({
    required String orderId,
    required String accountId,
  }) async {
    final row = await supabase.rpc('marketplace_merchant_send_bank_account',
        params: {
          'p_order_id': orderId,
          'p_account_id': accountId,
          'p_channel': runtimeChannel,
        });
    return _asRpcMap(row);
  }

  Future<Map<String, dynamic>> marketplacePlusState() async {
    final row = await supabase.rpc(
      'marketplace_plus_state',
      params: {'p_channel': runtimeChannel},
    );
    return row is Map
        ? Map<String, dynamic>.from(row)
        : <String, dynamic>{};
  }

  Future<List<Map<String, dynamic>>> deliveryMyCoupons() async {
    final response = await supabase.rpc('delivery_my_coupons');
    if (response is! List) {
      throw StateError('No pudimos cargar tus cupones.');
    }
    return response.whereType<Map>()
        .map((value) => Map<String, dynamic>.from(value)).toList();
  }

  Future<Map<String, dynamic>> deliverySaveCoupon(String code) async {
    final response = await supabase.rpc('delivery_save_coupon',
        params: {'p_code': code.trim()});
    if (response is! Map) {
      throw StateError('No se pudo verificar el código.');
    }
    return Map<String, dynamic>.from(response);
  }

  Future<List<Map<String, dynamic>>> marketplaceMyMerchantAccess() async {
    final row = await supabase.rpc('marketplace_my_merchant_access');
    if (row is! List) return const [];
    return row
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  Future<List<Map<String, dynamic>>> marketplaceMerchantOrders(
    String merchantId, {
    int limit = 50,
  }) async {
    final row = await supabase.rpc(
      'marketplace_merchant_orders',
      params: {
        'p_merchant_id': merchantId,
        'p_limit': limit,
      },
    );
    if (row is! List) return const [];
    return row
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  Future<Map<String, dynamic>> marketplaceReviewTransfer({
    required String orderId,
    required bool approve,
    String? note,
  }) async {
    final row = await supabase.rpc(
      'marketplace_review_transfer',
      params: {
        'p_order_id': orderId,
        'p_approve': approve,
        'p_note': note,
      },
    );
    return row is Map
        ? Map<String, dynamic>.from(row)
        : <String, dynamic>{};
  }

  Future<Map<String, dynamic>> marketplaceSetOrderStatus({
    required String orderId,
    required String status,
  }) async {
    final row = await supabase.rpc(
      'marketplace_order_set_status',
      params: {
        'p_order_id': orderId,
        'p_status': status,
      },
    );
    return row is Map
        ? Map<String, dynamic>.from(row)
        : <String, dynamic>{};
  }

  /// Cuenta del pedido con el local. Falla en abierto: ante cualquier error
  /// (por ejemplo, migración aún sin aplicar) devuelve `applies: false`.
  Future<Map<String, dynamic>> marketplaceOrderSettlementView(
      String orderId) async {
    try {
      final row = await supabase.rpc(
        'marketplace_order_settlement_view',
        params: {'p_order_id': orderId},
      );
      return row is Map
          ? Map<String, dynamic>.from(row)
          : <String, dynamic>{'applies': false};
    } catch (_) {
      return <String, dynamic>{'applies': false};
    }
  }

  /// ¿El local puede cambiar cómo se paga este pedido? Falla en abierto: ante cualquier error devuelve `applies: false`
  /// (interruptor apagado o migración aún sin aplicar).
  Future<Map<String, dynamic>> marketplaceOrderReleaseState(
      String orderId) async {
    try {
      final row = await supabase.rpc(
        'marketplace_order_release_state_v1',
        params: {'p_order_id': orderId},
      );
      return row is Map
          ? Map<String, dynamic>.from(row)
          : <String, dynamic>{'applies': false};
    } catch (_) {
      return <String, dynamic>{'applies': false};
    }
  }

  /// Motivo por el que el repartidor todavía no puede marcar «Llegué» (está
  /// lejos), o `null` si puede. Falla en abierto: al recoger y al entregar el
  /// servidor lo vuelve a comprobar.
  Future<String?> deliveryArrivalBlock(String deliveryId,
      {required bool pickup}) async {
    try {
      final row = await supabase.rpc(
        'driver_delivery_arrival_v1',
        params: {
          'p_delivery_id': deliveryId,
          'p_step': pickup ? 'pickup' : 'dropoff',
        },
      );
      return row is Map && row['ok'] == false
          ? row['message']?.toString()
          : null;
    } catch (_) {
      return null;
    }
  }

  /// El local acepta el pedido (apaga la alarma).
  Future<void> marketplaceMerchantAcceptOrder(String orderId) async {
    await supabase.rpc('marketplace_merchant_accept_order_v1',
        params: {'p_order_id': orderId});
  }

  /// El cliente cancela su pedido mientras el local no lo acepte.
  Future<void> marketplaceCustomerCancelOrder(String orderId) async {
    await supabase.rpc('marketplace_customer_cancel_order_v1',
        params: {'p_order_id': orderId});
  }

  /// El local cancela el pedido; el cliente ve el motivo.
  /// [refund] es `yes` o `no` cuando se preguntó al local. Devuelve el estado de
  /// la devolución automática, o `null` si no aplica.
  Future<String?> marketplaceMerchantCancelOrder({
    required String orderId,
    required String reason,
    String? refund,
  }) async {
    final row = await supabase.rpc('marketplace_merchant_cancel_order_v1',
        params: {
          'p_order_id': orderId,
          'p_reason': reason,
          if (refund != null) 'p_refund': refund,
        });
    return row is Map ? row['refund_status']?.toString() : null;
  }

  /// Devolución de un pedido: `{auto, ask, status, error}`.
  Future<Map<String, dynamic>> marketplaceOrderRefundView(String orderId) async {
    final row = await supabase.rpc('marketplace_order_refund_view_v1',
        params: {'p_order_id': orderId});
    return Map<String, dynamic>.from(row as Map);
  }

  /// Asignación automática (verdadero) o manual del local.
  Future<void> marketplaceMerchantSetAutoAssign(
      String merchantId, bool on) async {
    await supabase.rpc('marketplace_merchant_set_auto_assign_v1', params: {
      'p_merchant_id': merchantId,
      'p_on': on,
      'p_channel': runtimeChannel,
    });
  }

  /// Cambia el pago del pedido antes del retiro: `cash` o `transfer`.
  Future<Map<String, dynamic>> marketplaceMerchantChangePayment({
    required String orderId,
    required String method,
  }) async {
    final row = await supabase.rpc(
      'marketplace_merchant_change_payment_v1',
      params: {'p_order_id': orderId, 'p_method': method},
    );
    return row is Map
        ? Map<String, dynamic>.from(row)
        : <String, dynamic>{};
  }

  Future<Map<String, dynamic>> marketplaceDriverSettlementCheck({
    required String orderId,
    required String kind,
    required bool ok,
  }) async {
    final row = await supabase.rpc(
      'marketplace_driver_settlement_check',
      params: {'p_order_id': orderId, 'p_kind': kind, 'p_ok': ok},
    );
    return row is Map
        ? Map<String, dynamic>.from(row)
        : <String, dynamic>{};
  }

  /// ¿Esta cuenta debe verificar su teléfono por SMS? Falla en abierto:
  /// ante cualquier error nunca se bloquea a la persona.
  Future<Map<String, dynamic>> phoneSignupVerification() async {
    try {
      final value = await supabase.rpc('phone_signup_verification_v1');
      return value is Map
          ? Map<String, dynamic>.from(value)
          : <String, dynamic>{'required': false};
    } catch (_) {
      return <String, dynamic>{'required': false};
    }
  }

  /// Llama a phone-otp (acción «send» o «verify»). Devuelve siempre un mapa
  /// con `ok` y, si falló, `code` y `message` en español.
  Future<Map<String, dynamic>> phoneOtp(
    String action, {
    required String phone,
    String? code,
  }) async {
    try {
      final response = await supabase.functions.invoke(
        'phone-otp',
        body: {
          'action': action,
          'phone': phone,
          if (code != null) 'code': code,
        },
      );
      final row = response.data;
      return row is Map
          ? Map<String, dynamic>.from(row)
          : <String, dynamic>{'ok': false, 'message': 'Respuesta inválida'};
    } on FunctionException catch (e) {
      final details = e.details;
      if (details is Map) return Map<String, dynamic>.from(details);
      return <String, dynamic>{
        'ok': false,
        'message': 'No se pudo completar la verificación',
      };
    } catch (_) {
      return <String, dynamic>{
        'ok': false,
        'message': 'Revisa tu conexión e inténtalo de nuevo',
      };
    }
  }

  Future<Map<String, dynamic>> marketplaceCreateOnlinePayment(
    String orderId,
  ) async {
    final response = await supabase.functions.invoke(
      'marketplace-payments',
      body: {
        'action': 'order_create',
        'order_id': orderId,
        // Menú propio: el regreso del pago vuelve a ese menú.
        if (activeLocalStoreSlug != null) 'local_slug': activeLocalStoreSlug,
      },
    );
    final row = response.data;
    return row is Map
        ? Map<String, dynamic>.from(row)
        : <String, dynamic>{};
  }

  Future<Map<String, dynamic>> marketplaceVerifyOnlinePayment(
    String orderId,
  ) async {
    final response = await supabase.functions.invoke(
      'marketplace-payments',
      body: {'action': 'order_verify', 'order_id': orderId},
    );
    final row = response.data;
    return row is Map
        ? Map<String, dynamic>.from(row)
        : <String, dynamic>{};
  }

  Future<Map<String, dynamic>> marketplaceGlobalQrAction({
    required String orderId,
    required String action,
  }) async {
    if (!const {'create', 'verify', 'cancel', 'simulate'}.contains(action)) {
      throw ArgumentError.value(action, 'action');
    }
    final response = await supabase.functions.invoke(
      'marketplace-payments',
      body: {
        'action': 'global_qr_$action',
        'order_id': orderId,
      },
    );
    final row = response.data;
    return row is Map
        ? Map<String, dynamic>.from(row)
        : <String, dynamic>{};
  }

  Future<Map<String, dynamic>> marketplaceCreatePlusPayment(
    String planId,
  ) async {
    final response = await supabase.functions.invoke(
      'marketplace-payments',
      body: {'action': 'plus_create', 'plan_id': planId},
    );
    final row = response.data;
    return row is Map
        ? Map<String, dynamic>.from(row)
        : <String, dynamic>{};
  }

  Future<Map<String, dynamic>> marketplaceVerifyPlusPayment(
    String paymentId,
  ) async {
    final response = await supabase.functions.invoke(
      'marketplace-payments',
      body: {'action': 'plus_verify', 'payment_id': paymentId},
    );
    final row = response.data;
    return row is Map
        ? Map<String, dynamic>.from(row)
        : <String, dynamic>{};
  }

  // La limpieza de ofertas vencidas la hace ahora una tarea programada en el
  // servidor (cada minuto). El cliente ya no la llama desde el inicio.
  /// «Varios mototaxis»: solicitud de viaje que la pantalla principal debe
  /// mostrar primero (el original o un taxista extra). Null = el de siempre.
  static String? focusedRideRequestId;

  /// Avisa que puede haber cambiado la suspensión por cancelar tras aceptar esperar.
  static final ValueNotifier<int> waitSuspensionSignal = ValueNotifier<int>(0);
  static void _noteWaitSuspension(Object error) {
    if (isWaitSuspensionError(error)) waitSuspensionSignal.value++;
  }

  static bool isWaitSuspensionError(Object error) =>
      error.toString().contains('aceptar esperar al conductor');

  /// «Sí, lo espero»: el servidor mide la distancia y guarda la aceptación.
  Future<Map<String, dynamic>> farDriverOfferAck(String offerId) async {
    final row = await supabase
        .rpc('far_driver_offer_ack_v1', params: {'p_offer_id': offerId});
    return row is Map ? Map<String, dynamic>.from(row) : <String, dynamic>{};
  }

  /// ¿Cancelar este viaje suspende la cuenta?
  Future<Map<String, dynamic>> farDriverCancelNotice(String tripId) async {
    final row = await supabase
        .rpc('far_driver_cancel_notice_v1', params: {'p_trip_id': tripId});
    return row is Map ? Map<String, dynamic>.from(row) : <String, dynamic>{};
  }

  /// Precio fijo lejano, «Sí, voy a ir»: el servidor mide y guarda la aceptación.
  Future<void> farPickupAck(String rideRequestId) async {
    await supabase.rpc('far_pickup_ack_v1',
        params: {'p_ride_request_id': rideRequestId});
  }

  /// ¿Cancelar este viaje deja inactivo al conductor?
  Future<Map<String, dynamic>> farPickupCancelNotice(String tripId) async {
    final row = await supabase
        .rpc('far_pickup_cancel_notice_v1', params: {'p_trip_id': tripId});
    return row is Map ? Map<String, dynamic>.from(row) : <String, dynamic>{};
  }

  Future<Map<String, dynamic>> myFarPickupSuspension() async {
    final row = await supabase.rpc('my_far_pickup_suspension_v1');
    return row is Map ? Map<String, dynamic>.from(row) : <String, dynamic>{};
  }

  Future<Map<String, dynamic>> myWaitSuspension() async {
    final row = await supabase.rpc('my_wait_suspension_v1');
    return row is Map ? Map<String, dynamic>.from(row) : <String, dynamic>{};
  }

  static void setFocusedRideRequest(String? id) {
    focusedRideRequestId = id;
    _preloadedPassengerUserId = null;
    _preloadedPassengerHomeState = null;
  }

  Future<Map<String, dynamic>> _fetchPassengerHomeState() async {
    final focus = focusedRideRequestId;
    final row = await supabase.rpc(
      'passenger_home_state_v2',
      params: {
        'p_channel': runtimeChannel,
        if (focus != null) 'p_focus_ride_request_id': focus,
      },
    );
    return Map<String, dynamic>.from(row as Map);
  }

  /// Descarta el estado precargado en memoria de la cuenta anterior.
  static void forgetPreloadedPassengerState() {
    ExpressParcelWording.forget();
    focusedRideRequestId = null;
    _preloadedPassengerUserId = null;
    _preloadedPassengerHomeState = null;
  }

  Future<Map<String, dynamic>> preloadPassengerHomeState() async {
    final state = await _fetchPassengerHomeState();
    _preloadedPassengerUserId = userId;
    _preloadedPassengerHomeState = Map<String, dynamic>.from(state);
    return state;
  }

  Future<Map<String, dynamic>?> passengerActiveTripLiveState() async {
    final focus = focusedRideRequestId;
    final row = await supabase.rpc(
      'passenger_active_trip_live_state_v2',
      params: {
        'p_channel': runtimeChannel,
        if (focus != null) 'p_focus_ride_request_id': focus,
      },
    );
    if (row is Map) return Map<String, dynamic>.from(row);
    return null;
  }

  Future<String> createTripShareLink(String tripId) async {
    final row = await supabase.rpc(
      'create_trip_share_link',
      params: {
        'p_trip_id': tripId,
        'p_channel': runtimeChannel,
      },
    );

    if (row is! Map) {
      throw StateError('No se pudo crear el enlace del viaje.');
    }

    final token = row['token']?.toString().trim();
    if (token == null || token.isEmpty) {
      throw StateError('El enlace del viaje no devolvió un token válido.');
    }

    return Uri.https(
      'expressviajes.online',
      '/',
      {'trip_share': token},
    ).toString();
  }

  Future<bool> acknowledgeDriverWaiting(String tripId) async {
    final result = await supabase.rpc(
      'acknowledge_driver_waiting',
      params: {'p_trip_id': tripId},
    );
    return result == true;
  }

  Future<Map<String, dynamic>> passengerHomeState() async {
    if (_preloadedPassengerUserId == userId &&
        _preloadedPassengerHomeState != null) {
      final state =
          Map<String, dynamic>.from(_preloadedPassengerHomeState!);
      _preloadedPassengerHomeState = null;
      _preloadedPassengerUserId = null;
      return state;
    }
    return _fetchPassengerHomeState();
  }

  Future<Map<String, dynamic>> passengerLiveOfferState() async {
    final focus = focusedRideRequestId;
    final row = await supabase.rpc(
      'passenger_live_offer_state_v2',
      params: {
        'p_channel': runtimeChannel,
        if (focus != null) 'p_focus_ride_request_id': focus,
      },
    );
    return Map<String, dynamic>.from(row as Map);
  }

  Stream<List<Map<String, dynamic>>> watchRideOffers(
    String rideRequestId,
  ) {
    return supabase
        .from('driver_offers')
        .stream(primaryKey: ['id'])
        .eq('ride_request_id', rideRequestId)
        .eq('channel', runtimeChannel)
        .map(
          (rows) => uniqueLiveRows(rows)
              .map((row) => Map<String, dynamic>.from(row))
              .toList(),
        );
  }

  Future<int> rideRequestViewCount(String rideRequestId) async {
    final value = await supabase.rpc(
      'ride_request_view_count',
      params: {'p_ride_request_id': rideRequestId},
    );
    return (value as num?)?.toInt() ?? 0;
  }

  Future<List<Map<String, dynamic>>> rideRequestViewers(
    String rideRequestId,
  ) async {
    final row = await supabase.rpc(
      'ride_request_viewers',
      params: {'p_ride_request_id': rideRequestId},
    );
    if (row is! List) return const [];
    return row
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  Future<void> markRideRequestsViewed(List<String> rideRequestIds) async {
    if (rideRequestIds.isEmpty) return;
    await supabase.rpc(
      'mark_ride_requests_viewed',
      params: {'p_ride_request_ids': rideRequestIds},
    );
  }

  Future<Set<String>> myViewedRideRequestIds() async {
    final row = await supabase.rpc('my_viewed_ride_request_ids');
    if (row is! List) return <String>{};
    return row
        .map((value) => value?.toString())
        .whereType<String>()
        .where((value) => value.isNotEmpty)
        .toSet();
  }

  /// Regla de ajuste del pasajero para una solicitud activa: moneda, paso y
  /// oferta confirmada. Devuelve null si el backend aún no la expone; el
  /// panel entonces usa su respaldo local por moneda.
  Future<Map<String, dynamic>?> passengerSearchFareRule(
    String rideRequestId,
  ) async {
    try {
      final row = await supabase.rpc(
        'passenger_search_fare_rule',
        params: {'p_ride_request_id': rideRequestId},
      );
      if (row is Map) return Map<String, dynamic>.from(row);
    } catch (_) {
      // Sin regla del servidor: el respaldo local evita bloquear «Subir».
    }
    return null;
  }

  /// Preferencias de llamada del usuario actual: sobreposición de pantalla,
  /// llamadas por internet y permiso para mostrar su número en el plan B.
  Future<Map<String, dynamic>> myCallPreferences() async {
    final row = await supabase
        .from('user_call_preferences')
        .select('overlay_enabled, internet_calls_enabled, share_phone_for_calls')
        .eq('user_id', userId)
        .maybeSingle();
    return row == null
        ? <String, dynamic>{
            'overlay_enabled': false,
            'internet_calls_enabled': false,
            'share_phone_for_calls': false,
          }
        : Map<String, dynamic>.from(row);
  }

  Future<Map<String, dynamic>> setMyCallPreferences({
    required bool overlayEnabled,
    required bool internetCallsEnabled,
    required bool sharePhoneForCalls,
  }) async {
    final row = await supabase.rpc(
      'set_my_call_preferences',
      params: {
        'p_overlay': overlayEnabled,
        'p_internet': internetCallsEnabled,
        'p_share_phone': sharePhoneForCalls,
      },
    );
    return row is Map ? Map<String, dynamic>.from(row) : <String, dynamic>{};
  }

  /// Guarda por token si la barra de ofertas es efectiva en este dispositivo
  /// (permiso de superposición AND opción activa). El servidor sella la hora de
  /// comprobación. Si la migración aún no existe, falla y se ignora.
  Future<bool> setPushTokenOverlayState({
    required String token,
    required bool enabled,
  }) async {
    final result = await supabase.rpc(
      'set_push_token_overlay_state',
      params: {'p_token': token, 'p_enabled': enabled},
    );
    return result == true;
  }

  /// Reporta si la app está dentro (true) o fuera (false) de primer plano.
  Future<void> setMyPresence({required bool foreground}) async {
    await supabase.rpc(
      'set_my_presence',
      params: {'p_foreground': foreground},
    );
  }

  /// Ruta de llamada con la contraparte del viaje activo: 'internet' (primer
  /// paso), 'phone' (plan B, con su número solo si lo permitió) o
  /// 'unavailable' con un motivo para ofrecer el chat.
  Future<Map<String, dynamic>> callRouteForCounterpart(String counterpartId) async {
    final row = await supabase.rpc(
      'call_route_for_counterpart',
      params: {'p_counterpart_id': counterpartId},
    );
    return row is Map
        ? Map<String, dynamic>.from(row)
        : <String, dynamic>{'route': 'unavailable', 'reason': 'unknown'};
  }

  Future<Map<String, dynamic>> renewRideRequest(
    String rideRequestId, {
    num? proposedFare,
  }) async {
    final row = await supabase.rpc(
      'renew_ride_request',
      params: {
        'p_ride_request_id': rideRequestId,
        'p_proposed_fare': proposedFare,
      },
    );
    return Map<String, dynamic>.from(row as Map);
  }

  Future<List<Map<String, dynamic>>> nearbyOnlineDriverMarkers({
    required double latitude,
    required double longitude,
    double radiusKm = 5,
    String? vehicleType,
  }) async {
    final row = await supabase.rpc(
      'nearby_online_driver_markers',
      params: {
        'p_lat': latitude,
        'p_lng': longitude,
        'p_radius_km': radiusKm,
        'p_vehicle_type': vehicleType,
      },
    );
    if (row is! List) return const [];
    return row
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  Future<void> declineRideOffer(String offerId) async {
    await supabase.rpc(
      'decline_ride_offer',
      params: {'p_offer_id': offerId},
    );
  }

  Future<Map<String, dynamic>> quoteFare({
    required String serviceKey,
    required num distanceKm,
    required num durationMinutes,
    double? pickupLatitude,
    double? pickupLongitude,
    bool previewDemand = false,
  }) async {
    final row = await supabase.rpc(
      'dynamic_pricing_quote',
      params: {
        'p_service_key': serviceKey,
        'p_distance_km': distanceKm,
        'p_duration_minutes': durationMinutes,
        'p_pickup_lat': pickupLatitude,
        'p_pickup_lng': pickupLongitude,
        'p_preview': previewDemand,
      },
    );
    return Map<String, dynamic>.from(row as Map);
  }

  Future<bool> ratingAlreadyExists({
    String? tripId,
    String? deliveryId,
  }) async {
    if ((tripId == null || tripId.isEmpty) &&
        (deliveryId == null || deliveryId.isEmpty)) {
      return false;
    }

    dynamic query = supabase
        .from('ratings')
        .select('id')
        .eq('from_user_id', userId);

    if (tripId != null && tripId.isNotEmpty) {
      query = query.eq('trip_id', tripId);
    } else if (deliveryId != null && deliveryId.isNotEmpty) {
      query = query.eq('delivery_id', deliveryId);
    }

    final row = await query.limit(1).maybeSingle();
    return row != null;
  }

  /// Servicio terminado sin calificar, según el papel de la cuenta: lo que hizo
  /// como conductor o lo que pidió como cliente.
  Future<Map<String, dynamic>?> pendingRatingService(
      {required bool asDriver}) async {
    try {
      try {
        final settings = await appSettings();
        if (settings['ratings_enabled'] == false) return null;
      } catch (_) {
        // Si la configuración no responde, intentamos leer la calificación
        // pendiente; una falla posterior también se maneja de forma segura.
      }

      final row = await supabase.rpc(
        'pending_rating_service_v2',
        params: {'p_as_driver': asDriver},
      );
      if (row == null) return null;
      final pending = Map<String, dynamic>.from(row as Map);

      // Durante pruebas una misma cuenta puede alternar Pasajero/Conductor.
      // No se debe intentar calificar a la propia cuenta porque RLS lo prohíbe.
      if (pending['to_user_id']?.toString() == userId) return null;

      // Defensa adicional contra estados/cachés antiguos: si la calificación ya
      // existe, nunca volvemos a mostrar la tarjeta pendiente.
      final kind = pending['kind']?.toString();
      final id = pending['id']?.toString();
      if (id != null &&
          await ratingAlreadyExists(
            tripId: kind == 'trip' ? id : null,
            deliveryId: kind == 'delivery' ? id : null,
          )) {
        return null;
      }

      return pending;
    } catch (error) {
      // La tarjeta de calificación es secundaria. Una pérdida de red o un
      // backend temporalmente no disponible nunca debe romper el Home ni
      // escalar al handler global como FATAL_RUNTIME.
      await AppErrorReporter.warning(
        'No se pudo consultar la calificación pendiente; se omite temporalmente.',
        source: 'pending_rating_service',
        screen: 'home',
        eventName: 'PENDING_RATING_UNAVAILABLE',
        context: {'error_type': error.runtimeType.toString()},
      );
      return null;
    }
  }


  Future<Map<String, dynamic>?> myUser({bool forceRefresh = false}) async {
    if (!forceRefresh &&
        _myUserMemory != null &&
        _memoryFresh(_myUserMemoryAt, const Duration(seconds: 30))) {
      return Map<String, dynamic>.from(_myUserMemory!);
    }

    final row = await supabase
        .from('users')
        .select()
        .eq('id', userId)
        .maybeSingle();
    if (row != null) {
      final value = Map<String, dynamic>.from(row);
      _myUserMemory = value;
      _myUserMemoryAt = DateTime.now().toUtc();
      return Map<String, dynamic>.from(value);
    }

    final repaired = await supabase.rpc('ensure_my_profile');
    if (repaired == null) return null;
    final value = Map<String, dynamic>.from(repaired as Map);
    _myUserMemory = value;
    _myUserMemoryAt = DateTime.now().toUtc();
    return Map<String, dynamic>.from(value);
  }

  Future<Map<String, dynamic>?> userById(String id) async {
    final row = await supabase
        .from('users')
        .select('id,full_name,phone,avatar_url,active_mode')
        .eq('id', id)
        .maybeSingle();
    return row == null ? null : Map<String, dynamic>.from(row);
  }

  /// Nombres de varios usuarios a la vez, por id. Vacío si falla.
  Future<Map<String, String>> userNames(List<String> ids) async {
    if (ids.isEmpty) return const {};
    try {
      final rows = await supabase
          .from('users')
          .select('id,full_name')
          .inFilter('id', ids);
      return {
        for (final row in rows)
          if ((row['full_name']?.toString().trim() ?? '').isNotEmpty)
            row['id'].toString(): row['full_name'].toString().trim(),
      };
    } catch (_) {
      return const {};
    }
  }

  Future<Map<String, dynamic>?> driverProfileById(String id) async {
    final row = await supabase.rpc(
      'driver_profile_for_viewer',
      params: {'p_driver_id': id},
    );
    if (row == null) return null;
    return Map<String, dynamic>.from(row as Map);
  }

  /// Guarda nombre/teléfono/foto. Un conductor aprobado no edita estos datos
  /// directamente: se envía una solicitud que la administración aprueba.
  /// Devuelve `true` si el cambio se aplicó y `false` si quedó pendiente de aprobación.
  /// ¿Ese teléfono ya pertenece a otra cuenta? Falla en abierto: el servidor
  /// vuelve a comprobarlo al guardar.
  Future<bool> phoneIsRegistered(String phone) async {
    try {
      final value = await supabase
          .rpc('phone_is_registered_v1', params: {'p_phone': phone});
      return value == true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> updateProfile({
    String? fullName,
    String? phone,
    String? avatarUrl,
  }) async {
    if (phone != null && await phoneIsRegistered(phone)) {
      throw const PhoneAlreadyRegisteredException();
    }
    try {
      return await _updateProfileUnchecked(
        fullName: fullName,
        phone: phone,
        avatarUrl: avatarUrl,
      );
    } on PostgrestException catch (e) {
      if (e.code == '23505' ||
          (e.hint ?? '') == 'phone_already_registered' ||
          e.message.contains('ya está registrado')) {
        throw const PhoneAlreadyRegisteredException();
      }
      rethrow;
    }
  }

  Future<bool> _updateProfileUnchecked({
    String? fullName,
    String? phone,
    String? avatarUrl,
  }) async {
    if (await _isApprovedDriver()) {
      final current = await myUser(forceRefresh: true);
      var sent = false;
      // Primer teléfono de la cuenta: se guarda directo (no hay dato previo que proteger).
      if (phone != null && (current?['phone']?.toString() ?? '').isEmpty) {
        await supabase.from('users').update({
          'phone': phone,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        }).eq('id', userId);
        _myUserMemory = null;
        _myUserMemoryAt = null;
        phone = null;
      }
      if (fullName != null && fullName != (current?['full_name'] ?? '')) {
        if (!await requestDriverNameChange(fullName)) sent = true;
      }
      if (phone != null && phone != (current?['phone'] ?? '')) {
        await requestDriverProfileChange('phone', value: phone);
        sent = true;
      }
      return !sent;
    }
    await supabase.from('users').update({
      if (fullName != null) 'full_name': fullName,
      if (phone != null) 'phone': phone,
      if (avatarUrl != null) 'avatar_url': avatarUrl,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }).eq('id', userId);
    _myUserMemory = null;
    _myUserMemoryAt = null;
    return true;
  }

  /// ¿La cuenta es de un conductor aprobado? (cambia el perfil con revisión).
  Future<bool> isApprovedDriverAccount() => _isApprovedDriver();

  Future<bool> _isApprovedDriver() async {
    final row = await supabase
        .from('driver_profiles')
        .select('approval_status')
        .eq('id', userId)
        .maybeSingle();
    return row?['approval_status']?.toString() == 'approved';
  }

  /// Pide el cambio de nombre. Devuelve `true` si coincidió con el carnet y ya
  /// quedó aplicado; si no, lo revisa la administración.
  Future<bool> requestDriverNameChange(String name) async {
    final row = await supabase.rpc('driver_request_profile_change_v1', params: {
      'p_kind': 'name',
      'p_value': name,
      'p_photo_path': null,
    });
    try {
      final response = await supabase.functions.invoke(
        'document-review-run',
        body: {'name_change': (row as Map)['id']},
      ).timeout(const Duration(seconds: 10));
      final data = response.data;
      if (data is! Map || data['approved'] != true) return false;
    } catch (_) {
      return false;
    }
    _myUserMemory = null;
    _myUserMemoryAt = null;
    return true;
  }

  Future<void> requestDriverProfileChange(
    String kind, {
    String? value,
    String? photoPath,
  }) async {
    await supabase.rpc('driver_request_profile_change_v1', params: {
      'p_kind': kind,
      'p_value': value,
      'p_photo_path': photoPath,
    });
  }

  /// Sube la foto nueva a la carpeta privada del conductor. Devuelve `true` si
  /// se está verificando sola (sigue trabajando con la actual); si no, queda
  /// enviada a revisión.
  Future<bool> requestDriverPhotoChange(
    Uint8List bytes,
    String ext,
    String contentType,
  ) async {
    final path =
        '$userId/profile-change/${DateTime.now().millisecondsSinceEpoch}.$ext';
    await supabase.storage.from('driver-onboarding').uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(contentType: contentType, cacheControl: '0'),
        );
    final verdict = await checkDriverPhoto(path);
    if (!verdict.accepted) throw DriverPhotoRejected(verdict.message);
    final renewal = await supabase.rpc(
      'start_my_driver_photo_renewal_v1',
      params: {'p_profile_photo_path': path},
    );
    if (renewal is Map && renewal['auto_verification'] == true) return true;
    await requestDriverProfileChange('photo', photoPath: path);
    return false;
  }

  Future<List<Map<String, dynamic>>> myProfileChangeRequests() async {
    final value = await supabase.rpc('my_driver_profile_change_requests_v1');
    if (value is! List) return const [];
    return value
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  // QR de pago del conductor: bucket privado driver-payment-qr, carpeta propia.
  Future<String?> myPaymentQrPath() async {
    final row = await supabase
        .from('driver_profiles')
        .select('payment_qr_path')
        .eq('id', userId)
        .maybeSingle();
    final path = row?['payment_qr_path']?.toString().trim() ?? '';
    return path.isEmpty ? null : path;
  }

  Future<String> uploadDriverPaymentQr(
    Uint8List bytes,
    String ext,
    String contentType,
  ) async {
    final path = '$userId/qr/${DateTime.now().millisecondsSinceEpoch}.$ext';
    await supabase.storage.from('driver-payment-qr').uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(contentType: contentType, cacheControl: '0'),
        );
    return path;
  }

  Future<void> setMyPaymentQrPath(String? path) async {
    await supabase.rpc('set_my_payment_qr_path', params: {'p_path': path});
  }

  /// El conductor avisa del cobro al tocar "Completar viaje" (pago con QR).
  Future<void> requestTripPayment(String tripId) async {
    await supabase.rpc('request_trip_payment', params: {'p_trip_id': tripId});
  }

  Future<Uint8List> downloadDriverPaymentQr(String path) =>
      supabase.storage.from('driver-payment-qr').download(path);

  Future<void> removeDriverPaymentQrObject(String path) async {
    await supabase.storage.from('driver-payment-qr').remove([path]);
  }

  Future<List<Map<String, dynamic>>> myRidePaymentMethods() async {
    final value = await supabase.rpc(
      'my_ride_payment_methods',
      params: {'p_channel': runtimeChannel},
    );
    if (value is! List) return const <Map<String, dynamic>>[];
    return value
        .whereType<Map>()
        .map((row) => Map<String, dynamic>.from(row))
        .toList();
  }

  Future<void> setPreferredRidePaymentMethod(String method) async {
    await supabase.rpc(
      'set_my_preferred_ride_payment_method',
      params: {
        'p_method': method,
        'p_channel': runtimeChannel,
      },
    );
    _myUserMemory = null;
    _myUserMemoryAt = null;
  }

  Future<void> setDriverPaymentMethods(List<String> methods) async {
    await supabase.rpc(
      'set_my_driver_payment_methods',
      params: {
        'p_methods': methods,
        'p_channel': runtimeChannel,
      },
    );
  }

  Future<void> setActiveMode(String mode) async {
    await supabase.from('users').update({
      'active_mode': mode,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }).eq('id', userId);
    _myUserMemory = null;
    _myUserMemoryAt = null;
    await markModeChosen();
  }

  /// Marca que la persona ya eligió modo. Nunca bloquea: si falla, sigue.
  Future<void> markModeChosen() async {
    try {
      await supabase.rpc('mark_mode_chosen_v1');
      _myUserMemory = null;
      _myUserMemoryAt = null;
    } catch (_) {}
  }

  Future<Map<String, dynamic>?> myDriverProfile({
    bool forceRefresh = false,
  }) async {
    // approval_status / online_status / ubicación operativa son datos dinámicos.
    // Nunca se sirven desde caché: el backend es la fuente de verdad.
    final row = await supabase
        .from('driver_profiles')
        .select()
        .eq('id', userId)
        .maybeSingle();
    if (row == null) return null;
    return Map<String, dynamic>.from(row);
  }

  /// ¿Esta persona puede ser conductor? Con el registro de su ciudad apagado, solo quien ya lo es
  /// o a quien registró el administrador. Sin respuesta del servidor, no.
  Future<bool> canBecomeDriver() async {
    try {
      final value = await supabase
          .rpc('my_driver_signup_state_v1')
          .timeout(const Duration(seconds: 8));
      return value is Map && value['allowed'] == true;
    } catch (_) {
      return false;
    }
  }

  Future<Map<String, dynamic>> ensureDriverProfile() async {
    final current = await myDriverProfile();
    if (current != null) return current;
    final row = await supabase.from('driver_profiles').insert({
      'id': userId,
      'approval_status': 'pending',
      'online_status': 'offline',
    }).select().single();
    final value = Map<String, dynamic>.from(row);
    _myDriverProfileMemory = value;
    return Map<String, dynamic>.from(value);
  }

  Future<void> setDriverOnline(bool online) async {
    final profile = await ensureDriverProfile();
    if (profile['approval_status'] != 'approved') {
      throw StateError('Tu perfil de conductor todavía está pendiente de aprobación.');
    }

    if (online) {
      final trips = await myTrips(limit: 100);
      final hasActiveTrip = trips.any((row) {
        if (row['driver_id']?.toString() != userId) return false;
        final status = row['status']?.toString();
        return status != 'completed' && status != 'cancelled';
      });

      var hasActiveDelivery = false;
      if (!hasActiveTrip) {
        final deliveries = await myDeliveries(limit: 100);
        hasActiveDelivery = deliveries.any((row) {
          if (row['courier_id']?.toString() != userId) return false;
          final status = row['status']?.toString();
          return status != 'delivered' && status != 'cancelled';
        });
      }

      if (hasActiveTrip || hasActiveDelivery) {
        throw StateError(
          'No puedes ponerte en línea mientras tienes un servicio activo. '
          'Finaliza el viaje o delivery primero.',
        );
      }
    }

    await supabase.from('driver_profiles').update({
      'online_status': online ? 'online' : 'offline',
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }).eq('id', userId);
    _myDriverProfileMemory = null;
  }

  Future<void> updateDriverDetails({
    String? licenseNumber,
    String? vehicleSummary,
    String? city,
    double? latitude,
    double? longitude,
    double? headingDegrees,
  }) async {
    // El tracking GPS solo se inicia después de que _DriverMapHomeState cargó
    // un perfil existente/aprobado. Evitamos releer driver_profiles antes de
    // cada coordenada: esa lectura duplicaba el tráfico y los logs de gateway.
    final changesProfileMetadata =
        licenseNumber != null || vehicleSummary != null || city != null;
    if (changesProfileMetadata) {
      await ensureDriverProfile();
    }
    await supabase.from('driver_profiles').update({
      if (licenseNumber != null) 'license_number': licenseNumber,
      if (vehicleSummary != null) 'vehicle_summary': vehicleSummary,
      if (city != null) 'city': city,
      if (latitude != null) 'latitude': latitude,
      if (longitude != null) 'longitude': longitude,
      if (headingDegrees != null) 'heading_degrees': headingDegrees,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }).eq('id', userId);

    if (_myDriverProfileMemory != null) {
      final updated = Map<String, dynamic>.from(_myDriverProfileMemory!);
      if (licenseNumber != null) updated['license_number'] = licenseNumber;
      if (vehicleSummary != null) updated['vehicle_summary'] = vehicleSummary;
      if (city != null) updated['city'] = city;
      if (latitude != null) updated['latitude'] = latitude;
      if (longitude != null) updated['longitude'] = longitude;
      if (headingDegrees != null) updated['heading_degrees'] = headingDegrees;
      updated['updated_at'] = DateTime.now().toUtc().toIso8601String();
      _myDriverProfileMemory = updated;
    }
  }

  /// Zonas del mapa de calor con su intensidad (0 a 1), del entorno de la cuenta.
  Future<Map<String, dynamic>> driverHeatGlow() async {
    final result = await supabase.rpc(
      'my_driver_heat_glow_v1',
      params: {'p_channel': runtimeChannel},
    );
    return result is Map
        ? Map<String, dynamic>.from(result)
        : const <String, dynamic>{};
  }

  /// «Qué viajes recibo»: elección, saldo y plan del conductor.
  Future<Map<String, dynamic>> myDriverWorkModes() async {
    final result = await supabase.rpc(
      'my_driver_work_modes_v1',
      params: {'p_channel': runtimeChannel},
    );
    return result is Map
        ? Map<String, dynamic>.from(result)
        : const <String, dynamic>{};
  }

  Future<Map<String, dynamic>> setMyDriverWorkModes(
      bool offered, bool fixed) async {
    final result = await supabase.rpc(
      'set_my_driver_work_modes_v1',
      params: {
        'p_offered': offered,
        'p_fixed': fixed,
        'p_channel': runtimeChannel,
      },
    );
    return result is Map
        ? Map<String, dynamic>.from(result)
        : const <String, dynamic>{};
  }

  /// `{id de solicitud: montos}` de los viajes de precio fijo (máximo 50).
  Future<Map<String, dynamic>> myDriverRideMoney(List<String> ids) async {
    final result = await supabase.rpc(
      'my_driver_ride_money_v1',
      params: {'p_channel': runtimeChannel, 'p_ids': ids},
    );
    return result is Map
        ? Map<String, dynamic>.from(result)
        : const <String, dynamic>{};
  }

  /// Adicionales por zona y hora de hoy, del entorno de la cuenta.
  Future<Map<String, dynamic>> driverZoneExtras() async {
    final result = await supabase.rpc(
      'my_driver_zone_extras_v1',
      params: {'p_channel': runtimeChannel},
    );
    return result is Map
        ? Map<String, dynamic>.from(result)
        : const <String, dynamic>{};
  }

  /// `{id de solicitud: monto}` solo con las que pagan adicional.
  Future<Map<String, dynamic>> driverZoneExtrasForRequests(
      List<String> ids) async {
    final result = await supabase.rpc(
      'my_driver_zone_extras_for_requests_v1',
      params: {'p_channel': runtimeChannel, 'p_ids': ids},
    );
    return result is Map
        ? Map<String, dynamic>.from(result)
        : const <String, dynamic>{};
  }

  Future<Object?> driverZoneExtraTrip(String tripId) async =>
      await supabase.rpc(
        'my_driver_zone_extra_trip_v1',
        params: {'p_trip_id': tripId},
      );

  Future<Map<String, dynamic>> driverZoneExtrasEarned(
      DateTime from, DateTime to) async {
    final result = await supabase.rpc(
      'my_driver_zone_extras_earned_v1',
      params: {
        'p_channel': runtimeChannel,
        'p_start': from.toUtc().toIso8601String(),
        'p_end': to.toUtc().toIso8601String(),
      },
    );
    return result is Map
        ? Map<String, dynamic>.from(result)
        : const <String, dynamic>{};
  }

  /// One small aggregate for the map, without a full trip-history download.
  /// Both explicit timestamps represent local midnights on the driver device.
  Future<Map<String, dynamic>> driverDailyIncome({
    required DateTime from,
    required DateTime to,
  }) async {
    final raw = await supabase.rpc(
      'my_driver_daily_income',
      params: {
        'p_channel': runtimeChannel,
        'p_start': from.toUtc().toIso8601String(),
        'p_end': to.toUtc().toIso8601String(),
      },
    );
    return raw is Map
        ? Map<String, dynamic>.from(raw)
        : const <String, dynamic>{};
  }

  Future<List<Map<String, dynamic>>> myVehicles({
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh &&
        _myVehiclesMemory != null &&
        _memoryFresh(_myVehiclesMemoryAt, const Duration(minutes: 2))) {
      return _myVehiclesMemory!
          .map((row) => Map<String, dynamic>.from(row))
          .toList();
    }

    final rows = await supabase
        .from('driver_vehicles')
        .select()
        .eq('driver_id', userId)
        .order('created_at');
    final value = List<Map<String, dynamic>>.from(rows);
    _myVehiclesMemory = value;
    _myVehiclesMemoryAt = DateTime.now().toUtc();
    return value.map((row) => Map<String, dynamic>.from(row)).toList();
  }

  Future<Map<String, dynamic>?> driverVehicleById(String driverId) async {
    final rows = await supabase
        .from('driver_vehicles')
        .select('id,driver_id,vehicle_type,brand,model,color,plate,year,is_active')
        .eq('driver_id', driverId)
        .order('is_active', ascending: false)
        .order('created_at', ascending: false)
        .limit(1);
    if (rows.isEmpty) return null;
    return Map<String, dynamic>.from(rows.first);
  }

  Future<void> saveVehicle({
    required String vehicleType,
    String? brand,
    String? model,
    String? color,
    String? plate,
    int? year,
  }) async {
    await ensureDriverProfile();
    await supabase.from('driver_vehicles').insert({
      'driver_id': userId,
      'vehicle_type': vehicleType,
      'brand': brand,
      'model': model,
      'color': color,
      'plate': plate,
      'year': year,
    });
    _myVehiclesMemory = null;
    _myVehiclesMemoryAt = null;
  }

  Future<Map<String, dynamic>> quoteWhatsAppPreviewFixed({
    required double distanceKm,
    required int durationMinutes,
    required double latitude,
    required double longitude,
    required double destinationLatitude,
    required double destinationLongitude,
  }) async {
    final quote = await supabase.rpc('quote_whatsapp_preview_fixed_v1',
        params: {
          'p_km': distanceKm,
          'p_minutes': durationMinutes,
          'p_lat': latitude,
          'p_lng': longitude,
          'p_dest_lat': destinationLatitude,
          'p_dest_lng': destinationLongitude,
        });
    return Map<String, dynamic>.from(quote as Map);
  }

  Future<Map<String, dynamic>?> whatsAppPreviewRide(String id) async {
    final data = await supabase
        .from('ride_requests')
        .select('id,status,proposed_fare,currency')
        .eq('id', id)
        .eq('passenger_id', userId)
        .eq('channel', 'preview')
        .eq('category', 'motorcycle')
        .maybeSingle();
    return data == null ? null : Map<String, dynamic>.from(data);
  }

  Future<Map<String, dynamic>> createRideRequest({
    required String category,
    required String pickupAddress,
    required String destinationAddress,
    /// Null solo si el precio lo pone el conductor.
    required num? proposedFare,
    bool driverSetsPrice = false,
    String paymentMethod = 'cash',
    double? pickupLatitude,
    double? pickupLongitude,
    double? destinationLatitude,
    double? destinationLongitude,
    double? routeDistanceKm,
    int? routeDurationMinutes,
    DateTime? scheduledFor,
    num? baseFare,
    num? demandMultiplier,
    String? demandLevel,
    int? demandRequests,
    int? demandDrivers,
    String? demandSectorKey,
    String serviceMode = 'taxi',
    String? parcelKind,
    String? senderName,
    String? senderPhone,
    String? recipientName,
    String? recipientPhone,
    String? packageDetails,
    String? benefitCouponCode,
    bool benefitCouponAuto = false,
    List<String> parcelPhotos = const [],
    String? pricingMode,
    bool useWallet = false,
    String? previewWhatsAppRequestId,
    /// «Pedir sin destino»: sin destino, precio ni forma de pago.
    bool agreed = false,
    String? pickupPointKind,
    double? deviceLatitude,
    double? deviceLongitude,
  }) async {
    final passenger = userId;
    if (driverSetsPrice || agreed
        ? proposedFare != null ||
            pricingMode != null ||
            serviceMode != 'taxi' ||
            useWallet ||
            paymentMethod == 'wallet' ||
            benefitCouponCode?.trim().isNotEmpty == true
        : proposedFare == null) {
      throw StateError('No pudimos confirmar el precio. Revísalo.');
    }
    if (previewWhatsAppRequestId != null &&
        (!validWhatsAppRideRequestId(previewWhatsAppRequestId) ||
            runtimeChannel != 'preview' ||
            category != 'motorcycle' ||
            pricingMode != 'fixed' ||
            proposedFare == null ||
            !proposedFare.isFinite ||
            proposedFare <= 0 ||
            serviceMode != 'taxi' ||
            paymentMethod != 'cash' ||
            useWallet ||
            scheduledFor != null ||
            pickupLatitude == null || pickupLongitude == null ||
            destinationLatitude == null || destinationLongitude == null)) {
      throw StateError('Este enlace es solo para Moto Express en Prueba.');
    }
    if (serviceMode == 'parcel' &&
        !const {'moto','auto','carga'}.contains(parcelKind)) {
      throw StateError('Selecciona Moto, Auto o Carga para el ${parcelNoun()}.');
    }
    if (serviceMode == 'parcel' && (
        senderName?.trim().isEmpty != false ||
        senderPhone?.trim().isEmpty != false ||
        recipientName?.trim().isEmpty != false ||
        recipientPhone?.trim().isEmpty != false)) {
      throw StateError('Completa remitente y destinatario del ${parcelNoun()}.');
    }
    final settings = await appSettings(forceRefresh: true);
    Map<String, dynamic>? operationalContext;

    if (pickupLatitude != null && pickupLongitude != null) {
      operationalContext = await zoneContext(
        latitude: pickupLatitude,
        longitude: pickupLongitude,
        audience: 'passenger',
        persistZone: false,
      );
      if (operationalContext['inside_coverage'] != true) {
        throw StateError(
          'Este punto de origen está fuera de una zona activa de Express.',
        );
      }

      final detectedZone = operationalContext['zone'] is Map
          ? Map<String, dynamic>.from(operationalContext['zone'] as Map)
          : <String, dynamic>{};
      if (previewWhatsAppRequestId != null &&
          !whatsAppPilotZone(detectedZone)) {
        throw StateError('Esta prueba solo permite viajes en Iquique.');
      }
      final detectedCountry =
          detectedZone['country_code']?.toString().trim().toUpperCase() ?? '';
      final currentContext = await currentOperatingContext();
      final currentCountry =
          currentContext['country_code']?.toString().trim().toUpperCase() ?? '';
      if (currentCountry.isNotEmpty &&
          detectedCountry.isNotEmpty &&
          currentCountry != detectedCountry) {
        final countryName = detectedZone['country']?.toString() ??
            detectedCountry;
        throw StateError(
          'Detectamos que el origen está en $countryName. Confirma el cambio de país desde Inicio antes de solicitar el viaje.',
        );
      }
      await setMyZoneFromLocation(
        latitude: pickupLatitude,
        longitude: pickupLongitude,
      );

      final allowed = passengerZoneAllowsPublishing(
        parcel: serviceMode == 'parcel',
        services: operationalContext['services'],
        category: category,
      );
      if (!allowed) {
        final zone = operationalContext['zone'];
        final zoneName = zone is Map
            ? (zone['name']?.toString() ?? 'esta zona')
            : 'esta zona';
        throw StateError(
          'Este servicio no está disponible en $zoneName.',
        );
      }
    }
    if (scheduledFor != null &&
        settings['scheduled_rides_enabled'] == false) {
      throw StateError('Los viajes programados están desactivados.');
    }

    bool paymentEnabled(String value) {
      final zoneMethods = operationalContext?['payment_methods'];
      if (zoneMethods is List) {
        if (zoneMethods.isEmpty) return false;
        return zoneMethods.whereType<Map>().any(
          (method) => method['provider_key']?.toString() == value,
        );
      }

      // Respaldo para backends antiguos sin payment_methods.
      switch (value) {
        case 'card':
          return settings['allow_card'] == true;
        case 'wallet':
          return settings['allow_wallet'] == true;
        case 'pagorut':
          return settings['allow_pagorut'] == true;
        case 'mercado_pago':
          return settings['allow_mercadopago'] == true;
        case 'santander':
          return settings['allow_santander'] == true;
        case 'mach':
          return settings['allow_mach'] == true;
        case 'tenpo':
          return settings['allow_tenpo'] == true;
        default:
          return settings['allow_cash'] != false;
      }
    }

    // Sin destino no hay forma de pago que comprobar: se paga fuera de la app.
    if (!agreed && !paymentEnabled(paymentMethod)) {
      throw StateError('El método de pago seleccionado no está habilitado.');
    }

    final rawSearchSeconds =
        (settings['search_timeout_seconds'] as num?)?.toInt() ?? 180;
    final searchSeconds = rawSearchSeconds.clamp(30, 1800).toInt();
    final expiresAt = scheduledFor == null
        ? DateTime.now().toUtc().add(Duration(seconds: searchSeconds))
        : scheduledFor.toUtc().add(const Duration(minutes: 30));

    final routeAddresses = await Future.wait([
      _requireReadableRouteAddress(
        label: pickupAddress,
        side: 'recogida',
        latitude: pickupLatitude,
        longitude: pickupLongitude,
      ),
      if (!agreed)
        _requireReadableRouteAddress(
          label: destinationAddress,
          side: 'destino',
          latitude: destinationLatitude,
          longitude: destinationLongitude,
        ),
    ]);

    if (previewWhatsAppRequestId != null && userId != passenger) {
      throw StateError('La sesión cambió. Vuelve a iniciar sesión.');
    }
    final Map<String, dynamic> row;
    try {
      row = await supabase.from('ride_requests').insert({
      if (previewWhatsAppRequestId != null) ...{
        'id': previewWhatsAppRequestId,
        'whatsapp_preview_confirmed_fare': proposedFare,
      },
      'passenger_id': previewWhatsAppRequestId != null ? passenger : userId,
      // The existing database trigger rejects a preview row for a non-QA
      // passenger. Never derive the write channel from a mutable UI flag here.
      'channel': previewWhatsAppRequestId != null ? 'preview' : runtimeChannel,
      'category': category,
      'service_mode': serviceMode,
      if (serviceMode == 'parcel') ...{
        'parcel_kind': parcelKind,
        'parcel_sender_name': senderName?.trim(),
        'parcel_sender_phone': senderPhone?.trim(),
        'parcel_recipient_name': recipientName?.trim(),
        'parcel_recipient_phone': recipientPhone?.trim(),
        'parcel_details': packageDetails?.trim(),
        'parcel_photo_paths': parcelPhotos,
      },
      'pickup_address': routeAddresses[0],
      'pickup_latitude': pickupLatitude,
      'pickup_longitude': pickupLongitude,
      // El servidor comprueba la distancia y guarda este punto aparte 90 días, solo para el panel.
      if (pickupPointKind != null) 'pickup_point_kind': pickupPointKind,
      if (pickupPointKind != null &&
          deviceLatitude != null &&
          deviceLongitude != null) ...{
        'pickup_device_latitude': deviceLatitude,
        'pickup_device_longitude': deviceLongitude,
      },
      'destination_address': agreed ? null : routeAddresses[1],
      'destination_latitude': destinationLatitude,
      'destination_longitude': destinationLongitude,
      'route_distance_km': routeDistanceKm,
      'route_duration_minutes': routeDurationMinutes,
      'proposed_fare': proposedFare,
      // El pasajero eligió precio fijo (el servidor recalcula el monto).
      if (pricingMode == 'fixed') 'pricing_mode': 'fixed',
      // Sin precio: queda nulo hasta que el pasajero acepte una oferta.
      if (driverSetsPrice) 'pricing_mode': driverOfferPricingMode,
      if (agreed) 'pricing_mode': agreedPricingMode,
      if (baseFare != null) 'base_fare': baseFare,
      if (demandMultiplier != null) 'demand_multiplier': demandMultiplier,
      if (demandLevel != null) 'demand_level': demandLevel,
      if (demandRequests != null) 'demand_requests': demandRequests,
      if (demandDrivers != null) 'demand_drivers': demandDrivers,
      if (demandSectorKey != null) 'demand_sector_key': demandSectorKey,
      'currency': (() {
        final zone = operationalContext?['zone'];
        if (zone is Map && zone['currency_code'] != null) {
          return zone['currency_code'].toString();
        }
        return (settings['currency'] ?? 'BOB').toString();
      })(),
      'payment_method': paymentMethod,
      // Pago mixto: solo la marca; el servidor decide si aplica y cuánto.
      if (useWallet) 'wallet_apply_requested': true,
      if (benefitCouponCode?.trim().isNotEmpty == true)
        'benefit_coupon_code': benefitCouponCode!.trim().toUpperCase(),
      // Informativo para el historial del cupón: lo puso la app sola o lo escribió el cliente.
      if (benefitCouponAuto)
        'benefit_coupon_auto': true,
      'status': 'searching',
      'scheduled_for': scheduledFor?.toUtc().toIso8601String(),
      'expires_at': expiresAt.toIso8601String(),
    }).select().single();
    } catch (e) {
      _noteWaitSuspension(e);
      rethrow;
    }
    return Map<String, dynamic>.from(row);
  }

  Future<void> cancelRideRequest(
    String rideRequestId, {
    String? reason,
    num confirmedFee = 0,
  }) async {
    await supabase.rpc('cancel_ride_request_v2', params: {
      'p_ride_request_id': rideRequestId,
      'p_reason': reason,
      'p_channel': runtimeChannel,
      'p_confirmed_fee': confirmedFee,
    });
  }

  /// Landing advertisements are optional. Supabase determines the real
  /// Preview/Production channel from auth.uid and scopes results to this zone.
  Future<List<Map<String, dynamic>>> passengerLandingBanners(
    String? zoneId,
  ) => passengerAds(zoneId, 'home_landing');

  /// Anuncios para un lugar concreto de la app: home_landing, map_home o
  /// ride_chooser. Supabase aplica entorno, zona, fechas y lugares.
  Future<List<Map<String, dynamic>>> passengerAds(
    String? zoneId,
    String placement,
  ) async {
    if (zoneId == null || zoneId.isEmpty) {
      return const <Map<String, dynamic>>[];
    }
    final raw = await supabase.rpc(
      'passenger_ads_v2',
      params: {'p_zone_id': zoneId, 'p_placement': placement},
    );
    if (raw is! List) return const <Map<String, dynamic>>[];
    return raw
        .whereType<Map>()
        .map((row) => Map<String, dynamic>.from(row))
        .toList();
  }

  /// Ads for an approved driver's own home zone. The server derives the
  /// Preview/Production channel from the signed-in account.
  Future<List<Map<String, dynamic>>> driverAds(
    String? zoneId,
    String placement,
  ) async {
    if (zoneId == null || zoneId.isEmpty) return const [];
    final raw = await supabase.rpc('driver_ads_v2', params: {
      'p_zone_id': zoneId,
      'p_placement': placement,
    });
    if (raw is! List) return const [];
    return raw.whereType<Map>()
        .map((row) => Map<String, dynamic>.from(row)).toList();
  }

  Future<void> recordExpressAdEvent({
    required String bannerId,
    required String zoneId,
    required String placement,
    required String eventType,
  }) async {
    await supabase.rpc('record_express_ad_event_v1', params: {
      'p_banner_id': bannerId,
      'p_zone_id': zoneId,
      'p_placement': placement,
      'p_event_type': eventType,
    });
  }

  Future<List<Map<String, dynamic>>> myRideRequests({
    DateTime? from,
    DateTime? to,
    int? limit,
  }) async {
    dynamic query = supabase
        .from('ride_requests')
        .select()
        .eq('passenger_id', userId)
        .eq('channel', runtimeChannel);
    if (from != null) {
      query = query.gte('created_at', from.toUtc().toIso8601String());
    }
    if (to != null) {
      query = query.lt('created_at', to.toUtc().toIso8601String());
    }
    query = query.order('created_at', ascending: false);
    if (limit != null) query = query.limit(limit);
    final rows = await query;
    final result = List<Map<String, dynamic>>.from(rows);
    if (limit != null && limit <= 10) {
      await Future.wait(result.map(resolveExpressRouteAddressLabels));
    }
    return result;
  }

  Future<List<Map<String, dynamic>>> availableRideRequests() async {
    // El RPC autoritativo ya excluye solicitudes vencidas con expires_at >
    // now(). No ejecutamos cleanup_expired_ride_requests en cada refresco:
    // era una segunda llamada de red redundante y generaba miles de logs.
    // La limpieza física puede ejecutarse fuera del camino de lectura.

    // Solicitudes y vehículo son independientes: arrancarlos juntos evita dos
    // esperas de red consecutivas en cada refresco/push del modo conductor.
    final requestsFuture = (() async {
      try {
        return await supabase.rpc(
          'available_ride_requests_for_driver_v4',
          params: {'p_channel': runtimeChannel},
        );
      } catch (_) {
        return supabase.rpc(
          'available_ride_requests_for_driver_v2',
          params: {'p_channel': runtimeChannel},
        );
      }
    })();
    final vehiclesFuture = myVehicles().catchError(
      (Object _) => <Map<String, dynamic>>[],
    );

    final raw = await requestsFuture;
    final vehicles = await vehiclesFuture;
    final rows = raw is List
        ? List<Map<String, dynamic>>.from(
            raw.map((row) => Map<String, dynamic>.from(row as Map)),
          )
        : <Map<String, dynamic>>[];

    String? vehicleType;
    if (vehicles.isNotEmpty) {
      final active = vehicles.firstWhere(
        (row) => row['is_active'] == true,
        orElse: () => vehicles.first,
      );
      final stored = active['vehicle_type']?.toString().trim();
      if (stored != null && stored.isNotEmpty) vehicleType = stored;
    }

    bool matchesVehicle(Map<String, dynamic> row) {
      // Durante pruebas/onboarding, si aún no existe vehículo activo,
      // mostramos las solicitudes para no dejar el modo conductor vacío.
      if (vehicleType == null) return true;
      // The courier modality is independently approved by Admin and by
      // dispatch RPC. It does not inherit the passenger Taxi vehicle class:
      // an approved moto courier can carry a parcel priced at economy base.
      if (row['service_mode'] == 'parcel') return true;

      final category = row['category']?.toString() ?? 'economy';

      // Preview necesita poder validar el flujo pasajero ↔ conductor incluso
      // cuando la zona todavía tiene una sola categoría habilitada. Si no hay
      // coincidencia estricta, una moto puede atender Express/economy solo en
      // Preview. Producción conserva la compatibilidad estricta.
      if (runtimeChannel == 'preview' &&
          vehicleType == 'motorcycle' &&
          category == 'economy') {
        return true;
      }

      // El servidor decide si el conductor puede tomar Moto Confort (modo y
      // horario); aquí solo se deja pasar para no ocultar sus solicitudes.
      if (vehicleType == 'motorcycle') {
        return category == 'motorcycle' || category == 'motorcycle_comfort';
      }
      if (vehicleType == 'xl') {
        return category == 'xl' ||
            category == 'economy' ||
            category == 'comfort';
      }
      return category == 'economy' || category == 'comfort';
    }

    final eligibleRows = rows.where(matchesVehicle).toList();
    // Resolve missing labels once in the shared feed before rows reach the
    // request sheet, offer popup, or Android floating offer.
    await Future.wait(
      eligibleRows.map(resolveExpressRouteAddressLabels),
    );
    return eligibleRows;
  }

  Future<Map<String, dynamic>> createRideOffer({
    required String rideRequestId,
    required num fare,
    int? etaMinutes,
    String? currencyCode,
  }) async {
    final settings = await appSettings(forceRefresh: true);
    final minOffer = (settings['min_driver_offer'] as num?) ?? 1;
    final configuredMax = (settings['max_driver_offer'] as num?) ?? 9999;
    // CLP is denominated in whole pesos; the old 9,999 cap is too low.
    final maxOffer = currencyCode?.toUpperCase() == 'CLP'
        ? (configuredMax < 99999999 ? 99999999 : configuredMax)
        : configuredMax;
    if (fare < minOffer || fare > maxOffer) {
      throw StateError(
        'La oferta debe estar entre $minOffer y $maxOffer.',
      );
    }

    final rawTimeout =
        (settings['offer_timeout_seconds'] as num?)?.toInt() ?? 30;
    final timeoutSeconds = rawTimeout.clamp(10, 600).toInt();
    final row = await supabase.from('driver_offers').upsert({
      'ride_request_id': rideRequestId,
      'driver_id': userId,
      'channel': runtimeChannel,
      'proposed_fare': fare,
      'eta_minutes': etaMinutes,
      'status': 'pending',
      'created_at': DateTime.now().toUtc().toIso8601String(),
      'expires_at': DateTime.now()
          .toUtc()
          .add(Duration(seconds: timeoutSeconds))
          .toIso8601String(),
    }, onConflict: 'ride_request_id,driver_id').select().single();
    return Map<String, dynamic>.from(row);
  }

  /// Viaje con precio fijo por cupón: al aceptar, el viaje se crea directo (sin oferta
  /// ni elección del pasajero). Devuelve el id del viaje.
  /// Viaje sin destino: el primero que acepta queda asignado.
  Future<String> acceptAgreedRide(String rideRequestId) async {
    final tripId = await supabase.rpc(
      'driver_accept_agreed_ride_v1',
      params: {
        'p_ride_request_id': rideRequestId,
        'p_channel': runtimeChannel,
      },
    );
    final id = tripId?.toString() ?? '';
    if (id.isEmpty) {
      throw StateError('No pudimos confirmar el viaje. Inténtalo de nuevo.');
    }
    return id;
  }

  Future<String> acceptFixedPriceRide(String rideRequestId) async {
    final tripId = await supabase.rpc(
      'driver_accept_fixed_price_ride_v1',
      params: {
        'p_ride_request_id': rideRequestId,
        'p_channel': runtimeChannel,
      },
    );
    final id = tripId?.toString() ?? '';
    if (id.isEmpty) {
      throw StateError('No pudimos confirmar el viaje. Inténtalo de nuevo.');
    }
    return id;
  }

  /// Viaje de precio fijo con asignación uno a uno: el conductor al que se le
  /// ofrece el viaje lo acepta (se crea el viaje) o lo rechaza (pasa al siguiente).
  Future<String> acceptFixedDispatch(String rideRequestId) async {
    final tripId = await supabase.rpc(
      'driver_accept_fixed_dispatch_v1',
      params: {
        'p_ride_request_id': rideRequestId,
        'p_channel': runtimeChannel,
      },
    );
    final id = tripId?.toString() ?? '';
    if (id.isEmpty) {
      throw StateError('No pudimos confirmar el viaje. Inténtalo de nuevo.');
    }
    return id;
  }

  /// Reserva de viaje programado que el conductor aceptó y aún no se activa.
  Future<Map<String, dynamic>?> driverScheduledReservation() async {
    final raw = await supabase.rpc(
      'driver_scheduled_reservation_v1',
      params: {'p_channel': runtimeChannel},
    );
    if (raw is Map) return Map<String, dynamic>.from(raw);
    return null;
  }

  /// Libera la reserva (hasta 3 min antes): otro conductor puede tomarla.
  Future<void> releaseScheduledRide(String rideRequestId) async {
    await supabase.rpc(
      'driver_release_scheduled_ride_v1',
      params: {
        'p_ride_request_id': rideRequestId,
        'p_channel': runtimeChannel,
      },
    );
  }

  /// Estado de la búsqueda uno a uno de un viaje de precio fijo (también avanza al siguiente conductor).
  Future<Map<String, dynamic>> fixedDispatchState(String rideRequestId) async {
    final raw = await supabase.rpc(
      'passenger_fixed_dispatch_state_v1',
      params: {'p_ride_request_id': rideRequestId},
    );
    return raw is Map ? Map<String, dynamic>.from(raw) : <String, dynamic>{};
  }

  /// Vuelve a buscar desde el conductor más cercano (nueva ronda).
  Future<void> restartFixedDispatch(String rideRequestId) async {
    await supabase.rpc(
      'passenger_fixed_dispatch_restart_v1',
      params: {'p_ride_request_id': rideRequestId},
    );
  }

  /// Viaje en espera: oferta pendiente y reserva del conductor que está por
  /// terminar su viaje actual.
  ///
  /// [viewing] avisa al servidor que el conductor está dentro de la app mirando
  /// su viaje: solo así se le ofrece un viaje en espera (sin notificación).
  Future<Map<String, dynamic>> driverQueuedOffer({bool viewing = false}) async {
    final raw = await supabase.rpc(
      'driver_queued_offer_v1',
      params: {'p_viewing': viewing},
    );
    return raw is Map ? Map<String, dynamic>.from(raw) : <String, dynamic>{};
  }

  /// Acepta el viaje en espera: queda reservado y empieza al completar el actual.
  Future<void> acceptQueuedDispatch(String rideRequestId) async {
    await supabase.rpc(
      'driver_accept_queued_dispatch_v1',
      params: {
        'p_ride_request_id': rideRequestId,
        'p_channel': runtimeChannel,
      },
    );
  }

  Future<void> declineFixedDispatch(String rideRequestId) async {
    await supabase.rpc(
      'driver_decline_fixed_dispatch_v1',
      params: {'p_ride_request_id': rideRequestId},
    );
  }

  Future<List<Map<String, dynamic>>> offersForRide(String rideRequestId) async {
    final raw = await supabase.rpc(
      'passenger_pending_ride_offers',
      params: {'p_ride_request_id': rideRequestId},
    );
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((row) => Map<String, dynamic>.from(row))
        .toList();
  }

  Future<String> selectRideOffer(String offerId) async {
    final result = await supabase.rpc('select_ride_offer_v2', params: {
      'p_offer_id': offerId,
      'p_channel': runtimeChannel,
    });
    return result.toString();
  }

  Future<List<Map<String, dynamic>>> myTrips({
    DateTime? from,
    DateTime? to,
    int? limit,
  }) async {
    final rows = await supabase.rpc(
      'my_current_country_trips_v2',
      params: {
        'p_channel': runtimeChannel,
        'p_from': from?.toUtc().toIso8601String(),
        'p_to': to?.toUtc().toIso8601String(),
        'p_limit': limit,
      },
    );
    if (rows is! List) return const <Map<String, dynamic>>[];
    final result = rows
        .whereType<Map>()
        .map((row) => Map<String, dynamic>.from(row))
        .toList();
    if (limit != null && limit <= 10) {
      await Future.wait(result.map((trip) async {
        final rawRoute = trip['ride_requests'];
        if (rawRoute is! Map) return;
        final route = Map<String, dynamic>.from(rawRoute);
        await resolveExpressRouteAddressLabels(route);
        trip['ride_requests'] = route;
      }));
    }
    return result;
  }

  /// Trae un viaje recién creado con la misma forma que `myTrips` (mismo RPC,
  /// con `ride_requests` incrustado). Es el más reciente, así que basta una
  /// ventana corta. El límite es 12 (>10) a propósito: evita la resolución de
  /// direcciones por geocodificación, que la pantalla hidrata después.
  /// Devuelve null si aún no aparece; los errores se propagan al llamador.
  Future<Map<String, dynamic>?> findMyTrip({
    String? tripId,
    String? rideRequestId,
  }) async {
    if ((tripId == null || tripId.isEmpty) &&
        (rideRequestId == null || rideRequestId.isEmpty)) {
      return null;
    }
    final trips = await myTrips(limit: 12);
    for (final trip in trips) {
      final matches = tripId != null && tripId.isNotEmpty
          ? trip['id']?.toString() == tripId
          : trip['ride_request_id']?.toString() == rideRequestId;
      // Mismo criterio que `_load`: viaje del conductor y aún abierto.
      if (matches && isActiveTripForDriver(trip, userId)) return trip;
    }
    return null;
  }

  Future<void> advanceTrip(String tripId, String status) async {
    await supabase.rpc('advance_trip_v2', params: {
      'p_trip_id': tripId,
      'p_status': status,
      'p_channel': runtimeChannel,
    });
  }

  Future<void> confirmParcelPickup(String tripId) async {
    await supabase.rpc('confirm_parcel_pickup_v2', params: {
      'p_trip_id': tripId,
      'p_channel': runtimeChannel,
    });
  }

  /// Foto de recogida o de entrega de un envío: bucket privado y su RPC.
  /// [stage] es `pickup` o `delivery`.
  Future<void> saveShipmentPhoto(
      String tripId, String stage, Uint8List bytes) async {
    final path = await _uploadProofPhoto('shipment-proof', tripId, stage, bytes);
    await supabase.rpc('driver_shipment_photo_v1', params: {
      'p_trip_id': tripId,
      'p_stage': stage,
      'p_path': path,
    });
  }

  /// Motivo por el que no se pudo tomar la foto.
  Future<void> skipShipmentPhoto(
      String tripId, String stage, String reason) async {
    await supabase.rpc('driver_shipment_photo_v1', params: {
      'p_trip_id': tripId,
      'p_stage': stage,
      'p_skip_reason': reason,
    });
  }

  /// Lo mismo para un pedido de restaurante o súper.
  Future<void> saveOrderPhoto(
      String deliveryId, String stage, Uint8List bytes) async {
    final path = await _uploadProofPhoto('order-proof', deliveryId, stage, bytes);
    await supabase.rpc('driver_order_photo_v1', params: {
      'p_delivery_id': deliveryId,
      'p_stage': stage,
      'p_path': path,
    });
  }

  Future<void> skipOrderPhoto(
      String deliveryId, String stage, String reason) async {
    await supabase.rpc('driver_order_photo_v1', params: {
      'p_delivery_id': deliveryId,
      'p_stage': stage,
      'p_skip_reason': reason,
    });
  }

  /// Sube la foto a la carpeta propia del bucket privado y devuelve su ruta.
  Future<String> _uploadProofPhoto(
      String folder, String id, String stage, Uint8List bytes) async {
    final path = '$userId/$folder/'
        '$id-$stage-${DateTime.now().microsecondsSinceEpoch}.jpg';
    await supabase.storage.from('parcel-evidence').uploadBinary(path, bytes,
        fileOptions: const FileOptions(upsert: false, contentType: 'image/jpeg'));
    return path;
  }

  Future<void> startTripWithPin({
    required String tripId,
    required String pin,
  }) async {
    await supabase.rpc(
      'start_trip_with_pin_v2',
      params: {
        'p_trip_id': tripId,
        'p_pin': pin.trim(),
        'p_channel': runtimeChannel,
      },
    );
  }

  Future<Map<String, dynamic>> cancellationFeeQuote(String tripId) async {
    final value = await supabase.rpc(
      'cancellation_fee_quote_v1',
      params: {'p_trip_id': tripId, 'p_channel': runtimeChannel},
    );
    if (value is! Map) {
      throw StateError('No se pudo calcular el cobro de cancelación.');
    }
    return Map<String, dynamic>.from(value);
  }

  Future<Map<String, dynamic>> cancellationFeeQuoteForRideRequest(
    String rideRequestId,
  ) async {
    final value = await supabase.rpc(
      'cancellation_fee_quote_for_ride_request_v1',
      params: {
        'p_ride_request_id': rideRequestId,
        'p_channel': runtimeChannel,
      },
    );
    if (value is! Map) {
      throw StateError('No se pudo calcular el cobro de cancelación.');
    }
    return Map<String, dynamic>.from(value);
  }

  Future<void> cancelTrip(
    String tripId, {
    String? reason,
    required num confirmedFee,
  }) async {
    await supabase.rpc('cancel_trip_v2', params: {
      'p_trip_id': tripId,
      'p_reason': reason,
      'p_channel': runtimeChannel,
      'p_confirmed_fee': confirmedFee,
    });
    waitSuspensionSignal.value++;
  }

  Future<List<Map<String, dynamic>>> tripHistory(String tripId) async {
    final rows = await supabase
        .from('trip_status_history')
        .select()
        .eq('trip_id', tripId)
        .order('created_at');
    return List<Map<String, dynamic>>.from(rows);
  }

  Future<Map<String, dynamic>> createDelivery({
    required String packageType,
    required String pickupAddress,
    required String dropoffAddress,
    required num proposedFare,
    String paymentMethod = 'cash',
    String? details,
    String? senderName,
    String? senderPhone,
    String? recipientName,
    String? recipientPhone,
    List<String> parcelPhotoPaths = const [],
    double? pickupLatitude,
    double? pickupLongitude,
    double? dropoffLatitude,
    double? dropoffLongitude,
    double? routeDistanceKm,
    int? routeDurationMinutes,
  }) async {
    var deliveryCurrency = 'BOB';
    if (pickupLatitude != null && pickupLongitude != null) {
      try {
        final context = await zoneContext(
          latitude: pickupLatitude,
          longitude: pickupLongitude,
          audience: 'passenger',
        );
        final rawZone = context['zone'];
        if (rawZone is Map) {
          final zone = Map<String, dynamic>.from(rawZone);
          final configured =
              zone['currency_code']?.toString().trim().toUpperCase();
          if (configured != null && configured.isNotEmpty) {
            deliveryCurrency = configured;
          }
        }
      } catch (_) {
        // El backend conservará la moneda por defecto si la zona no responde.
      }
    }

    final routeAddresses = await Future.wait([
      _requireReadableRouteAddress(
        label: pickupAddress,
        side: 'recogida',
        latitude: pickupLatitude,
        longitude: pickupLongitude,
      ),
      _requireReadableRouteAddress(
        label: dropoffAddress,
        side: 'entrega',
        latitude: dropoffLatitude,
        longitude: dropoffLongitude,
      ),
    ]);

    final row = await supabase.from('delivery_requests').insert({
      'customer_id': userId,
      'channel': runtimeChannel,
      'package_type': packageType,
      'pickup_address': routeAddresses[0],
      'pickup_latitude': pickupLatitude,
      'pickup_longitude': pickupLongitude,
      'dropoff_address': routeAddresses[1],
      'dropoff_latitude': dropoffLatitude,
      'dropoff_longitude': dropoffLongitude,
      'route_distance_km': routeDistanceKm,
      'route_duration_minutes': routeDurationMinutes,
      'details': details,
      'sender_name': senderName,
      'sender_phone': senderPhone,
      'recipient_name': recipientName,
      'recipient_phone': recipientPhone,
      'parcel_photo_paths': parcelPhotoPaths,
      'proposed_fare': proposedFare,
      'currency': deliveryCurrency,
      'payment_method': paymentMethod,
      'status': 'searching',
    }).select().single();
    return Map<String, dynamic>.from(row);
  }

  Future<Map<String, dynamic>> createDeliveryDriverOffer({
    required String deliveryId,
    required num fare,
    required int etaMinutes,
  }) async {
    final value = await supabase.rpc('create_delivery_driver_offer', params: {
      'p_delivery_id': deliveryId,
      'p_fare': fare,
      'p_eta_minutes': etaMinutes,
      'p_channel': runtimeChannel,
    });
    return Map<String, dynamic>.from(value as Map);
  }

  Future<List<Map<String, dynamic>>> myDeliveryDriverOffers(String deliveryId) async {
    final raw = await supabase.rpc('my_delivery_driver_offers', params: {
      'p_delivery_id': deliveryId,
      'p_channel': runtimeChannel,
    });
    if (raw is! List) return const [];
    return raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
  }

  Future<Map<String, dynamic>> acceptDeliveryDriverOffer(String offerId) async {
    final raw = await supabase.rpc('accept_delivery_driver_offer', params: {
      'p_offer_id': offerId,
      'p_channel': runtimeChannel,
    });
    return Map<String, dynamic>.from(raw as Map);
  }

  Future<List<Map<String, dynamic>>> myDeliveries({
    DateTime? from,
    DateTime? to,
    int? limit,
  }) async {
    final rows = await supabase.rpc(
      'my_current_country_deliveries_v2',
      params: {
        'p_channel': runtimeChannel,
        'p_from': from?.toUtc().toIso8601String(),
        'p_to': to?.toUtc().toIso8601String(),
        'p_limit': limit,
      },
    );
    if (rows is! List) return const <Map<String, dynamic>>[];
    final result = rows
        .whereType<Map>()
        .map((row) => Map<String, dynamic>.from(row))
        .toList();
    if (limit != null && limit <= 10) {
      await Future.wait(result.map((delivery) => resolveExpressRouteAddressLabels(
            delivery,
            destinationAddressKey: 'dropoff_address',
            destinationLatitudeKey: 'dropoff_latitude',
            destinationLongitudeKey: 'dropoff_longitude',
          )));
    }
    return result;
  }

  Future<List<Map<String, dynamic>>> availableDeliveries() async {
    final rows = await supabase.rpc(
      'available_deliveries_for_driver_v2',
      params: {'p_channel': runtimeChannel},
    );
    if (rows is! List) return const <Map<String, dynamic>>[];
    final list = rows
        .whereType<Map>()
        .map((row) => Map<String, dynamic>.from(row))
        .toList();
    // Pedido de restaurante a precio fijo uno a uno: el servidor solo lo entrega
    // al repartidor de turno; el plazo de su turno viene aparte.
    if (list.any((d) => d['dispatch_style'] == 'sequential')) {
      final turns = await myDeliveryFixedAttempts();
      for (final d in list) {
        if (d['dispatch_style'] != 'sequential') continue;
        d['fixed_attempt_expires_at'] = turns[d['id'].toString()];
      }
      // Sin turno vigente no se muestra (fallo de red o turno recién vencido).
      list.removeWhere((d) =>
          d['dispatch_style'] == 'sequential' &&
          d['fixed_attempt_expires_at'] == null);
    }
    // Datos del local y del pedido para las ofertas de restaurante (no bloquea si falla).
    final orderIds = list
        .where((d) => d['marketplace_order_id'] != null)
        .map((d) => d['id'].toString())
        .toList();
    if (orderIds.isNotEmpty) {
      final (info, categories) = await (
        restaurantOrderInfo(orderIds),
        deliveryMerchantCategories(orderIds),
      ).wait;
      for (final d in list) {
        d['merchant_category'] = categories[d['id'].toString()];
        final r = info[d['id'].toString()];
        if (r != null) {
          d['merchant_name'] = r['merchant_name'];
          d['merchant_image_url'] = r['merchant_image_url'];
          d['restaurant_info'] = r;
        }
      }
    }
    return list;
  }

  /// Turnos vigentes del repartidor en pedidos de restaurante uno a uno:
  /// id de la entrega -> fin del turno (ISO-8601). Vacío si falla.
  Future<Map<String, String>> myDeliveryFixedAttempts() async {
    try {
      final rows = await supabase.rpc('my_delivery_fixed_attempts_v1',
          params: {'p_channel': runtimeChannel});
      if (rows is! List) return const {};
      return {
        for (final r in rows.whereType<Map>())
          if (r['delivery_request_id'] != null && r['expires_at'] != null)
            r['delivery_request_id'].toString(): r['expires_at'].toString(),
      };
    } catch (_) {
      return const {};
    }
  }

  /// El repartidor rechaza su turno: el pedido pasa al siguiente en el acto.
  Future<void> declineDeliveryFixedDispatch(String deliveryId) async {
    await supabase.rpc('driver_decline_delivery_fixed_dispatch_v1', params: {
      'p_delivery_id': deliveryId,
      'p_channel': runtimeChannel,
    });
  }

  /// Rubro del local de cada entrega: `restaurants` o `markets`. Vacío si falla.
  Future<Map<String, String>> deliveryMerchantCategories(
      List<String> deliveryIds) async {
    try {
      final data = await supabase.rpc('driver_delivery_merchant_categories_v1',
          params: {'p_delivery_ids': deliveryIds});
      if (data is! Map) return const {};
      return {
        for (final e in data.entries) e.key.toString(): e.value.toString(),
      };
    } catch (_) {
      return const {};
    }
  }

  /// Local, productos y montos de pedidos de restaurante, por id de entrega.
  Future<Map<String, Map<String, dynamic>>> restaurantOrderInfo(
      List<String> deliveryIds) async {
    try {
      final rows = await supabase.rpc('driver_delivery_merchants_v1',
          params: {'p_delivery_ids': deliveryIds});
      if (rows is! List) return const {};
      return {
        for (final r in rows.whereType<Map>())
          r['delivery_id'].toString(): Map<String, dynamic>.from(r),
      };
    } catch (_) {
      return const {};
    }
  }

  Future<void> claimDelivery(String deliveryId) async {
    await supabase.rpc('claim_delivery_v2', params: {
      'p_delivery_id': deliveryId,
      'p_channel': runtimeChannel,
    });
  }

  /// Estado actual de un delivery del que se es parte; `null` si no se ve.
  Future<String?> deliveryStatus(String deliveryId) async {
    final row = await supabase
        .from('delivery_requests')
        .select('status')
        .eq('id', deliveryId)
        .maybeSingle();
    return row?['status']?.toString();
  }

  Future<void> advanceDelivery(String deliveryId, String status) async {
    await supabase.rpc('advance_delivery_v2', params: {
      'p_delivery_id': deliveryId,
      'p_status': status,
      'p_channel': runtimeChannel,
    });
  }

  Future<void> cancelDelivery(String deliveryId, {String? reason}) async {
    await supabase.rpc('cancel_delivery_v2', params: {
      'p_delivery_id': deliveryId,
      'p_reason': reason,
      'p_channel': runtimeChannel,
    });
  }

  Future<List<Map<String, dynamic>>> deliveryHistory(String deliveryId) async {
    final rows = await supabase
        .from('delivery_status_history')
        .select()
        .eq('delivery_id', deliveryId)
        .order('created_at');
    return List<Map<String, dynamic>>.from(rows);
  }

  Future<void> submitRating({
    String? tripId,
    String? deliveryId,
    required String toUserId,
    required int score,
    String? comment,
  }) async {
    if (toUserId == userId) return;
    if ((tripId == null || tripId.isEmpty) &&
        (deliveryId == null || deliveryId.isEmpty)) {
      throw StateError('No se encontró el servicio a calificar.');
    }

    final settings = await appSettings(forceRefresh: true);
    if (settings['ratings_enabled'] == false) {
      throw StateError('Las calificaciones están desactivadas.');
    }
    final minScore = ((settings['rating_min'] as num?)?.toInt() ?? 1)
        .clamp(1, 5)
        .toInt();
    final maxScore = ((settings['rating_max'] as num?)?.toInt() ?? 5)
        .clamp(minScore, 5)
        .toInt();
    if (score < minScore || score > maxScore) {
      throw StateError(
        'La calificación debe estar entre $minScore y $maxScore.',
      );
    }

    // Idempotencia: si este usuario ya calificó este servicio, consideramos
    // la operación completada. Así un refresh/reintento no vuelve a mostrar
    // la tarjeta ni expone un error de índice único al usuario.
    if (await ratingAlreadyExists(
      tripId: tripId,
      deliveryId: deliveryId,
    )) {
      return;
    }

    try {
      await supabase.from('ratings').insert({
        'trip_id': tripId,
        'delivery_id': deliveryId,
        'from_user_id': userId,
        'to_user_id': toUserId,
        'score': score,
        'comment':
            settings['rating_comment_enabled'] == false ? null : comment,
      });
    } on PostgrestException catch (error) {
      if (error.code == '23505') {
        // Otro intento ya insertó la misma calificación. El resultado final
        // deseado ya existe, por lo que el envío se considera exitoso.
        return;
      }
      rethrow;
    }
  }

  Future<Map<String, dynamic>> myRatingSummary() async {
    final raw = await supabase.rpc('my_rating_summary');
    if (raw is Map) return Map<String, dynamic>.from(raw);
    return <String, dynamic>{
      'count': 0,
      'average': 0,
      'five': 0,
      'four': 0,
      'three': 0,
      'two': 0,
      'one': 0,
    };
  }

  Future<void> createPayment({
    String? tripId,
    String? deliveryId,
    String? payeeId,
    required String method,
    required num amount,
    String? currency,
  }) async {
    var resolvedCurrency = currency?.trim().toUpperCase();

    if (resolvedCurrency == null || resolvedCurrency.isEmpty) {
      if (tripId != null && tripId.isNotEmpty) {
        final trip = await supabase
            .from('trips')
            .select('ride_requests!trips_ride_request_id_fkey(currency)')
            .eq('id', tripId)
            .maybeSingle();
        final ride = trip?['ride_requests'];
        if (ride is Map) {
          resolvedCurrency = ride['currency']?.toString().trim().toUpperCase();
        }
      } else if (deliveryId != null && deliveryId.isNotEmpty) {
        final delivery = await supabase
            .from('delivery_requests')
            .select('currency')
            .eq('id', deliveryId)
            .maybeSingle();
        resolvedCurrency =
            delivery?['currency']?.toString().trim().toUpperCase();
      }
    }

    if (resolvedCurrency == null || resolvedCurrency.isEmpty) {
      final wallet = await myWallet();
      resolvedCurrency =
          wallet['currency']?.toString().trim().toUpperCase() ?? 'BOB';
    }

    await supabase.from('payment_transactions').insert({
      'payer_id': userId,
      'payee_id': payeeId,
      'trip_id': tripId,
      'delivery_id': deliveryId,
      'method': method,
      'amount': amount,
      'currency': resolvedCurrency,
      'channel': runtimeChannel,
      'status': method == 'cash' ? 'pending' : 'pending',
    });
  }

  // Operational money/history is scoped to country + Preview/Production.
  Future<List<Map<String, dynamic>>> myPayments() async {
    final rows = await supabase.rpc(
      'my_country_payments_v2',
      params: {'p_channel': runtimeChannel},
    );
    if (rows is! List) {
      throw StateError('No pudimos cargar tus pagos. Inténtalo de nuevo.');
    }
    return rows
        .whereType<Map>()
        .map((row) => Map<String, dynamic>.from(row))
        .toList();
  }

  /// Pago con billetera: saldo libre del pasajero y si alcanza para esta tarifa.
  Future<Map<String, dynamic>> passengerWalletBalance(num fare,
      {String? zoneId}) async {
    final row = await supabase.rpc('passenger_wallet_balance_v1',
        params: {'p_fare': fare, if (zoneId != null) 'p_zone': zoneId});
    return row is Map ? Map<String, dynamic>.from(row) : const <String, dynamic>{};
  }

  /// ¿El viaje programado va con precio fijo en la zona del pasajero? (interruptor por alcance)
  Future<bool> scheduledFixedPriceEnabled({String? zoneId}) async {
    final row = await supabase.rpc('scheduled_fixed_price_enabled_v1',
        params: {if (zoneId != null) 'p_zone': zoneId});
    return row == true;
  }

  /// Pago mixto: ¿puede el pasajero usar la billetera en este viaje y cuánto?
  Future<Map<String, dynamic>> passengerMixedWalletStatus(num fare,
      {String? zoneId}) async {
    final row = await supabase.rpc('passenger_mixed_wallet_status_v1',
        params: {'p_fare': fare, if (zoneId != null) 'p_zone': zoneId});
    return row is Map ? Map<String, dynamic>.from(row) : const <String, dynamic>{};
  }

  Future<Map<String, dynamic>> myWallet() async {
    final row = await supabase.rpc(
      'ensure_country_wallet_v2',
      params: {'p_channel': runtimeChannel},
    );
    // Una respuesta inválida debe fallar, no mostrarse como saldo cero.
    if (row is! Map || row['balance'] == null) {
      throw StateError('No pudimos cargar tu billetera. Inténtalo de nuevo.');
    }
    return Map<String, dynamic>.from(row);
  }

  Future<Map<String, dynamic>> _fetchAndCacheRuntimeConfig() {
    final existing = _runtimeConfigRefresh;
    if (existing != null) return existing;

    final future = (() async {
      final value = await supabase.rpc('app_runtime_config');
      final config = value is Map
          ? Map<String, dynamic>.from(value)
          : <String, dynamic>{};
      await LocalJsonCache.write('runtime_config_v1', config);
      return config;
    })();

    _runtimeConfigRefresh = future;
    // El error lo recibe quien usa `future`; la copia de whenComplete se ignora.
    future.whenComplete(() {
      if (identical(_runtimeConfigRefresh, future)) {
        _runtimeConfigRefresh = null;
      }
    }).ignore();
    return future;
  }

  Future<Map<String, dynamic>> runtimeConfig({
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh) {
      final cached = await LocalJsonCache.read('runtime_config_v1');
      if (cached?.value is Map) {
        final age = cached!.age(DateTime.now().toUtc());
        if (age <= _configUsableFor) {
          final value = Map<String, dynamic>.from(cached.value as Map);
          if (age > _configFreshFor) {
            unawaited(_fetchAndCacheRuntimeConfig());
          }
          return value;
        }
      }
    }
    return _fetchAndCacheRuntimeConfig();
  }

  Future<List<Map<String, dynamic>>> _fetchAndCacheServiceCatalog(
    String audience,
  ) {
    final existing = _serviceCatalogRefreshes[audience];
    if (existing != null) return existing;

    final future = (() async {
      try {
        final raw = await supabase.rpc(
          'app_service_catalog',
          params: {'p_for': audience},
        );
        if (raw is List) {
          final rows = raw
              .whereType<Map>()
              .map((row) => Map<String, dynamic>.from(row))
              .toList();
          await LocalJsonCache.write(
            'service_catalog_v1_$audience',
            rows,
          );
          return rows;
        }
      } catch (_) {
        // Compatibilidad con backend anterior al catálogo por audiencia.
      }

      final config = await runtimeConfig(forceRefresh: true);
      final raw = config['services'];
      final rows = raw is List
          ? raw
              .whereType<Map>()
              .map((row) => Map<String, dynamic>.from(row))
              .toList()
          : <Map<String, dynamic>>[];
      await LocalJsonCache.write('service_catalog_v1_$audience', rows);
      return rows;
    })();

    _serviceCatalogRefreshes[audience] = future;
    future.whenComplete(() {
      if (identical(_serviceCatalogRefreshes[audience], future)) {
        _serviceCatalogRefreshes.remove(audience);
      }
    }).ignore();
    return future;
  }

  Future<List<Map<String, dynamic>>> serviceCatalog({
    String audience = 'passenger',
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh) {
      final cached =
          await LocalJsonCache.read('service_catalog_v1_$audience');
      if (cached?.value is List) {
        final age = cached!.age(DateTime.now().toUtc());
        if (age <= _configUsableFor) {
          final rows = (cached.value as List)
              .whereType<Map>()
              .map((row) => Map<String, dynamic>.from(row))
              .toList();
          if (age > _configFreshFor) {
            unawaited(_fetchAndCacheServiceCatalog(audience));
          }
          return rows;
        }
      }
    }
    return _fetchAndCacheServiceCatalog(audience);
  }

  Future<Map<String, dynamic>> zoneContext({
    required double latitude,
    required double longitude,
    String audience = 'passenger',
    bool persistZone = true,
  }) async {
    dynamic value;
    try {
      value = await supabase.rpc(
        'app_zone_context_v3',
        params: {
          'p_lat': latitude,
          'p_lng': longitude,
          'p_for': audience,
          'p_channel': runtimeChannel,
        },
      );
    } catch (_) {
      try {
        value = await supabase.rpc(
          'app_zone_context_v2',
          params: {
            'p_lat': latitude,
            'p_lng': longitude,
            'p_for': audience,
            'p_channel': runtimeChannel,
          },
        );
      } catch (_) {
        // Compatibilidad con backends anteriores a pagos por zona/canal.
        value = await supabase.rpc(
          'app_zone_context',
          params: {
            'p_lat': latitude,
            'p_lng': longitude,
            'p_for': audience,
          },
        );
      }
    }

    // La persistencia puede desactivarse para detectar un cambio de país
    // antes de modificar billetera, moneda y contexto operativo.
    if (persistZone) {
      unawaited(() async {
        try {
          await supabase.rpc(
            'set_my_zone_from_location',
            params: {
              'p_lat': latitude,
              'p_lng': longitude,
            },
          );
        } catch (_) {
          // La geolocalización operativa no debe fallar si la persistencia
          // auxiliar de la zona no está disponible temporalmente.
        }
      }());
    }

    if (value is Map) {
      // Con persistencia es la zona en la que el pasajero está pidiendo; las
      // consultas de paso (otro punto, cambio de país) no cambian los textos.
      if (persistZone && audience == 'passenger') {
        ExpressParcelWording.seeZone(value);
      }
      return Map<String, dynamic>.from(value);
    }
    return <String, dynamic>{
      'inside_coverage': false,
      'zone': null,
      'services': const <Map<String, dynamic>>[],
      'subscription': null,
    };
  }

  Future<Map<String, dynamic>> currentOperatingContext() async {
    final value = await supabase.rpc('current_operating_context');
    if (value is Map) return Map<String, dynamic>.from(value);
    return <String, dynamic>{};
  }

  Future<String?> setMyZoneFromLocation({
    required double latitude,
    required double longitude,
  }) async {
    final value = await supabase.rpc(
      'set_my_zone_from_location',
      params: {
        'p_lat': latitude,
        'p_lng': longitude,
      },
    );
    return value?.toString();
  }

  Future<List<Map<String, dynamic>>> serviceCatalogForLocation({
    required double latitude,
    required double longitude,
    String audience = 'passenger',
  }) async {
    final context = await zoneContext(
      latitude: latitude,
      longitude: longitude,
      audience: audience,
    );
    final raw = context['services'];
    if (raw is! List) return const <Map<String, dynamic>>[];
    return raw
        .whereType<Map>()
        .map((row) => Map<String, dynamic>.from(row))
        .toList();
  }

  Future<Map<String, dynamic>> quoteServiceFareForLocation({
    required String serviceKey,
    required num distanceKm,
    required int durationMinutes,
    required double latitude,
    required double longitude,
    double? destinationLatitude,
    double? destinationLongitude,
    String priceMode = 'offer',
    // Viaje programado: la tarifa por horario (p. ej. nocturna) es la de la hora del viaje.
    DateTime? scheduledFor,
  }) async {
    final value = await supabase.rpc(
      scheduledFor == null
          ? 'quote_service_fare_for_location'
          : 'quote_service_fare_for_location_at_v1',
      params: {
        if (scheduledFor != null) 'p_at': scheduledFor.toUtc().toIso8601String(),
        'p_service_key': serviceKey,
        'p_distance_km': distanceKm,
        'p_duration_minutes': durationMinutes,
        'p_lat': latitude,
        'p_lng': longitude,
        // Zonas especiales (aeropuerto/terminal): el destino también cuenta.
        if (destinationLatitude != null && destinationLongitude != null) ...{
          'p_dest_lat': destinationLatitude,
          'p_dest_lng': destinationLongitude,
        },
        // Tarifa de precio fijo (si el servicio no la tiene, usa la de ofertas).
        if (priceMode == 'fixed') 'p_price_mode': 'fixed',
      },
    );
    if (value is Map) return Map<String, dynamic>.from(value);
    return <String, dynamic>{};
  }

  Future<Map<String, dynamic>> specialFareForRoute({
    required String serviceKey,
    required double pickupLatitude,
    required double pickupLongitude,
    required double destinationLatitude,
    required double destinationLongitude,
  }) async {
    final value = await supabase.rpc(
      'special_fare_for_my_route',
      params: {
        'p_service_key': serviceKey,
        'p_pickup_lat': pickupLatitude,
        'p_pickup_lng': pickupLongitude,
        'p_destination_lat': destinationLatitude,
        'p_destination_lng': destinationLongitude,
      },
    );
    if (value is Map) return Map<String, dynamic>.from(value);
    return <String, dynamic>{'matched': false};
  }

  Future<Map<String, dynamic>> driverSubscriptionCatalog() async {
    final value = await supabase.rpc('driver_subscription_catalog_for_me');
    if (value is Map) return Map<String, dynamic>.from(value);
    return <String, dynamic>{};
  }

  Future<Map<String, dynamic>> driverSubscriptionState() async {
    final value = await supabase.rpc('my_driver_subscription_state');
    if (value is Map) return Map<String, dynamic>.from(value);
    return <String, dynamic>{};
  }

  /// El backend utiliza exactamente esta decisión para conexión y ofertas.
  /// Respeta obligatoriedad por zona, planes vigentes y reglas existentes.
  /// Nunca devolver permiso por defecto si no hay sesión o RPC válido.
  Future<bool> driverSubscriptionAllowsDispatch() async {
    final driverId = supabase.auth.currentUser?.id;
    if (driverId == null) throw StateError('Sesión requerida');
    final response = await supabase.rpc(
      'driver_subscription_allows_dispatch',
      params: {'p_driver_id': driverId},
    );
    if (response is! bool) {
      throw StateError('No se pudo validar el acceso del conductor');
    }
    return response;
  }

  Future<Map<String, dynamic>> payDriverSubscriptionWithWallet(
    int planId,
  ) async {
    final value = await supabase.rpc(
      'pay_driver_subscription_with_country_wallet',
      params: {'p_plan_id': planId},
    );
    if (value is Map) return Map<String, dynamic>.from(value);
    return <String, dynamic>{};
  }

  Future<List<Map<String, dynamic>>> activeSecurityZones({
    bool forceRefresh = false,
  }) async {
    try {
      final config = await runtimeConfig(forceRefresh: forceRefresh);
      final raw = config['security_zones'];
      if (raw is List) {
        return raw
            .whereType<Map>()
            .map((row) => Map<String, dynamic>.from(row))
            .toList();
      }
    } catch (_) {}
    return const <Map<String, dynamic>>[];
  }

  Future<Map<String, dynamic>> geoPolicy({
    required double latitude,
    required double longitude,
    String audience = 'passenger',
  }) async {
    final value = await supabase.rpc(
      'app_geo_policy',
      params: {
        'p_lat': latitude,
        'p_lng': longitude,
        'p_for': audience,
      },
    );
    if (value is Map) return Map<String, dynamic>.from(value);
    return <String, dynamic>{
      'coverage_enforced': false,
      'inside_coverage': true,
      'security_zones': const <Map<String, dynamic>>[],
    };
  }


  Future<Map<String, dynamic>> appSettings({
    bool forceRefresh = false,
  }) async {
    try {
      final config = await runtimeConfig(forceRefresh: forceRefresh);
      final settings = config['settings'];
      if (settings is Map) {
        return Map<String, dynamic>.from(settings);
      }
    } catch (_) {}

    final row = await supabase
        .from('app_settings')
        .select()
        .eq('id', true)
        .maybeSingle();
    if (row == null) {
      return <String, dynamic>{
        'currency': 'BOB',
        'commission_percent': 0,
        'allow_cash': true,
        'allow_card': false,
        'allow_wallet': false,
      };
    }
    return Map<String, dynamic>.from(row);
  }


  Future<List<Map<String, dynamic>>> walletTransactions() async {
    final rows = await supabase.rpc(
      'my_country_wallet_transactions_v2',
      params: {'p_channel': runtimeChannel},
    );
    if (rows is! List) {
      throw StateError('No pudimos cargar tus movimientos. Inténtalo de nuevo.');
    }
    return rows
        .whereType<Map>()
        .map((row) => Map<String, dynamic>.from(row))
        .toList();
  }

  // Payments are created/verified by the authenticated Edge Function.
  // It never trusts a paid flag supplied by the app.
  Future<Map<String, dynamic>> _driverWalletGateway(
    Map<String, dynamic> payload,
  ) async {
    final response = await supabase.functions.invoke(
      'driver-wallet-gateway', body: payload,
    );
    final row = response.data;
    final result = row is Map
        ? Map<String, dynamic>.from(row)
        : <String, dynamic>{};
    if (result['ok'] != true) {
      throw StateError(result['error']?.toString() ??
          'La pasarela de pago no está disponible.');
    }
    return result;
  }

  Future<Map<String, dynamic>> createDriverWalletGateway(num amount) =>
      _driverWalletGateway({'action': 'create', 'amount': amount});

  Future<Map<String, dynamic>> createCancellationDebtGateway() =>
      _driverWalletGateway({
        'action': 'create',
        'purpose': 'cancellation_debt',
      });

  /// Pago por QR previo para pedir otro mototaxi mientras ya hay un viaje activo.
  Future<Map<String, dynamic>> createExtraTripPrepayGateway(num amount) =>
      _driverWalletGateway({
        'action': 'create',
        'purpose': 'extra_trip_prepay',
        'amount': amount,
      });

  /// Solo cuentas de Prueba: recarga la billetera del conductor sin cobrar.
  Future<void> simulateDriverTopup(num amount) async {
    await supabase.rpc(
      'preview_simulate_driver_topup_v1',
      params: {'p_amount': amount},
    );
  }

  /// Solo cuentas de Prueba: abona dinero de prueba como si se hubiera pagado el QR.
  Future<void> simulateExtraTripPrepay(num amount) async {
    await supabase.rpc(
      'preview_simulate_extra_trip_prepay_v1',
      params: {'p_amount': amount},
    );
  }

  /// Estado de los viajes adicionales (interruptor del panel, límite, saldo).
  Future<Map<String, dynamic>> extraTripStatus({num? amount}) async {
    final value = await supabase.rpc(
      'passenger_extra_trip_status_v1',
      params: {'p_amount': amount},
    );
    if (value is! Map) {
      throw StateError('No se pudo consultar los viajes adicionales.');
    }
    return Map<String, dynamic>.from(value);
  }

  /// Viajes y solicitudes activas del pasajero (el original y los adicionales).
  Future<List<Map<String, dynamic>>> extraTrips() async {
    final value = await supabase.rpc('passenger_extra_trips_v1');
    if (value is! List) return const [];
    return value
        .whereType<Map>()
        .map((row) => Map<String, dynamic>.from(row))
        .toList();
  }

  /// Servicios activos en la ciudad del conductor (`ride`, `parcel`, `market`);
  /// null si no se pudo consultar.
  Future<Set<String>?> driverActiveServices() async {
    try {
      final value = await supabase.rpc(
        'my_driver_work_permissions',
        params: {'p_channel': runtimeChannel},
      );
      if (value is! List) return null;
      return {
        for (final row in value.whereType<Map>())
          if (row['enabled'] != false) row['service_key'].toString(),
      };
    } catch (_) {
      return null;
    }
  }

  /// Viajes, envíos y pedidos activos del pasajero («En curso» del inicio).
  Future<List<Map<String, dynamic>>> activeServices() async {
    final value = await supabase.rpc(
      'passenger_active_services_v1',
      params: {'p_channel': runtimeChannel},
    );
    if (value is! List) throw StateError('No se pudo consultar lo que está en curso.');
    return value
        .whereType<Map>()
        .map((row) => Map<String, dynamic>.from(row))
        .toList();
  }

  Future<Map<String, dynamic>> myCancellationFeeDebts() async {
    final value = await supabase.rpc(
      'my_cancellation_fee_debts_v1',
      params: {'p_channel': runtimeChannel},
    );
    if (value is! Map) {
      throw StateError('No se pudieron consultar deudas de cancelación.');
    }
    return Map<String, dynamic>.from(value);
  }

  Future<Map<String, dynamic>> myAdminWalletAdjustmentDebts() async {
    final value = await supabase.rpc(
      'my_admin_wallet_adjustment_debts_v1',
      params: {'p_channel': runtimeChannel},
    );
    if (value is! Map) {
      throw StateError('No se pudieron consultar los ajustes pendientes.');
    }
    return Map<String, dynamic>.from(value);
  }

  Future<Map<String, dynamic>> simulatePreviewAdminAdjustmentPayment() async {
    final value = await supabase.rpc(
      'preview_settle_admin_adjustment_debts_v1',
    );
    if (value is! Map) {
      throw StateError('No se pudo simular el pago del ajuste.');
    }
    return Map<String, dynamic>.from(value);
  }

  Future<Map<String, dynamic>> simulatePreviewCancellationDebtPayment() async {
    final value = await supabase.rpc('preview_settle_cancellation_debts_v1');
    if (value is! Map) {
      throw StateError('No se pudo simular el pago de Prueba.');
    }
    return Map<String, dynamic>.from(value);
  }

  Future<Map<String, dynamic>> checkDriverWalletGateway(String id) =>
      _driverWalletGateway({'action': 'status', 'checkout_id': id});

  Future<Map<String, dynamic>?> pendingDriverWalletGateway() async {
    final response = await _driverWalletGateway({'action': 'pending'});
    final raw = response['checkout'];
    return raw is Map ? Map<String, dynamic>.from(raw) : null;
  }

  Future<String> requestWalletTopup(num amount) async {
    final result = await supabase.rpc(
      'request_country_wallet_topup_v2',
      params: {
        'p_amount': amount,
        'p_channel': runtimeChannel,
      },
    );
    return result.toString();
  }

  /// Estado del retiro de saldo del conductor (retirable, reglas de la zona e
  /// historial). `enabled: false` cuando el interruptor está apagado.
  Future<Map<String, dynamic>> driverWithdrawalStatus() async {
    final row = await supabase.rpc('driver_withdrawal_status_v1');
    if (row is! Map) return const <String, dynamic>{'enabled': false};
    return Map<String, dynamic>.from(row);
  }

  Future<Map<String, dynamic>> requestDriverWithdrawal({
    required double amount,
    required String method,
    required Map<String, dynamic> details,
  }) async {
    final row = await supabase.rpc('request_driver_withdrawal_v2', params: {
      'p_amount': amount,
      'p_method': method,
      'p_details': details,
    });
    if (row is! Map) {
      throw StateError('No pudimos registrar el retiro. Inténtalo de nuevo.');
    }
    return Map<String, dynamic>.from(row);
  }

  /// Sube la imagen del QR de cobro a la carpeta propia del bucket privado.
  Future<String> uploadWithdrawalQr(
    Uint8List bytes,
    String ext,
    String contentType,
  ) async {
    final path = '$userId/${DateTime.now().millisecondsSinceEpoch}.$ext';
    await supabase.storage.from('withdrawal-qr').uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(contentType: contentType, cacheControl: '0'),
        );
    return path;
  }

  /// Tutoriales en video de la zona del conductor (con su progreso).
  Future<Map<String, dynamic>> driverTutorialGate() async {
    final row = await supabase.rpc('driver_tutorial_gate_v1');
    return row is Map ? Map<String, dynamic>.from(row) : <String, dynamic>{};
  }

  Future<Map<String, dynamic>> driverTutorials() async {
    final row = await supabase.rpc('driver_tutorials_v1');
    if (row is! Map) return const <String, dynamic>{'items': [], 'new_count': 0};
    return Map<String, dynamic>.from(row);
  }

  Future<void> driverTutorialProgress(
      String tutorialId, int seconds, bool completed) async {
    await supabase.rpc('driver_tutorial_progress_v1', params: {
      'p_tutorial_id': tutorialId,
      'p_progress_seconds': seconds,
      'p_completed': completed,
    });
  }

  Future<String> tutorialSignedUrl(String path) =>
      supabase.storage.from('driver-tutorials').createSignedUrl(path, 3600);

  Future<Map<String, String>> tutorialSignedUrls(List<String> paths) async {
    final rows = await supabase.storage
        .from('driver-tutorials')
        .createSignedUrls(paths, 3600);
    return {
      for (final r in rows)
        if (r.signedUrl.isNotEmpty) r.path: r.signedUrl,
    };
  }

  Future<List<Map<String, dynamic>>> walletTopupRequests() async {
    final rows = await supabase.rpc(
      'my_country_wallet_topups_v2',
      params: {'p_channel': runtimeChannel},
    );
    if (rows is! List) return const <Map<String, dynamic>>[];
    return rows
        .whereType<Map>()
        .map((row) => Map<String, dynamic>.from(row))
        .toList();
  }

  Future<List<Map<String, dynamic>>> supportMessages() async {
    final rows = await supabase
        .from('support_messages')
        .select('sender_role,body')
        .eq('user_id', userId)
        .order('created_at');
    return List<Map<String, dynamic>>.from(rows);
  }

  Future<void> sendSupportMessage(String body) async {
    final text = body.trim();
    if (text.isEmpty) return;
    await supabase.from('support_messages').insert({
      'user_id': userId,
      'sender_id': userId,
      'sender_role': 'user',
      'body': text,
      'read_by_user': true,
      'read_by_admin': false,
    });
  }

  Future<List<Map<String, dynamic>>> messages({
    String? tripId,
    String? deliveryId,
  }) async {
    var query = supabase.from('service_messages').select();
    if (tripId != null) query = query.eq('trip_id', tripId);
    if (deliveryId != null) query = query.eq('delivery_id', deliveryId);
    final rows = await query.order('created_at');
    return List<Map<String, dynamic>>.from(rows);
  }

  Future<void> sendMessage({
    String? tripId,
    String? deliveryId,
    required String body,
  }) async {
    await supabase.from('service_messages').insert({
      'trip_id': tripId,
      'delivery_id': deliveryId,
      'sender_id': userId,
      'body': body.trim(),
    });
  }

  Future<List<Map<String, dynamic>>> savedAddresses() async {
    final rows = await supabase
        .from('saved_addresses')
        .select()
        .eq('user_id', userId)
        .order('created_at');
    return List<Map<String, dynamic>>.from(rows);
  }

  Future<void> addSavedAddress({
    required String label,
    required String address,
    double? latitude,
    double? longitude,
  }) async {
    await supabase.from('saved_addresses').insert({
      'user_id': userId,
      'label': label,
      'address': address,
      'latitude': latitude,
      'longitude': longitude,
    });
  }

  Future<void> deleteSavedAddress(String addressId) async {
    await supabase
        .from('saved_addresses')
        .delete()
        .eq('id', addressId)
        .eq('user_id', userId);
  }

  Future<List<Map<String, dynamic>>> trustedContacts() async {
    final rows = await supabase
        .from('trusted_contacts')
        .select()
        .eq('user_id', userId)
        .order('created_at');
    return List<Map<String, dynamic>>.from(rows);
  }

  Future<void> addTrustedContact({required String name, required String phone}) async {
    await supabase.from('trusted_contacts').insert({
      'user_id': userId,
      'name': name,
      'phone': phone,
    });
  }

  Future<void> updateTrustedContact({
    required String id,
    required String name,
    required String phone,
  }) async {
    await supabase
        .from('trusted_contacts')
        .update({'name': name, 'phone': phone})
        .eq('id', id)
        .eq('user_id', userId);
  }

  Future<void> deleteTrustedContact(String id) async {
    await supabase
        .from('trusted_contacts')
        .delete()
        .eq('id', id)
        .eq('user_id', userId);
  }

  Future<void> createEmergency({
    String? tripId,
    String? deliveryId,
    double? latitude,
    double? longitude,
  }) async {
    await supabase.rpc('raise_emergency', params: {
      'p_trip_id': tripId,
      'p_delivery_id': deliveryId,
      'p_latitude': latitude,
      'p_longitude': longitude,
    });
  }

  Future<Map<String, dynamic>> deleteMyAccount() async {
    final result = await supabase.rpc('delete_my_account');
    if (result is Map) {
      return Map<String, dynamic>.from(result);
    }
    return <String, dynamic>{'deleted': result == true};
  }

  Future<List<Map<String, dynamic>>> myNotifications() async {
    final rows = await supabase
        .from('notifications')
        .select()
        .eq('user_id', userId)
        .eq('type', 'admin_announcement')
        .order('created_at', ascending: false);
    return List<Map<String, dynamic>>.from(rows);
  }

  /// Avisos de la empresa (eventos, novedades, comunicados) y alertas de la
  /// cuenta. El servidor filtra por entorno, zona y audiencia.
  Future<List<Map<String, dynamic>>> myAnnouncements() async {
    final value = await supabase.rpc(
      'my_announcements_v1',
      params: {'p_channel': runtimeChannel, 'p_limit': 150},
    );
    if (value is! List) return const [];
    return value
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  Future<int> unreadAnnouncementsCount() async {
    final value = await supabase.rpc(
      'my_announcements_unread_v1',
      params: {'p_channel': runtimeChannel},
    );
    return value is num ? value.toInt() : 0;
  }

  Future<void> markAnnouncementRead(String id) async {
    await supabase.rpc(
      'announcement_mark_read_v1',
      params: {'p_id': id, 'p_channel': runtimeChannel},
    );
  }

  /// Reunión «En directo» (Google Meet) activa para este usuario, o `null`.
  Future<Map<String, dynamic>?> myLiveMeeting() async {
    final value = await supabase.rpc(
      'my_live_meeting_v1',
      params: {'p_channel': runtimeChannel},
    );
    return value is Map ? Map<String, dynamic>.from(value) : null;
  }

  Future<void> joinLiveMeeting(String id) async {
    await supabase.rpc('live_meeting_join_v1', params: {'p_id': id});
  }

  Future<List<Map<String, dynamic>>> marketplaceAvailableZones() async {
    final row = await supabase.rpc(
      'marketplace_available_zones',
      params: {'p_channel': runtimeChannel},
    );
    if (row is! List) return const [];
    return row
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  Future<Map<String, dynamic>> marketplaceHomeV2({
    String? zoneId,
    double? latitude,
    double? longitude,
    String? addressId,
  }) async {
    final row = await supabase.rpc(
      'marketplace_home_v2',
      params: {
        'p_channel': runtimeChannel,
        'p_zone_id': zoneId,
        'p_lat': latitude,
        'p_lng': longitude,
        'p_address_id': addressId,
      },
    );
    final result = row is Map
        ? Map<String, dynamic>.from(row)
        : <String, dynamic>{};
    final resolvedZone = result['zone'] is Map
        ? (result['zone'] as Map)['id']?.toString()
        : zoneId;
    if (result['enabled'] == true && resolvedZone != null) {
      final extras = await supabase.rpc(
        'marketplace_delivery_extras_v2',
        params: {
          'p_zone_id': resolvedZone,
          'p_channel': runtimeChannel,
        },
      );
      if (extras is Map) {
        final map = Map<String, dynamic>.from(extras);
        result['preference_tags'] = map['preference_tags'];
        result['available_coupons'] = map['available_coupons'];
      }
    }
    return result;
  }

  Future<List<Map<String, dynamic>>> marketplaceSavedAddressesV2({
    String? zoneId,
  }) async {
    final row = await supabase.rpc(
      'marketplace_saved_addresses_v2',
      params: {'p_zone_id': zoneId},
    );
    if (row is! List) return const [];
    return row
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  Future<Map<String, dynamic>> marketplaceAddSavedAddressV2({
    required String label,
    required String address,
    double? latitude,
    double? longitude,
    String? zoneId,
    String? instructions,
    bool makeDefault = false,
  }) async {
    final row = await supabase.rpc(
      'marketplace_add_saved_address_v2',
      params: {
        'p_label': label,
        'p_address': address,
        'p_lat': latitude,
        'p_lng': longitude,
        'p_zone_id': zoneId,
        'p_instructions': instructions,
        'p_make_default': makeDefault,
      },
    );
    return row is Map
        ? Map<String, dynamic>.from(row)
        : <String, dynamic>{};
  }

  Future<Map<String, dynamic>> marketplaceCategoryFeedV2({
    required String categoryKey,
    String? zoneId,
    String sort = 'recommended',
    bool onlyDeals = false,
    bool onlyPlus = false,
    int? maxEta,
  }) async {
    final row = await supabase.rpc(
      'marketplace_category_feed_v2',
      params: {
        'p_category_key': categoryKey,
        'p_channel': runtimeChannel,
        'p_zone_id': zoneId,
        'p_sort': sort,
        'p_only_deals': onlyDeals,
        'p_only_plus': onlyPlus,
        'p_max_eta': maxEta,
      },
    );
    return row is Map
        ? Map<String, dynamic>.from(row)
        : <String, dynamic>{};
  }

  /// Inicio propio de un servicio (`restaurants`, `markets`): banners,
  /// categorías con foto, secciones, locales y productos de ese servicio.
  /// Portada de Restaurante o Súper: anuncios, categorías, locales y productos.
  Future<Map<String, dynamic>> marketplaceServiceCoverV1({
    required String categoryKey,
    String? zoneId,
  }) async {
    final row = await supabase.rpc(
      'marketplace_service_cover_v1',
      params: {
        'p_category_key': categoryKey,
        'p_channel': runtimeChannel,
        'p_zone_id': zoneId,
      },
    );
    final result = row is Map
        ? Map<String, dynamic>.from(row)
        : <String, dynamic>{};
    final resolvedZone = result['zone_id']?.toString() ?? zoneId;
    if (result['enabled'] == true && resolvedZone != null) {
      try {
        final extras = await supabase.rpc(
          'marketplace_delivery_extras_v2',
          params: {'p_zone_id': resolvedZone, 'p_channel': runtimeChannel},
        );
        if (extras is Map) {
          result['preference_tags'] = extras['preference_tags'];
        }
      } catch (_) {
        // Sin preferencias: las secciones «preferences» quedan vacías.
      }
    }
    return result;
  }

  /// Local de un enlace `/local/<nombre>`. Null = no disponible.
  Future<Map<String, dynamic>?> marketplaceStoreBySlug(String slug) async {
    final row = await supabase.rpc(
      'marketplace_store_by_slug_v1',
      params: {'p_slug': slug},
    );
    return row is Map ? Map<String, dynamic>.from(row) : null;
  }

  Future<Map<String, dynamic>> marketplaceMerchantDetailV2(
    String merchantId,
  ) async {
    final row = await supabase.rpc(
      'marketplace_merchant_detail_v2',
      params: {
        'p_merchant_id': merchantId,
        'p_channel': runtimeChannel,
      },
    );
    return row is Map
        ? Map<String, dynamic>.from(row)
        : <String, dynamic>{};
  }

  Future<Map<String, dynamic>> marketplaceProductDetailV2(
    String productId,
  ) async {
    final row = await supabase.rpc(
      'marketplace_product_detail_v2',
      params: {
        'p_product_id': productId,
        'p_channel': runtimeChannel,
      },
    );
    return row is Map
        ? Map<String, dynamic>.from(row)
        : <String, dynamic>{};
  }

  Future<Map<String, dynamic>> marketplaceQuoteV2({
    required String merchantId,
    required List<Map<String, dynamic>> items,
    double distanceKm = 0,
    double tip = 0,
    bool priority = false,
    String? couponCode,
    double donation = 0,
  }) async {
    final row = await supabase.rpc(
      'marketplace_quote_order_v2',
      params: {
        'p_merchant_id': merchantId,
        'p_items': items,
        'p_distance_km': distanceKm,
        'p_tip': tip,
        'p_priority': priority,
        'p_coupon_code': couponCode,
        'p_donation': donation,
        'p_channel': runtimeChannel,
      },
    );
    return row is Map
        ? Map<String, dynamic>.from(row)
        : <String, dynamic>{};
  }

  Future<Map<String, dynamic>> marketplaceCreateOrderV2({
    required String merchantId,
    required List<Map<String, dynamic>> items,
    required String paymentMethod,
    required String dropoffAddress,
    double? dropoffLatitude,
    double? dropoffLongitude,
    String? savedAddressId,
    double distanceKm = 0,
    double tip = 0,
    bool priority = false,
    String? couponCode,
    String? merchantNote,
    String? deliveryInstructions,
    String deliveryOption = 'door',
    double donation = 0,
    String? billingProfileId,
  }) async {
    final row = await supabase.rpc(
      'marketplace_create_order_v2',
      params: {
        'p_merchant_id': merchantId,
        'p_items': items,
        'p_distance_km': distanceKm,
        'p_tip': tip,
        'p_priority': priority,
        'p_payment_method': paymentMethod,
        'p_dropoff_address': dropoffAddress,
        'p_dropoff_lat': dropoffLatitude,
        'p_dropoff_lng': dropoffLongitude,
        'p_saved_address_id': savedAddressId,
        'p_merchant_note': merchantNote,
        'p_delivery_instructions': deliveryInstructions,
        'p_delivery_option': deliveryOption,
        'p_coupon_code': couponCode,
        'p_donation': donation,
        'p_billing_profile_id': billingProfileId,
        'p_channel': runtimeChannel,
      },
    );
    return row is Map
        ? Map<String, dynamic>.from(row)
        : <String, dynamic>{};
  }

  Future<Map<String, dynamic>?> marketplacePendingGlobalQrOrder() async {
    final row = await supabase.rpc('marketplace_pending_global_qr_order');
    if (row is! Map) return null;
    return Map<String, dynamic>.from(row);
  }

  Future<List<Map<String, dynamic>>> marketplaceDeliveryNotifications({
    String? countryCode,
    int limit = 80,
  }) async {
    final row = await supabase.rpc(
      'marketplace_delivery_notifications_v2',
      params: {
        'p_country_code': countryCode,
        'p_limit': limit,
      },
    );
    if (row is! List) return const [];
    return row
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  Future<List<Map<String, dynamic>>> marketplaceMyOrdersV2({
    String? countryCode,
    int limit = 80,
  }) async {
    final row = await supabase.rpc(
      'marketplace_my_orders_v2',
      params: {
        'p_country_code': countryCode,
        'p_limit': limit,
      },
    );
    if (row is! List) return const [];
    return row
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  Future<void> marketplaceMarkNotificationRead(
    String notificationId,
  ) async {
    await supabase.rpc(
      'marketplace_mark_notification_read',
      params: {'p_notification_id': notificationId},
    );
  }

  Future<Map<String, dynamic>?> marketplaceBillingProfile(
    String countryCode,
  ) async {
    final rows = await supabase
        .from('marketplace_billing_profiles')
        .select()
        .eq('user_id', userId)
        .eq('country_code', countryCode.toUpperCase())
        .limit(1);
    if (rows.isEmpty) return null;
    return Map<String, dynamic>.from(rows.first as Map);
  }

  Future<Map<String, dynamic>> marketplaceUpsertBillingProfile({
    required String countryCode,
    required String legalName,
    String? taxId,
    String? email,
    String? billingAddress,
  }) async {
    final row = await supabase.rpc(
      'marketplace_upsert_billing_profile',
      params: {
        'p_country_code': countryCode,
        'p_legal_name': legalName,
        'p_tax_id': taxId,
        'p_email': email,
        'p_billing_address': billingAddress,
      },
    );
    return row is Map
        ? Map<String, dynamic>.from(row)
        : <String, dynamic>{};
  }

  Future<Map<String, dynamic>> marketplaceIssueOrderCode({
    required String orderId,
    required String kind,
  }) async {
    final row = await supabase.rpc(
      'marketplace_issue_order_code',
      params: {'p_order_id': orderId, 'p_kind': kind},
    );
    return row is Map
        ? Map<String, dynamic>.from(row)
        : <String, dynamic>{};
  }

  /// El repartidor entrega el pedido de restaurante con el código del cliente.
  /// Devuelve `ok: true` si quedó entregado, o `ok: false` y `reason`
  /// (`wrong_code`, `no_code`, `too_many`) sin entregar.
  Future<Map<String, dynamic>> marketplaceDriverDeliverWithCode({
    required String deliveryId,
    required String code,
  }) async {
    final row = await supabase.rpc(
      'marketplace_driver_deliver_with_code_v1',
      params: {
        'p_delivery_id': deliveryId,
        'p_code': code,
        'p_channel': runtimeChannel,
      },
    );
    return row is Map
        ? Map<String, dynamic>.from(row)
        : <String, dynamic>{};
  }

  Future<Map<String, dynamic>> marketplaceVerifyOrderCode({
    required String orderId,
    required String kind,
    required String code,
  }) async {
    final row = await supabase.rpc(
      'marketplace_verify_order_code',
      params: {
        'p_order_id': orderId,
        'p_kind': kind,
        'p_code': code,
      },
    );
    return row is Map
        ? Map<String, dynamic>.from(row)
        : <String, dynamic>{};
  }

  Future<Map<String, dynamic>> marketplaceSubmitReview({
    required String orderId,
    required int rating,
    String? comment,
    String? productId,
  }) async {
    final row = await supabase.rpc(
      'marketplace_submit_review',
      params: {
        'p_order_id': orderId,
        'p_rating': rating,
        'p_comment': comment,
        'p_product_id': productId,
      },
    );
    return row is Map
        ? Map<String, dynamic>.from(row)
        : <String, dynamic>{};
  }

}


/// El teléfono ya está registrado en otra cuenta.
class PhoneAlreadyRegisteredException implements Exception {
  const PhoneAlreadyRegisteredException();

  static const String message =
      'Este número de teléfono ya está registrado en otra cuenta. '
      'Usa otro número o entra con tu cuenta existente.';

  @override
  String toString() => message;
}
