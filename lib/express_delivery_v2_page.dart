import 'dart:async';
import 'zone_services_live.dart';
import 'design/express_skeleton.dart';
import 'road_route.dart';
import 'passenger_service_bar.dart';
import 'friendly_app_error.dart';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show
        PostgresChangeEvent,
        PostgresChangeFilter,
        PostgresChangeFilterType,
        RealtimeChannel;
import 'package:url_launcher/url_launcher.dart';

import 'business_hours.dart';
import 'market_category_switch.dart';
import 'market_merchant_open.dart';
import 'market_payment_methods.dart';
import 'market_store_logic.dart';
import 'core/runtime_channel.dart';
import 'core/supabase_client.dart' show supabase;
import 'location_picker.dart';
import 'map_provider.dart';
import 'connected_center.dart' show ServiceChatPage;
import 'marketplace_order_chat.dart';
import 'driver_portrait.dart' show ExpressDriverPortrait;
import 'driver_request_card.dart' show driverRouteFit, driverRequestCardMargin;
import 'widgets/express_trip_card.dart';
import 'widgets/express_trip_panel.dart';
import 'market_qr_payment_page.dart';
import 'marketplace_checkout_page.dart';
import 'marketplace_chat_attachments.dart';
import 'delivery_customer_coupons_page.dart';
import 'delivery_photo_card.dart';
import 'delivery_route_mini_map.dart';
import 'passenger_ads.dart';
import 'passenger_in_progress.dart';
import 'content_sized_collections.dart';
import 'design/passenger_palette.dart';
import 'market_mp_payment_page.dart';
import 'services/express_service.dart';
import 'tracked_market_order.dart';
import 'trip_contact_options.dart'
    show customerCanCallCourier, openDeliveryContact;

part 'market_store_page.dart';
part 'market_service_home.dart';
part 'market_cover.dart';
part 'passenger_home_feed.dart';

/// Colores del pedido: todos salen de la paleta única del pasajero
/// (lib/design/passenger_palette.dart); el modo oscuro se conserva.
const _dBlue = PassengerPalette.blue;

/// Azul de marca Express para botones llenos, portadas y barras.
Color _dBrand(BuildContext context) => PassengerPalette.accent(context);

Color _dBrandSoft(BuildContext context) => PassengerPalette.accentSoft(context);

Color _dAmber(BuildContext context) =>
    _dDark(context) ? const Color(0xFFE0A93F) : const Color(0xFFB7791F);

Color _dAmberSoft(BuildContext context) =>
    _dDark(context) ? const Color(0xFF2F2511) : const Color(0xFFFBF3E2);

bool _dDark(BuildContext context) => PassengerPalette.isDark(context);

Color _dCanvas(BuildContext context) =>
    _dDark(context) ? PassengerPalette.surface(context) : PassengerPalette.gray;

Color _dSurface(BuildContext context) => PassengerPalette.surface(context);

Color _dSurfaceAlt(BuildContext context) => PassengerPalette.soft(context);

Color _dText(BuildContext context) => PassengerPalette.text(context);

Color _dMutedText(BuildContext context) => PassengerPalette.muted(context);

Color _dBorderColor(BuildContext context) => PassengerPalette.border(context);

Color _dSoftBlue(BuildContext context) => PassengerPalette.accentSoft(context);

double _dNumber(Object? value) {
  if (value is num) return value.toDouble();
  return double.tryParse(value?.toString() ?? '') ?? 0;
}

List<Map<String, dynamic>> _dRows(Object? value) {
  if (value is! List) return const [];
  return value
      .whereType<Map>()
      .map((row) => Map<String, dynamic>.from(row))
      .toList();
}

String _dMoney(Object? value, Object? currencyRaw) {
  final amount = _dNumber(value);
  final currency = (currencyRaw?.toString() ?? 'CLP').toUpperCase();
  if (currency == 'CLP') {
    final raw = amount.round().toString();
    final grouped = raw.replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (_) => '.',
    );
    return '\$ ' + grouped;
  }
  if (currency == 'BOB') {
    final shown = amount == amount.roundToDouble()
        ? amount.toStringAsFixed(0)
        : amount.toStringAsFixed(2);
    return 'Bs ' + shown;
  }
  return currency + ' ' + amount.toStringAsFixed(2);
}

String _dDate(Object? raw) {
  final date = DateTime.tryParse(raw?.toString() ?? '')?.toLocal();
  if (date == null) return '';
  final d = date.day.toString().padLeft(2, '0');
  final m = date.month.toString().padLeft(2, '0');
  return d + '/' + m + '/' + date.year.toString();
}

double _distanceKm(double? lat1, double? lng1, double? lat2, double? lng2) {
  if (lat1 == null || lng1 == null || lat2 == null || lng2 == null) {
    return 0;
  }
  const radius = 6371.0;
  double rad(double d) => d * math.pi / 180;
  final dLat = rad(lat2 - lat1);
  final dLng = rad(lng2 - lng1);
  final a =
      math.sin(dLat / 2) * math.sin(dLat / 2) +
      math.cos(rad(lat1)) *
          math.cos(rad(lat2)) *
          math.sin(dLng / 2) *
          math.sin(dLng / 2);
  return radius * 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
}

class DeliveryCartItem {
  final Map<String, dynamic> product;
  final List<String> modifierIds;
  final List<Map<String, dynamic>> modifiers;
  final String note;
  int quantity;
  final double unitPrice;

  DeliveryCartItem({
    required this.product,
    required this.modifierIds,
    required this.modifiers,
    required this.note,
    required this.quantity,
    required this.unitPrice,
  });

  String get productId => product['id'].toString();
  String get merchantId => product['merchant_id'].toString();

  String get lineKey {
    final ids = [...modifierIds]..sort();
    return productId + '|' + ids.join(',') + '|' + note.trim();
  }

  double get total => unitPrice * quantity;

  Map<String, dynamic> toRpc() => {
    'product_id': productId,
    'quantity': quantity,
    'modifier_ids': modifierIds,
    'note': note,
  };

  Map<String, dynamic> toJson() => {
    'product': product,
    'modifier_ids': modifierIds,
    'modifiers': modifiers,
    'note': note,
    'quantity': quantity,
    'unit_price': unitPrice,
  };
}

/// Carrito guardado con [DeliveryCartItem.toJson]. Si no se entiende, vacío.
List<DeliveryCartItem> deliveryCartFromJson(String raw) {
  try {
    return [
      for (final row in _dRows(jsonDecode(raw)))
        DeliveryCartItem(
          product: Map<String, dynamic>.from(row['product'] as Map),
          modifierIds: (row['modifier_ids'] as List).cast<String>().toList(),
          modifiers: _dRows(row['modifiers']),
          note: row['note'].toString(),
          quantity: row['quantity'] as int,
          unitPrice: _dNumber(row['unit_price']),
        ),
    ];
  } catch (_) {
    return [];
  }
}

/// Qué pasa con el dinero de un pedido pagado que canceló el local.
String marketCancelRefundText({
  required String? paymentStatus,
  required String? refundStatus,
  required String amount,
}) {
  if (paymentStatus == 'refunded' || refundStatus == 'refunded') {
    return 'Te devolvimos $amount que habías pagado.';
  }
  return switch (refundStatus) {
    'none' => 'No corresponde reembolso. Puedes escribir al local o a Soporte.',
    'pending' => 'Express revisará la devolución.',
    _ => 'Te devolverán $amount que ya pagaste.',
  };
}

/// Agrega una línea al carrito; devuelve false si el cliente no quiso vaciarlo.
typedef DeliveryAddItem = Future<bool> Function(DeliveryCartItem item);

/// «Te faltan X para la compra mínima», o null si ya se puede pedir.
/// [subtotal] es el total de productos del carrito (sin envío ni cupón).
String? marketMinimumMissing(
  double subtotal,
  Object? minimum,
  Object? currency,
) {
  final min = _dNumber(minimum);
  if (min <= 0 || subtotal >= min - 0.001) return null;
  return 'Te faltan ${_dMoney(min - subtotal, currency)} para la compra mínima';
}

/// El cliente puede cancelar hasta que el local acepte y sin nada pagado.
bool marketOrderCustomerCanCancel(Map<String, dynamic> order) =>
    const {'pending', 'awaiting_payment', 'awaiting_merchant'}
        .contains(order['status']?.toString()) &&
    order.containsKey('accepted_at') &&
    order['accepted_at'] == null &&
    !const {'paid', 'under_review'}
        .contains(order['payment_status']?.toString()) &&
    order['transfer_submitted_at'] == null;

/// Id de «Ubicación actual» en la hoja de direcciones.
const String kMarketCurrentPlace = 'current';

/// Dirección en una línea para debajo del título: calle y número, con el
/// nombre delante si es una dirección guardada («Casa · Bolívar 471»).
String marketPlaceLine(Map<String, dynamic> place) {
  final street = (place['address']?.toString() ?? '')
      .split(',')
      .first
      .trim()
      .replaceFirst(RegExp(r'^calle ', caseSensitive: false), '');
  final label = place['label']?.toString().trim() ?? '';
  if (place['current'] == true || label.isEmpty) return street;
  return street.isEmpty ? label : '$label · $street';
}

/// Pantallas de compra (local, listas, carrito y pago): se cierran si el
/// servicio se apaga en la ciudad.
const String kMarketShoppingRoute = 'market-shopping';

/// Carrito compartido entre las páginas de Delivery: avisa a todas cuando cambia.
class SharedMarketCart extends ChangeNotifier {
  final List<DeliveryCartItem> items = <DeliveryCartItem>[];

  /// Dirección de entrega elegida: id guardado, [kMarketCurrentPlace] o null
  /// si el cliente todavía no eligió.
  String? addressId;
  String? zoneId;

  /// Ciudad del GPS la última vez: si cambia, se vuelve a la automática.
  String? gpsZoneId;
  void changed() => notifyListeners();
}

/// Web propia de un local (`/local/<nombre>`): solo ese local, sin portada, sin
/// otros locales y sin barra inferior.
class OnlyStore {
  final Map<String, dynamic> merchant;
  final bool signedIn;
  final VoidCallback onSignIn;
  final Future<void> Function() onSignOut;
  final Future<bool> Function(BuildContext context)? beforeCart;

  /// Se encendió o apagó un local o el servicio de la ciudad.
  final VoidCallback onChanged;

  const OnlyStore({
    required this.merchant,
    required this.signedIn,
    required this.onSignIn,
    required this.onSignOut,
    required this.onChanged,
    this.beforeCart,
  });

  String get id => merchant['id'].toString();
}

class ExpressDeliveryV2Page extends StatefulWidget {
  final ExpressService service;
  final double? latitude;
  final double? longitude;
  final VoidCallback? onOpenRide;
  final VoidCallback? onOpenDriver;
  final VoidCallback? onOpenServices;

  /// Pedido cuyo seguimiento se reabre al restaurar la sección tras recargar.
  final String? restoreOrderId;

  /// Categoría que se muestra directo (`restaurants`, `markets`) cuando la
  /// página vive dentro de la barra de servicios del pasajero. Null = inicio
  /// de siempre.
  final String? initialCategoryKey;

  /// Dentro de la barra de servicios: se oculta la barra inferior propia
  /// (la barra de servicios hace de navegación).
  final bool embeddedInServiceBar;

  /// Botón extra al final de la barra superior (cuenta del pasajero).
  final Widget? trailingAction;

  /// Pestaña con la que abre (0 Inicio, 3 Pedidos). Por defecto Inicio.
  final int initialTab;

  /// Carrito que sobrevive a cambiar de servicio o categoría en la barra de
  /// servicios. Null = la página usa el suyo.
  final SharedMarketCart? sharedCart;

  /// Campana de Avisos que se muestra en la portada (Restaurante / Súper).
  /// Null = la campana de siempre de esta pantalla.
  final Widget? bell;

  /// Ciudad sin Viajes ni Envíos y con Restaurante y Súper: no hay inicio donde
  /// elegir, así que la portada trae el selector. Vacío = no se muestra.
  final List<String> switchCategories;
  final ValueChanged<String>? onSwitchCategory;

  /// Esta portada hace de inicio (ciudad sin Viajes ni Envíos): muestra aquí
  /// los pedidos en curso.
  final bool showInProgress;

  /// Si viene, la página es la web propia de ese local.
  final OnlyStore? onlyStore;

  /// Filtro, local o producto con que se llega desde el inicio.
  final MarketEntry? entry;

  const ExpressDeliveryV2Page({
    super.key,
    this.onlyStore,
    this.entry,
    this.showInProgress = false,
    this.switchCategories = const [],
    this.onSwitchCategory,
    this.bell,
    this.initialTab = 0,
    this.sharedCart,
    this.restoreOrderId,
    this.initialCategoryKey,
    this.embeddedInServiceBar = false,
    this.trailingAction,
    required this.service,
    this.latitude,
    this.longitude,
    this.onOpenRide,
    this.onOpenDriver,
    this.onOpenServices,
  });

  @override
  State<ExpressDeliveryV2Page> createState() => _ExpressDeliveryV2PageState();
}

class _ExpressDeliveryV2PageState extends State<ExpressDeliveryV2Page> {
  late int tab = widget.initialTab;
  late String? zoneId =
      widget.onlyStore?.merchant['zone_id']?.toString() ??
      widget.sharedCart?.zoneId;

  /// Null = automática: la ubicación actual si está en la zona, y si no, la
  /// dirección guardada.
  late String? addressId = widget.sharedCart?.addressId;
  int revision = 0;
  Future<Map<String, dynamic>>? _homeFuture;

  /// «Ubicación actual» con su calle, y la zona donde cae.
  Map<String, dynamic>? _here;
  String? _hereZone;
  String? _hereCity;
  late String? _gpsZoneId = widget.sharedCart?.gpsZoneId;

  /// Ciudad de la dirección elegida, para decir dónde no hay servicio.
  String? _pickedCity;
  bool _locating = false;
  late final List<DeliveryCartItem> cart = widget.sharedCart?.items ?? [];

  void _onSharedCart() {
    if (mounted) setState(() {});
  }

  StreamSubscription<String>? _servicesLive;
  late final bool _live = widget.onlyStore?.signedIn ?? true;

  /// Solo pedidos: los viajes y envíos se abren desde el inicio con mapa.
  late final PassengerInProgressController _inProgress =
      PassengerInProgressController(
        load: () async => (await widget.service.activeServices())
            .where(
              (row) =>
                  row['kind'] == 'order' &&
                  // En la web de un local solo se ven los pedidos a ese local.
                  (widget.onlyStore == null ||
                      row['label'] == widget.onlyStore!.merchant['name']),
            )
            .toList(),
      );

  bool get _showsInProgress =>
      widget.showInProgress || widget.onlyStore?.signedIn == true;

  Widget? get _inProgressSection => !_showsInProgress
      ? null
      : PassengerInProgressSection(
          controller: _inProgress,
          onOpen: (item) => unawaited(
            Navigator.push<void>(
              context,
              MaterialPageRoute<void>(
                builder: (_) => marketOrderTrackingPage(
                  service: widget.service,
                  orderId: item.id,
                  categoryKey: item.service,
                ),
              ),
            ),
          ),
        );

  @override
  void dispose() {
    if (_showsInProgress) _inProgress.dispose();
    widget.sharedCart?.removeListener(_onSharedCart);
    unawaited(_servicesLive?.cancel());
    if (_live) {
      ZoneServicesLive.stop();
      MarketMerchantLive.stop();
    }
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    widget.sharedCart?.addListener(_onSharedCart);
    final embeddedCategory = widget.initialCategoryKey;
    if (embeddedCategory != null) marketOrderCategoryHint = embeddedCategory;
    unawaited(_locate());
    // Sin sesión (web de un local) no hay avisos en vivo.
    if (!_live) return;
    // Local abierto/cerrado en vivo (listas, menú, producto, carrito y pago).
    MarketMerchantLive.start(supabase);
    // Se encendió o apagó un local o el servicio: se relee sin esqueletos.
    _servicesLive = ZoneServicesLive.changes.listen((_) {
      if (mounted) setState(() => _homeFuture = null);
      widget.onlyStore?.onChanged();
    });
    ZoneServicesLive.start(supabase, ExpressRuntimeChannel.name);
    final restoreId = widget.restoreOrderId;
    if (restoreId != null && restoreId.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => _DeliveryOrderTrackingPage(
              service: widget.service,
              orderId: restoreId,
            ),
          ),
        );
      });
    }
  }

  @override
  void didUpdateWidget(covariant ExpressDeliveryV2Page old) {
    super.didUpdateWidget(old);
    if (old.latitude != widget.latitude || old.longitude != widget.longitude) {
      _homeFuture = null;
      unawaited(_locate());
    }
  }

  Future<Map<String, dynamic>> _home() => _homeFuture ??= widget.service
      .marketplaceHomeV2(
        zoneId: zoneId,
        latitude: widget.latitude,
        longitude: widget.longitude,
        addressId: addressId == kMarketCurrentPlace ? null : addressId,
      );

  /// Calle y zona de la ubicación actual, para mostrarla y entregar ahí.
  Future<void> _locate() async {
    final lat = widget.latitude, lng = widget.longitude;
    if (lat == null || lng == null) return;
    _locating = true;
    final label = ExpressMapProvider.reverseGeocodeLocationLabelCached(
      point: LatLng(lat, lng),
    ).timeout(const Duration(seconds: 8)).catchError((Object _) => null);
    String? zone, city;
    try {
      final place = await widget.service
          .zoneContext(latitude: lat, longitude: lng, persistZone: false)
          .timeout(const Duration(seconds: 8));
      if (place['inside_coverage'] == true && place['zone'] is Map) {
        zone = (place['zone'] as Map)['id']?.toString();
        city = (place['zone'] as Map)['city']?.toString();
      }
    } catch (_) {}
    final street = (await label)?.trim() ?? '';
    if (!mounted || lat != widget.latitude || lng != widget.longitude) return;
    setState(() {
      _locating = false;
      _hereZone = zone;
      _hereCity = city;
      _followGpsZone(zone);
      _here = {
        'label': 'Ubicación actual',
        'address': street.isEmpty ? 'Mi ubicación actual' : street,
        'latitude': lat,
        'longitude': lng,
        'current': true,
      };
    });
  }

  /// El teléfono cambió de ciudad: se muestran los locales de la nueva. Una
  /// dirección guardada elegida a mano se respeta.
  void _followGpsZone(String? zone) {
    if (zone == null) return;
    final moved = _gpsZoneId != null && _gpsZoneId != zone;
    _gpsZoneId = zone;
    widget.sharedCart?.gpsZoneId = zone;
    if (!moved || (addressId != null && addressId != kMarketCurrentPlace)) {
      return;
    }
    zoneId = null;
    addressId = null;
    _pickedCity = null;
    _homeFuture = null;
    revision++;
    cart.clear();
    final shared = widget.sharedCart;
    if (shared != null) {
      shared
        ..zoneId = null
        ..addressId = null;
      // Fuera de este setState: el aviso repinta las otras páginas.
      scheduleMicrotask(shared.changed);
    }
  }

  bool _hereInZone(Map<String, dynamic> home) {
    final zone = home['zone'];
    return _here != null &&
        _hereZone != null &&
        zone is Map &&
        zone['id']?.toString() == _hereZone;
  }

  /// La dirección de arriba es la misma que llega al pago.
  Map<String, dynamic> _withPlace(Map<String, dynamic> home) {
    if (home.isEmpty) return home;
    final here = _hereInZone(home) ? _here : null;
    final zone = home['zone'], saved = home['selected_address'];
    // Una dirección de otra ciudad no se propone sola para esta.
    final foreign =
        addressId == null &&
        zone is Map &&
        saved is Map &&
        (saved['zone_id'] != null || saved['latitude'] != null) &&
        saved['zone_id']?.toString() != zone['id']?.toString();
    return {
      ...home,
      if (foreign) 'selected_address': null,
      'current_place': here,
      if (here != null &&
          (addressId == null || addressId == kMarketCurrentPlace))
        'selected_address': here,
    };
  }

  void _setAddress(String? id) {
    setState(() {
      addressId = id;
      _homeFuture = null;
    });
    widget.sharedCart?.addressId = id;
  }

  int get cartCount => cart.fold<int>(0, (sum, item) => sum + item.quantity);

  String? get cartMerchantId => cart.isEmpty ? null : cart.first.merchantId;

  void _reload() => setState(() {
    revision++;
    _homeFuture = null;
  });

  Future<bool> _addCartItem(DeliveryCartItem item) async {
    if (cart.isNotEmpty && cart.first.merchantId != item.merchantId) {
      // El carrito es de un solo local: se pregunta antes de vaciarlo.
      final replace = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('¿Vaciar el carrito?'),
          content: const Text(
            'Tu carrito tiene productos de otro local. Si agregas este, se vaciará el carrito.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Vaciar y agregar'),
            ),
          ],
        ),
      );
      if (replace != true || !mounted) return false;
    }
    setState(() {
      if (cart.isNotEmpty && cart.first.merchantId != item.merchantId) {
        cart.clear();
      }
      final existing = cart.indexWhere((row) => row.lineKey == item.lineKey);
      if (existing >= 0) {
        cart[existing].quantity += item.quantity;
      } else {
        cart.add(item);
      }
    });
    widget.sharedCart?.changed();
    return true;
  }

  void _clearCart() {
    setState(cart.clear);
    widget.sharedCart?.changed();
  }

  Future<void> _pickAddressAndZone(Map<String, dynamic> home) async {
    var addresses = _dRows(home['addresses']);
    final zones = await widget.service.marketplaceAvailableZones();
    // En una ciudad sin servicio la portada no trae las direcciones.
    if (home['enabled'] == false) {
      try {
        addresses = await widget.service.marketplaceSavedAddressesV2();
      } catch (_) {}
    }
    if (!mounted) return;

    final result = await showModalBottomSheet<Map<String, String?>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: _dSurface(context),
      builder: (sheetContext) => _AddressZoneSheet(
        service: widget.service,
        zones: zones,
        addresses: addresses,
        currentPlace: _here,
        currentPlaceZoneId: _hereZone,
        currentZoneId: zoneId ?? home['zone']?['id']?.toString(),
        currentAddressId: _placeId(home),
        initialLatitude: widget.latitude,
        initialLongitude: widget.longitude,
      ),
    );

    if (result == null || !mounted) return;
    final nextZone = result['zone_id'];
    final nextAddress = result['address_id'];
    final previousZone = zoneId ?? home['zone']?['id']?.toString();
    setState(() {
      if (previousZone != null && nextZone != previousZone && cart.isNotEmpty) {
        cart.clear();
        widget.sharedCart?.changed();
      }
      zoneId = nextZone;
      addressId = nextAddress;
      _pickedCity = nextAddress == kMarketCurrentPlace
          ? _hereCity
          : result['city'];
      _homeFuture = null;
      if (nextZone != previousZone) revision++;
    });
    widget.sharedCart
      ?..zoneId = nextZone
      ..addressId = nextAddress;
  }

  /// Ciudad donde se está buscando, si se conoce.
  String? get _placeCity {
    final city = _pickedCity ?? (zoneId == null ? _hereCity : null);
    return city == null || city.isEmpty ? null : city;
  }

  /// Dirección marcada en la hoja.
  String? _placeId(Map<String, dynamic> home) {
    final place = home['selected_address'];
    if (place is! Map) return null;
    return place['current'] == true
        ? kMarketCurrentPlace
        : place['id']?.toString();
  }

  void _openNotifications(Map<String, dynamic> home) {
    final zone = home['zone'] is Map
        ? Map<String, dynamic>.from(home['zone'] as Map)
        : <String, dynamic>{};
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => _DeliveryNotificationsPage(
          service: widget.service,
          countryCode: zone['country_code']?.toString(),
        ),
      ),
    ).then((_) => _reload());
  }

  void _openCart(Map<String, dynamic> home) {
    if (cart.isEmpty) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        settings: const RouteSettings(name: kMarketShoppingRoute),
        builder: (_) => _DeliveryCartPage(
          service: widget.service,
          items: cart,
          home: home,
          onChanged: () {
            setState(() {});
            widget.sharedCart?.changed();
          },
          onClear: _clearCart,
          onAddress: _setAddress,
        ),
      ),
    ).then((_) {
      // Tras un pedido cambian los cupones y lo más pedido.
      if (mounted) setState(() => _homeFuture = null);
    });
  }

  void _openMerchant(Map<String, dynamic> merchant, Map<String, dynamic> home) {
    Navigator.push(
      context,
      MaterialPageRoute(
        settings: const RouteSettings(name: kMarketShoppingRoute),
        builder: (_) => _DeliveryMerchantPageV2(
          service: widget.service,
          merchant: merchant,
          cartCount: () => cartCount,
          onAdd: _addCartItem,
          onCart: () => _openCart(home),
          cartItems: () => cart,
          onDecrement: _decrementCartProduct,
        ),
      ),
    ).then((_) {
      if (mounted) setState(() {});
    });
  }

  bool _openingCart = false;

  /// Web de un local: para seguir al carrito hay que entrar con la cuenta.
  Future<void> _openStoreCart(OnlyStore store) async {
    if (cart.isEmpty || _openingCart) return;
    if (!store.signedIn) {
      store.onSignIn();
      return;
    }
    _openingCart = true;
    try {
      if (store.beforeCart != null && !await store.beforeCart!(context)) return;
      final home = _withPlace(await _home());
      if (!mounted) return;
      if (home['enabled'] == false) throw StateError('Local no disponible');
      _openCart(home);
    } catch (e) {
      _homeFuture = null;
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No pudimos abrir tu carrito. Intenta de nuevo.'),
        ),
      );
    } finally {
      _openingCart = false;
    }
  }

  Widget _onlyStorePage(BuildContext context, OnlyStore store) => ColoredBox(
    color: _dCanvas(context),
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 860),
        child: _belowInProgress(
          _DeliveryMerchantPageV2(
            service: widget.service,
            merchant: store.merchant,
            leading: _StoreAccountButton(
              service: widget.service,
              store: store,
            ),
            cartCount: () => cartCount,
            onAdd: _addCartItem,
            onCart: () => unawaited(_openStoreCart(store)),
            cartItems: () => cart,
            onDecrement: _decrementCartProduct,
          ),
        ),
      ),
    ),
  );

  /// Quita una unidad del producto (la última línea del carrito que lo tenga).
  void _decrementCartProduct(String productId) {
    final index = cart.lastIndexWhere((row) => row.productId == productId);
    if (index < 0) return;
    setState(() {
      if (cart[index].quantity > 1) {
        cart[index].quantity -= 1;
      } else {
        cart.removeAt(index);
      }
    });
    widget.sharedCart?.changed();
  }

  @override
  Widget build(BuildContext context) =>
      _DTheme(child: Builder(builder: _buildThemed));

  Widget _buildThemed(BuildContext context) {
    final store = widget.onlyStore;
    if (store != null) return _onlyStorePage(context, store);
    return FutureBuilder<Map<String, dynamic>>(
      key: ValueKey('delivery-v2-' + revision.toString()),
      future: _home(),
      builder: (context, snapshot) {
        final home = _withPlace(snapshot.data ?? const <String, dynamic>{});
        final loading =
            snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData;
        final zone = home['zone'] is Map
            ? Map<String, dynamic>.from(home['zone'] as Map)
            : <String, dynamic>{};
        final selectedAddress = home['selected_address'] is Map
            ? Map<String, dynamic>.from(home['selected_address'] as Map)
            : <String, dynamic>{};

        if (snapshot.hasError) {
          return Scaffold(
            appBar: AppBar(title: Text('Express Delivery')),
            body: _DeliveryError(
              error: snapshot.error.toString(),
              onRetry: _reload,
            ),
          );
        }

        if (!loading && home['enabled'] == false) {
          // Sin portada no hay dónde abrirlo; no debe saltar más tarde.
          widget.entry?.claim();
          return Scaffold(
            appBar: AppBar(title: Text('Express Delivery')),
            body: _belowInProgress(_DeliveryEmpty(
              icon: Icons.location_off_rounded,
              title:
                  '${switch (widget.initialCategoryKey) {
                    'restaurants' => 'Restaurante',
                    'markets' => 'Súper',
                    _ => 'Express Delivery',
                  }} no está disponible '
                  '${_placeCity == null ? 'aquí' : 'en $_placeCity'}',
              text: 'Elige otra dirección de entrega para ver sus locales.',
              actionLabel: 'Cambiar dirección',
              onAction: () => _pickAddressAndZone(home),
            )),
          );
        }

        // Portada de Restaurante o Súper: barra y carrito de la maqueta.
        final isCover = widget.initialCategoryKey != null && tab == 0;
        return Scaffold(
          backgroundColor: _dCanvas(context),
          appBar: isCover
              ? _coverAppBar(context, home)
              : AppBar(
                  backgroundColor: _dSurface(context),
                  surfaceTintColor: _dSurface(context),
                  foregroundColor: _dText(context),
                  titleSpacing: widget.onOpenServices == null ? 16 : 4,
                  automaticallyImplyLeading: false,
                  leading: widget.onOpenServices == null
                      ? null
                      : IconButton(
                          tooltip: 'Volver al inicio',
                          onPressed: widget.onOpenServices,
                          icon: Icon(
                            Icons.arrow_back_rounded,
                            color: _dText(context),
                          ),
                        ),
                  title: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: loading ? null : () => _pickAddressAndZone(home),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 4,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Entregar en',
                            style: TextStyle(
                              color: _dMutedText(context),
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.location_on_rounded,
                                size: 16,
                                color: _dBrand(context),
                              ),
                              const SizedBox(width: 3),
                              Flexible(
                                child: Text(
                                  selectedAddress['label']?.toString() ??
                                      selectedAddress['address']?.toString() ??
                                      zone['city']?.toString() ??
                                      'Seleccionar dirección',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: _dText(context),
                                    fontSize: 15,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ),
                              Icon(
                                Icons.keyboard_arrow_down_rounded,
                                size: 18,
                                color: _dMutedText(context),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  actions: [
                    if (widget.trailingAction != null) ...[
                      widget.trailingAction!,
                      const SizedBox(width: 4),
                    ],
                    Stack(
                      children: [
                        IconButton(
                          tooltip: 'Notificaciones',
                          onPressed: () => _openNotifications(home),
                          icon: Icon(
                            Icons.notifications_none_rounded,
                            color: _dText(context),
                          ),
                        ),
                        if (_dNumber(home['unread_notifications']) > 0)
                          Positioned(
                            right: 8,
                            top: 8,
                            child: Container(
                              width: 8,
                              height: 8,
                              decoration: const BoxDecoration(
                                color: PassengerPalette.red,
                                shape: BoxShape.circle,
                              ),
                            ),
                          ),
                      ],
                    ),
                    Stack(
                      children: [
                        IconButton(
                          tooltip: 'Carrito',
                          onPressed: cart.isEmpty
                              ? null
                              : () => _openCart(home),
                          icon: Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              color: _dSoftBlue(context),
                              borderRadius: BorderRadius.circular(11),
                            ),
                            child: Icon(
                              Icons.shopping_bag_rounded,
                              color: cart.isEmpty
                                  ? _dMutedText(context)
                                  : _dBlue,
                              size: 20,
                            ),
                          ),
                        ),
                        if (cartCount > 0)
                          Positioned(
                            right: 5,
                            top: 5,
                            child: Container(
                              constraints: const BoxConstraints(minWidth: 18),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 5,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: _dBlue,
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                cartCount.toString(),
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 9,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
          body: Stack(
            children: [
              Positioned.fill(
                child: loading
                    ? const ExpressSkeleton(ExpressSkeletonKind.shops)
                    : _bodyForTab(home),
              ),
              if (isCover && cart.isNotEmpty)
                Positioned(
                  left: 16,
                  right: 16,
                  bottom: widget.embeddedInServiceBar ? 0 : 16,
                  child: _aboveBar(_CoverCartBar(
                    count: cartCount,
                    total: cart.fold<double>(0, (t, i) => t + i.total),
                    currency:
                        cart.first.product['currency_code']?.toString() ??
                        'CLP',
                    onTap: () => _openCart(home),
                  )),
                ),
            ],
          ),
          bottomNavigationBar: widget.embeddedInServiceBar
              ? null
              : NavigationBarTheme(
                  data: NavigationBarThemeData(
                    backgroundColor: _dSurface(context),
                    surfaceTintColor: Colors.transparent,
                    indicatorColor: _dBrandSoft(context),
                    indicatorShape: const StadiumBorder(),
                    height: 68,
                    iconTheme: WidgetStateProperty.resolveWith<IconThemeData>(
                      (states) => IconThemeData(
                        color: states.contains(WidgetState.selected)
                            ? _dBrand(context)
                            : _dMutedText(context),
                        size: 22,
                      ),
                    ),
                    labelTextStyle: WidgetStateProperty.resolveWith<TextStyle>(
                      (states) => TextStyle(
                        color: states.contains(WidgetState.selected)
                            ? _dBrand(context)
                            : _dMutedText(context),
                        fontSize: 11,
                        fontWeight: states.contains(WidgetState.selected)
                            ? FontWeight.w900
                            : FontWeight.w700,
                      ),
                    ),
                  ),
                  child: NavigationBar(
                    selectedIndex: tab,
                    labelBehavior:
                        NavigationDestinationLabelBehavior.alwaysShow,
                    onDestinationSelected: (value) {
                      // «Restaurantes» abre su propia pantalla sin barra inferior,
                      // con flecha para volver al inicio.
                      if (value == 1) {
                        _openRestaurants();
                        return;
                      }
                      setState(() => tab = value);
                    },
                    destinations: const [
                      NavigationDestination(
                        icon: Icon(Icons.home_outlined),
                        selectedIcon: Icon(Icons.home_rounded),
                        label: 'Inicio',
                      ),
                      NavigationDestination(
                        icon: Icon(Icons.storefront_outlined),
                        selectedIcon: Icon(Icons.storefront_rounded),
                        label: 'Restaurantes',
                      ),
                      NavigationDestination(
                        icon: Icon(Icons.local_offer_outlined),
                        selectedIcon: Icon(Icons.local_offer_rounded),
                        label: 'Promos',
                      ),
                      NavigationDestination(
                        icon: Icon(Icons.receipt_long_outlined),
                        selectedIcon: Icon(Icons.receipt_long_rounded),
                        label: 'Pedidos',
                      ),
                      NavigationDestination(
                        icon: Icon(Icons.person_outline_rounded),
                        selectedIcon: Icon(Icons.person_rounded),
                        label: 'Perfil',
                      ),
                    ],
                  ),
                ),
        );
      },
    );
  }

  /// Sin portada que desplazar, lo que está en curso va encima.
  Widget _belowInProgress(Widget child) {
    final section = _inProgressSection;
    if (section == null) return child;
    return Column(children: [section, Expanded(child: child)]);
  }

  Widget _aboveBar(Widget child) =>
      widget.embeddedInServiceBar ? PassengerAboveBar(child: child) : child;

  /// Barra de la portada: volver, título, campana de Avisos y carrito
  /// (siempre a la vista, con su contador).
  PreferredSizeWidget _coverAppBar(
    BuildContext context,
    Map<String, dynamic> home,
  ) {
    final isMarket = widget.initialCategoryKey == 'markets';
    final unread = _dNumber(home['unread_notifications']).round();
    return AppBar(
      backgroundColor: _dSurface(context),
      surfaceTintColor: Colors.transparent,
      foregroundColor: _dText(context),
      elevation: 0,
      scrolledUnderElevation: 0,
      automaticallyImplyLeading: false,
      titleSpacing: widget.onOpenServices == null ? 16 : 0,
      leading: widget.onOpenServices == null
          ? null
          : IconButton(
              tooltip: 'Volver al inicio',
              onPressed: widget.onOpenServices,
              icon: Icon(Icons.arrow_back_rounded, color: _dText(context)),
            ),
      toolbarHeight: math.max(
        60,
        20 + MediaQuery.textScalerOf(context).scale(40),
      ),
      bottom: widget.switchCategories.length < 2
          ? null
          : PreferredSize(
              preferredSize: const Size.fromHeight(60),
              child: MarketCategorySwitch(
                categories: widget.switchCategories,
                selected: widget.initialCategoryKey ?? '',
                onSelect: (key) => widget.onSwitchCategory?.call(key),
              ),
            ),
      // Tocar el título cambia la dirección o la zona de entrega.
      title: _CoverTitle(
        title: isMarket ? 'Súper' : 'Restaurante',
        place: home['selected_address'] is Map
            ? Map<String, dynamic>.from(home['selected_address'] as Map)
            : null,
        locating: home.isEmpty || (_locating && addressId == null),
        onTap: home.isEmpty ? null : () => _pickAddressAndZone(home),
      ),
      actions: [
        if (widget.trailingAction != null) ...[
          widget.trailingAction!,
          const SizedBox(width: 4),
        ],
        widget.bell ??
            IconButton(
              tooltip: 'Notificaciones',
              onPressed: () => _openNotifications(home),
              icon: Badge(
                isLabelVisible: unread > 0,
                backgroundColor: PassengerPalette.red,
                label: Text(unread.toString()),
                child: Icon(
                  Icons.notifications_rounded,
                  color: _dText(context),
                ),
              ),
            ),
        IconButton(
          tooltip: 'Carrito',
          onPressed: cart.isEmpty ? null : () => _openCart(home),
          icon: Badge(
            isLabelVisible: cartCount > 0,
            backgroundColor: PassengerPalette.red,
            label: Text(cartCount.toString()),
            child: Icon(Icons.shopping_bag_rounded, color: _dText(context)),
          ),
        ),
        const SizedBox(width: 4),
      ],
    );
  }

  Map<String, dynamic> _lastHome = const <String, dynamic>{};

  void _openRestaurants() {
    final home = _lastHome;
    Navigator.push(
      context,
      MaterialPageRoute(
        settings: const RouteSettings(name: kMarketShoppingRoute),
        builder: (_) => _DeliveryRestaurantsPage(
          onAdd: _addCartItem,
          quantityOf: _quantityOf,
          service: widget.service,
          home: home,
          zoneId: zoneId ?? home['zone']?['id']?.toString(),
          onMerchant: (merchant) => _openMerchant(merchant, home),
          onProduct: (product) => _openProduct(product, home),
        ),
      ),
    );
  }

  Widget _bodyForTab(Map<String, dynamic> home) {
    _lastHome = home;
    final categoryKey = widget.initialCategoryKey;
    if (categoryKey != null && tab == 0) {
      final categories = _dRows(home['categories']);
      final category = categories.firstWhere(
        (row) => row['category_key']?.toString() == categoryKey,
        orElse: () => <String, dynamic>{
          'category_key': categoryKey,
          'name': categoryKey == 'markets' ? 'Supermercado' : 'Restaurante',
        },
      );
      final zone = zoneId ?? home['zone']?['id']?.toString();
      return _DeliveryCategoryPageV2(
        key: ValueKey('embedded-category-$categoryKey-$zone-$revision'),
        service: widget.service,
        category: category,
        zoneId: zone,
        embedded: true,
        header: _inProgressSection,
        entry: widget.entry,
        onMerchant: (merchant) => _openMerchant(merchant, home),
        onProduct: (product) => _openProduct(product, home),
        onAdd: _addCartItem,
        quantityOf: _quantityOf,
        coupons: _dRows(home['available_coupons']),
        onCoupons: _openCoupons,
      );
    }
    switch (tab) {
      case 2:
        return _DeliveryPromotionsTab(
          service: widget.service,
          home: home,
          onMerchant: (merchant) => _openMerchant(merchant, home),
          onProduct: (product) => _openProduct(product, home),
        );
      case 3:
        final zone = home['zone'] is Map
            ? Map<String, dynamic>.from(home['zone'] as Map)
            : <String, dynamic>{};
        return _DeliveryOrdersTab(
          service: widget.service,
          countryCode: zone['country_code']?.toString(),
        );
      case 4:
        return _DeliveryProfileTab(
          service: widget.service,
          home: home,
          onAddress: () => _pickAddressAndZone(home),
        );
      default:
        return _DeliveryHomeTab(
          service: widget.service,
          zoneId: zoneId ?? home['zone']?['id']?.toString(),
          home: home,
          onRefresh: () async => _reload(),
          onAddress: () => _pickAddressAndZone(home),
          onCategory: (category) => Navigator.push(
            context,
            MaterialPageRoute(
              settings: const RouteSettings(name: kMarketShoppingRoute),
              builder: (_) => _DeliveryCategoryPageV2(
                service: widget.service,
                category: category,
                zoneId: zoneId ?? home['zone']?['id']?.toString(),
                onMerchant: (merchant) => _openMerchant(merchant, home),
                onProduct: (product) => _openProduct(product, home),
                onAdd: _addCartItem,
                quantityOf: _quantityOf,
                coupons: _dRows(home['available_coupons']),
                onCoupons: _openCoupons,
              ),
            ),
          ),
          onMerchant: (merchant) => _openMerchant(merchant, home),
          onProduct: (product) => _openProduct(product, home),
        );
    }
  }

  int _quantityOf(String productId) => cart
      .where((item) => item.productId == productId)
      .fold(0, (sum, item) => sum + item.quantity);

  void _openCoupons() => Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => DeliveryCustomerCouponsPage(service: widget.service),
    ),
  );

  void _openProduct(Map<String, dynamic> product, Map<String, dynamic> home) {
    Navigator.push(
      context,
      _ProductSheetRoute(
        builder: (_) => _DeliveryProductPage(
          service: widget.service,
          productId: product['id'].toString(),
          onAdd: _addCartItem,
          onCart: () => _openCart(home),
          cartCount: () => cartCount,
        ),
      ),
    ).then((_) {
      if (mounted) setState(() {});
    });
  }
}

/// «Restaurante» con la dirección de entrega debajo.
class _CoverTitle extends StatelessWidget {
  final String title;
  final Map<String, dynamic>? place;
  final bool locating;
  final VoidCallback? onTap;
  const _CoverTitle({
    required this.title,
    required this.place,
    required this.locating,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final line = place == null ? '' : marketPlaceLine(place!);
    final text = locating
        ? 'Buscando tu ubicación…'
        : line.isEmpty
        ? 'Elige dónde recibir'
        : line;
    return Semantics(
      button: true,
      hint: 'Cambiar dirección de entrega',
      child: InkWell(
        key: const ValueKey('market-cover-address'),
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: _dText(context),
                  fontSize: 19,
                  height: 1.15,
                  fontWeight: FontWeight.w900,
                ),
              ),
              Row(
                children: [
                  Icon(
                    place?['current'] == true || locating
                        ? Icons.my_location_rounded
                        : Icons.location_on_rounded,
                    size: 14,
                    color: _dBrand(context),
                  ),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      text,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: _dMutedText(context),
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Icon(
                    Icons.keyboard_arrow_down_rounded,
                    size: 18,
                    color: _dMutedText(context),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DeliveryHomeTab extends StatelessWidget {
  final ExpressService service;
  final String? zoneId;
  final Map<String, dynamic> home;
  final Future<void> Function() onRefresh;
  final VoidCallback onAddress;
  final ValueChanged<Map<String, dynamic>> onCategory;
  final ValueChanged<Map<String, dynamic>> onMerchant;
  final ValueChanged<Map<String, dynamic>> onProduct;

  const _DeliveryHomeTab({
    required this.service,
    required this.zoneId,
    required this.home,
    required this.onRefresh,
    required this.onAddress,
    required this.onCategory,
    required this.onMerchant,
    required this.onProduct,
  });

  @override
  Widget build(BuildContext context) {
    final settings = home['settings'] is Map
        ? Map<String, dynamic>.from(home['settings'] as Map)
        : <String, dynamic>{};
    final categories = _dRows(home['categories']);
    final banners = _dRows(home['banners']);
    final merchants = _dRows(home['merchants']);
    final products = _dRows(home['featured_products']);
    final sections = _dRows(home['home_sections']);
    final preferenceTags = home['preference_tags'] is List
        ? (home['preference_tags'] as List)
              .map((e) => e.toString().toLowerCase())
              .toSet()
        : <String>{};
    Map<String, dynamic>? categoryWhere(bool Function(String) test) {
      for (final row in categories) {
        final text =
            ((row['icon_key'] ?? '').toString() +
                    ' ' +
                    (row['category_key'] ?? '').toString() +
                    ' ' +
                    (row['name'] ?? '').toString())
                .toLowerCase();
        if (test(text)) return row;
      }
      return null;
    }

    final restaurantCategory = categoryWhere(
      (t) => t.contains('restaur') || t.contains('comida'),
    );
    final marketCategory = categoryWhere(
      (t) => t.contains('mercad') || t.contains('basket'),
    );
    final otherCategories = categories
        .where(
          (row) =>
              !identical(row, restaurantCategory) &&
              !identical(row, marketCategory),
        )
        .toList();
    final plusMerchants = merchants
        .where((row) => row['plus_enabled'] == true)
        .toList();
    final fastMerchants = merchants.where((row) {
      final eta = _dNumber(row['eta_max_minutes']);
      return eta > 0 && eta <= 25;
    }).toList();

    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 30),
        children: [
          PassengerAdSlot(
            service: service,
            zoneId: zoneId,
            placement: 'delivery_home',
            compact: true,
          ),
          const SizedBox(height: 8),
          _DeliverySearchBar(
            hint:
                settings['search_placeholder']?.toString() ??
                'Locales, platos y productos',
            merchants: merchants,
            products: products,
            onMerchant: onMerchant,
            onProduct: onProduct,
          ),
          const SizedBox(height: 14),
          _DHeroBanner(
            title:
                settings['hero_title']?.toString() ??
                'Pide lo que quieras, llega rápido',
            subtitle:
                settings['hero_subtitle']?.toString() ??
                'Restaurantes, mercados, farmacias y más.',
            onTap: restaurantCategory == null
                ? null
                : () => onCategory(restaurantCategory),
          ),
          if (banners.isNotEmpty) ...[
            const SizedBox(height: 14),
            _DBannerCarousel(banners: banners),
          ],
          if (restaurantCategory != null || marketCategory != null) ...[
            const SizedBox(height: 16),
            Row(
              children: [
                if (restaurantCategory != null)
                  Expanded(
                    child: _DServiceTile(
                      icon: Icons.restaurant_rounded,
                      title:
                          restaurantCategory['name']?.toString() ??
                          'Restaurantes',
                      subtitle: merchants.length.toString() + ' locales',
                      colors: const [
                        PassengerPalette.blue,
                        PassengerPalette.blueDark,
                      ],
                      onTap: () => onCategory(restaurantCategory),
                    ),
                  ),
                if (restaurantCategory != null && marketCategory != null)
                  const SizedBox(width: 12),
                if (marketCategory != null)
                  Expanded(
                    child: _DServiceTile(
                      icon: Icons.shopping_basket_rounded,
                      title: marketCategory['name']?.toString() ?? 'Mercados',
                      subtitle: 'Compras del día',
                      colors: const [
                        PassengerPalette.green,
                        PassengerPalette.green,
                      ],
                      onTap: () => onCategory(marketCategory),
                    ),
                  ),
              ],
            ),
          ],
          if (otherCategories.isNotEmpty) ...[
            const SizedBox(height: 16),
            SizedBox(
              height: 98,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: otherCategories.length,
                separatorBuilder: (_, __) => const SizedBox(width: 10),
                itemBuilder: (context, index) {
                  final category = otherCategories[index];
                  return _DCategoryCircle(
                    icon: _deliveryCategoryIcon(
                      category['icon_key']?.toString(),
                    ),
                    label: category['name']?.toString() ?? 'Categoría',
                    onTap: () => onCategory(category),
                  );
                },
              ),
            ),
          ],
          if (plusMerchants.isNotEmpty) ...[
            const SizedBox(height: 18),
            _DPlusBanner(
              merchants: plusMerchants,
              onMerchant: onMerchant,
              onMore: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => ExpressPlusPage(service: service),
                ),
              ),
            ),
          ],
          if (merchants.isNotEmpty) ...[
            const SizedBox(height: 22),
            const _SectionTitle(
              title: 'Restaurantes y locales destacados',
              subtitle: 'Explora opciones cerca de tu dirección.',
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 206,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: merchants.length,
                separatorBuilder: (_, __) => const SizedBox(width: 12),
                itemBuilder: (context, index) => _DMiniMerchantCard(
                  merchant: merchants[index],
                  onTap: () => onMerchant(merchants[index]),
                ),
              ),
            ),
          ],
          if (fastMerchants.isNotEmpty) ...[
            const SizedBox(height: 22),
            const _SectionTitle(title: 'Recibes en menos de 25 min'),
            const SizedBox(height: 10),
            SizedBox(
              height: 206,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: fastMerchants.length,
                separatorBuilder: (_, __) => const SizedBox(width: 12),
                itemBuilder: (context, index) => _DMiniMerchantCard(
                  merchant: fastMerchants[index],
                  onTap: () => onMerchant(fastMerchants[index]),
                ),
              ),
            ),
          ],
          ..._dHomeSectionWidgets(
            sections: sections,
            merchants: merchants,
            products: products,
            preferenceTags: preferenceTags,
            onMerchant: onMerchant,
            onProduct: onProduct,
          ),
        ],
      ),
    );
  }
}

/// Secciones del inicio (carruseles de locales o productos) ya ordenadas y
/// filtradas por su regla. Las usa el inicio general y el inicio de cada
/// servicio (Restaurantes, Supermercado).
List<Widget> _dHomeSectionWidgets({
  required List<Map<String, dynamic>> sections,
  required List<Map<String, dynamic>> merchants,
  required List<Map<String, dynamic>> products,
  required Set<String> preferenceTags,
  required ValueChanged<Map<String, dynamic>> onMerchant,
  required ValueChanged<Map<String, dynamic>> onProduct,
}) {
  return sections.map<Widget>((section) {
    final type = section['section_type']?.toString() ?? 'merchants';
    final rule = section['source_rule']?.toString() ?? 'popular';
    if (type == 'merchants') {
      var rows = [...merchants];
      if (rule == 'trusted') {
        rows.sort(
          (a, b) => _dNumber(b['rating']).compareTo(_dNumber(a['rating'])),
        );
      } else if (rule == 'manual') {
        final config = section['config'] is Map
            ? Map<String, dynamic>.from(section['config'] as Map)
            : <String, dynamic>{};
        final ids = config['merchant_ids'] is List
            ? (config['merchant_ids'] as List).map((e) => e.toString()).toList()
            : <String>[];
        if (ids.isNotEmpty) {
          rows = rows.where((e) => ids.contains(e['id']?.toString())).toList()
            ..sort(
              (a, b) => ids
                  .indexOf(a['id']?.toString() ?? '')
                  .compareTo(ids.indexOf(b['id']?.toString() ?? '')),
            );
        }
      } else if (rule == 'sponsored') {
        rows = rows.where((e) => e['is_sponsored'] == true).toList();
      }
      if (rows.isEmpty) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.only(top: 22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _SectionTitle(
              title: section['title']?.toString() ?? 'Recomendados',
              subtitle: section['subtitle']?.toString(),
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 206,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: math.min(rows.length, 10),
                separatorBuilder: (_, __) => const SizedBox(width: 12),
                itemBuilder: (context, index) => _DMiniMerchantCard(
                  merchant: rows[index],
                  onTap: () => onMerchant(rows[index]),
                ),
              ),
            ),
          ],
        ),
      );
    }

    var rows = [...products];
    if (rule == 'deals') {
      rows = rows.where((e) => _dNumber(e['discount_percent']) > 0).toList();
    } else if (rule == 'lowest_price') {
      rows.sort(
        (a, b) => _dNumber(
          a['effective_price'],
        ).compareTo(_dNumber(b['effective_price'])),
      );
    } else if (rule == 'popular') {
      rows.sort(
        (a, b) =>
            _dNumber(b['sold_count']).compareTo(_dNumber(a['sold_count'])),
      );
    } else if (rule == 'preferences') {
      int score(Map<String, dynamic> row) {
        final tags = row['tags'] is List
            ? (row['tags'] as List)
                  .map((e) => e.toString().toLowerCase())
                  .toSet()
            : <String>{};
        final category = row['category_key']?.toString().toLowerCase();
        var value = tags.intersection(preferenceTags).length * 10;
        if (category != null && preferenceTags.contains(category)) {
          value += 5;
        }
        return value;
      }

      rows.sort((a, b) {
        final byPreference = score(b).compareTo(score(a));
        if (byPreference != 0) return byPreference;
        return _dNumber(b['sold_count']).compareTo(_dNumber(a['sold_count']));
      });
    } else if (rule == 'manual') {
      final config = section['config'] is Map
          ? Map<String, dynamic>.from(section['config'] as Map)
          : <String, dynamic>{};
      final ids = config['product_ids'] is List
          ? (config['product_ids'] as List).map((e) => e.toString()).toList()
          : <String>[];
      if (ids.isNotEmpty) {
        rows = rows.where((e) => ids.contains(e['id']?.toString())).toList()
          ..sort(
            (a, b) => ids
                .indexOf(a['id']?.toString() ?? '')
                .compareTo(ids.indexOf(b['id']?.toString() ?? '')),
          );
      }
    } else if (rule == 'sponsored') {
      rows = rows.where((e) => e['is_sponsored'] == true).toList();
    }
    if (rows.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(top: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SectionTitle(
            title: section['title']?.toString() ?? 'Para ti',
            subtitle: section['subtitle']?.toString(),
          ),
          const SizedBox(height: 10),
          ContentSizedHorizontalList(
            itemCount: math.min(rows.length, 12),
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemBuilder: (context, index) => SizedBox(
              width: 180,
              child: _ProductCard(
                product: rows[index],
                onTap: () => onProduct(rows[index]),
              ),
            ),
          ),
        ],
      ),
    );
  }).toList();
}

/// Carrusel de banners del inicio. Muestra la foto (`image_url`) si el banner
/// la tiene; si no, el diseño de siempre con título, subtítulo e ícono.
class _DBannerCarousel extends StatefulWidget {
  final List<Map<String, dynamic>> banners;

  const _DBannerCarousel({required this.banners});

  @override
  State<_DBannerCarousel> createState() => _DBannerCarouselState();
}

class _DBannerCarouselState extends State<_DBannerCarousel> {
  final PageController _controller = PageController(viewportFraction: .94);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final banners = widget.banners;
    return SizedBox(
      height: 118,
      child: PageView.builder(
        controller: _controller,
        itemCount: banners.length,
        itemBuilder: (context, index) {
          final banner = banners[index];
          final imageUrl = banner['image_url']?.toString().trim() ?? '';
          final hasImage = imageUrl.isNotEmpty;
          final title = banner['title']?.toString() ?? 'Promo Express';
          final subtitle = banner['subtitle']?.toString() ?? '';
          final textColor = hasImage ? Colors.white : _dText(context);
          final mutedColor = hasImage ? Colors.white70 : _dMutedText(context);
          return Padding(
            padding: const EdgeInsets.only(right: 10),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: Container(
                decoration: BoxDecoration(
                  color: _dBrandSoft(context),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: _dBorderColor(context)),
                ),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (hasImage) ...[
                      Image.network(
                        imageUrl,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                      ),
                      const DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.centerLeft,
                            end: Alignment.centerRight,
                            colors: [Color(0xB3000000), Color(0x1A000000)],
                          ),
                        ),
                      ),
                    ],
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: textColor,
                                    fontSize: 18,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                                if (subtitle.isNotEmpty) ...[
                                  const SizedBox(height: 4),
                                  Text(
                                    subtitle,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: mutedColor,
                                      fontSize: 12.5,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          if (!hasImage)
                            Icon(
                              Icons.delivery_dining_rounded,
                              color: _dBrand(context),
                              size: 44,
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Pantalla «Restaurantes»: buscador, categorías redondas y lista de locales
/// con vista de tarjetas o compacta. No muestra la barra inferior.
class _DeliveryRestaurantsPage extends StatelessWidget {
  final ExpressService service;
  final Map<String, dynamic> home;
  final String? zoneId;
  final ValueChanged<Map<String, dynamic>> onMerchant;
  final ValueChanged<Map<String, dynamic>> onProduct;

  final DeliveryAddItem onAdd;
  final int Function(String productId) quantityOf;

  const _DeliveryRestaurantsPage({
    required this.onAdd,
    required this.quantityOf,
    required this.service,
    required this.home,
    required this.zoneId,
    required this.onMerchant,
    required this.onProduct,
  });

  @override
  Widget build(BuildContext context) =>
      _DTheme(child: Builder(builder: _buildThemed));

  Widget _buildThemed(BuildContext context) {
    // El supermercado tiene su propio inicio: no se mezcla con restaurantes.
    final categories = _dRows(
      home['categories'],
    ).where((row) => row['category_key']?.toString() != 'markets').toList();
    final merchants = _dRows(home['merchants']);
    final products = _dRows(home['featured_products']);
    return Scaffold(
      backgroundColor: _dCanvas(context),
      appBar: AppBar(
        backgroundColor: _dSurface(context),
        surfaceTintColor: _dSurface(context),
        foregroundColor: _dText(context),
        title: const Text(
          'Restaurantes',
          style: TextStyle(fontWeight: FontWeight.w900),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        children: [
          _DeliverySearchBar(
            hint: 'Buscar locales y platos',
            merchants: merchants,
            products: products,
            onMerchant: onMerchant,
            onProduct: onProduct,
          ),
          if (categories.isNotEmpty) ...[
            const SizedBox(height: 14),
            SizedBox(
              height: 98,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: categories.length,
                separatorBuilder: (_, __) => const SizedBox(width: 10),
                itemBuilder: (context, index) {
                  final category = categories[index];
                  return _DCategoryCircle(
                    icon: _deliveryCategoryIcon(
                      category['icon_key']?.toString(),
                    ),
                    label: category['name']?.toString() ?? 'Categoría',
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        settings: const RouteSettings(name: kMarketShoppingRoute),
                        builder: (_) => _DeliveryCategoryPageV2(
                          service: service,
                          category: category,
                          zoneId: zoneId,
                          onMerchant: onMerchant,
                          onProduct: onProduct,
                          onAdd: onAdd,
                          quantityOf: quantityOf,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
          const SizedBox(height: 16),
          if (merchants.isEmpty)
            const _DeliveryEmpty(
              icon: Icons.store_mall_directory_outlined,
              title: 'Sin locales por ahora',
              text: 'Prueba con otra dirección o categoría.',
            )
          else
            _MerchantListSection(
              title: 'Todos los locales',
              merchants: merchants,
              onMerchant: onMerchant,
            ),
        ],
      ),
    );
  }
}

class _DeliveryPromotionsTab extends StatelessWidget {
  final ExpressService service;
  final Map<String, dynamic> home;
  final ValueChanged<Map<String, dynamic>> onMerchant;
  final ValueChanged<Map<String, dynamic>> onProduct;

  const _DeliveryPromotionsTab({
    required this.service,
    required this.home,
    required this.onMerchant,
    required this.onProduct,
  });

  @override
  Widget build(BuildContext context) {
    final products = _dRows(
      home['featured_products'],
    ).where((p) => _dNumber(p['discount_percent']) > 0).toList();
    final merchants = _dRows(home['merchants'])
        .where(
          (m) =>
              m['has_deals'] == true ||
              m['plus_free_delivery'] == true ||
              m['plus_enabled'] == true,
        )
        .toList();
    final coupons = _dRows(home['available_coupons']);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
      children: [
        const _SectionTitle(
          title: 'Promos',
          subtitle: 'Descuentos, envío gratis y beneficios Express Plus.',
        ),
        const SizedBox(height: 12),
        if (merchants.any((m) => m['plus_enabled'] == true)) ...[
          _DPlusBanner(
            merchants: merchants
                .where((m) => m['plus_enabled'] == true)
                .toList(),
            onMerchant: onMerchant,
            onMore: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => ExpressPlusPage(service: service),
              ),
            ),
          ),
          const SizedBox(height: 18),
        ],
        if (products.isEmpty && merchants.isEmpty && coupons.isEmpty)
          const _DeliveryEmpty(
            icon: Icons.local_offer_outlined,
            title: 'No hay promociones activas',
            text: 'Las promociones de tu zona aparecerán aquí.',
          )
        else ...[
          if (coupons.isNotEmpty) ...[
            Text(
              'Mis cupones',
              style: TextStyle(
                color: _dText(context),
                fontSize: 18,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 10),
            ...coupons.map(
              (coupon) => Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: _dSurface(context),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: _dBorderColor(context)),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: _dBrandSoft(context),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Icon(
                        Icons.local_offer_rounded,
                        color: _dBrand(context),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            coupon['title']?.toString() ??
                                coupon['description']?.toString() ??
                                'Promoción Express Delivery',
                            style: TextStyle(
                              color: _dText(context),
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: _dBrandSoft(context),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              coupon['code']?.toString() ?? 'CUPÓN',
                              style: TextStyle(
                                color: _dBrand(context),
                                fontSize: 11,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (coupon['ends_at'] != null)
                      Text(
                        'Hasta ' + _dDate(coupon['ends_at']),
                        style: TextStyle(
                          color: _dMutedText(context),
                          fontSize: 11,
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
          ],
          if (products.isNotEmpty) ...[
            Text(
              'Productos con descuento',
              style: TextStyle(
                color: _dText(context),
                fontSize: 16,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 10),
            ContentSizedGrid(
              children: [
                for (final product in products)
                  _ProductCard(
                    product: product,
                    onTap: () => onProduct(product),
                  ),
              ],
            ),
          ],
          if (merchants.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text(
              'Locales con beneficios',
              style: TextStyle(
                color: _dText(context),
                fontSize: 16,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 10),
            ...merchants.map(
              (merchant) => Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _MerchantCard(
                  merchant: merchant,
                  onTap: () => onMerchant(merchant),
                ),
              ),
            ),
          ],
        ],
      ],
    );
  }
}

/// Pantalla propia «Mis pedidos» (Perfil › Cuenta): solo la lista de pedidos de
/// comida y súper, con flecha de volver y sin la barra inferior del delivery.
class MyMarketOrdersPage extends StatelessWidget {
  final ExpressService service;
  final String? countryCode;

  /// Solo los pedidos a este local (su web propia).
  final String? merchantId;

  const MyMarketOrdersPage({
    super.key,
    required this.service,
    this.countryCode,
    this.merchantId,
  });

  @override
  Widget build(BuildContext context) {
    return _DTheme(
      child: Scaffold(
        appBar: AppBar(title: const Text('Mis pedidos')),
        body: _DeliveryOrdersTab(
          service: service,
          countryCode: countryCode,
          merchantId: merchantId,
        ),
      ),
    );
  }
}

class _DeliveryOrdersTab extends StatefulWidget {
  final ExpressService service;
  final String? countryCode;
  final String? merchantId;

  const _DeliveryOrdersTab({
    required this.service,
    required this.countryCode,
    this.merchantId,
  });

  @override
  State<_DeliveryOrdersTab> createState() => _DeliveryOrdersTabState();
}

class _DeliveryOrdersTabState extends State<_DeliveryOrdersTab> {
  int revision = 0;

  Future<void> _showDeliveryCode(Map<String, dynamic> order) async {
    try {
      final result = await widget.service.marketplaceIssueOrderCode(
        orderId: order['id'].toString(),
        kind: 'delivery',
      );
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('Código de entrega'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Muéstrale este código únicamente al repartidor cuando recibas tu pedido.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              Text(
                result['code']?.toString() ?? '—',
                style: TextStyle(
                  fontSize: 36,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 6,
                ),
              ),
            ],
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: Text('Listo'),
            ),
          ],
        ),
      );
    } catch (e) {
      _snack(e);
    }
  }

  Future<void> _review(Map<String, dynamic> order) async {
    await _showOrderReviewDialog(
      context,
      widget.service,
      order,
      _dRows(order['items']),
      _snack,
    );
    // Vuelve a leer los pedidos: el que ya se calificó pierde el botón.
    if (mounted) setState(() => revision++);
  }

  void _snack(Object value) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(value is String ? value : friendlyAppError(value)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      key: ValueKey(revision),
      future: widget.service.marketplaceMyOrdersV2(
        countryCode: widget.countryCode,
        limit: 80,
      ),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData) {
          return const ExpressSkeleton(ExpressSkeletonKind.cards);
        }
        if (snapshot.hasError) {
          return _DeliveryError(
            error: snapshot.error.toString(),
            onRetry: () => setState(() => revision++),
          );
        }
        final only = widget.merchantId;
        final rows = (snapshot.data ?? const <Map<String, dynamic>>[])
            .where((row) => only == null || row['merchant_id'] == only)
            .toList();
        if (rows.isEmpty) {
          return _DeliveryEmpty(
            icon: Icons.receipt_long_outlined,
            title: 'Todavía no tienes pedidos',
            text: only == null
                ? 'Tus pedidos de Express Delivery aparecerán aquí.'
                : 'Tus pedidos a este local aparecerán aquí.',
          );
        }
        const finished = {
          'delivered',
          'cancelled',
          'canceled',
          'rejected',
          'refunded',
          'expired',
        };
        final inProgress = rows
            .where((row) => !finished.contains(row['status']?.toString()))
            .toList();
        final previous = rows
            .where((row) => finished.contains(row['status']?.toString()))
            .toList();
        final entries = <Object>[
          if (inProgress.isNotEmpty) 'En curso',
          ...inProgress,
          if (previous.isNotEmpty) 'Anteriores',
          ...previous,
        ];
        return RefreshIndicator(
          onRefresh: () async => setState(() => revision++),
          child: ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: entries.length,
            itemBuilder: (context, index) {
              final entry = entries[index];
              if (entry is String) {
                return Padding(
                  padding: const EdgeInsets.only(top: 6, bottom: 10),
                  child: Text(
                    entry,
                    style: TextStyle(
                      color: _dText(context),
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                );
              }
              final order = entry as Map<String, dynamic>;
              final status = order['status']?.toString() ?? 'pending';
              final currency = order['currency_code']?.toString() ?? 'CLP';
              return Card(
                margin: const EdgeInsets.only(bottom: 12),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () =>
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => _DeliveryOrderTrackingPage(
                            service: widget.service,
                            orderId: order['id'].toString(),
                          ),
                        ),
                      ).then((_) {
                        if (mounted) setState(() => revision++);
                      }),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            CircleAvatar(
                              backgroundColor: _dSoftBlue(context),
                              child: Icon(
                                Icons.delivery_dining_rounded,
                                color: _dBlue,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                order['merchant_name']?.toString() ??
                                    'Express Delivery',
                                style: TextStyle(
                                  color: _dText(context),
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                            Text(
                              _dMoney(order['total_amount'], currency),
                              style: TextStyle(
                                color: _dBrand(context),
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: status == 'delivered'
                                ? (_dDark(context)
                                      ? const Color(0xFF112A1C)
                                      : PassengerPalette.greenLight)
                                : _dBrandSoft(context),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            _orderStatusLabel(status),
                            style: TextStyle(
                              color: status == 'delivered'
                                  ? (_dDark(context)
                                        ? const Color(0xFF4ADE80)
                                        : PassengerPalette.green)
                                  : _dBrand(context),
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          _dDate(order['created_at']),
                          style: TextStyle(
                            color: _dMutedText(context),
                            fontSize: 11,
                          ),
                        ),
                        if (status == 'picked_up' ||
                            status == 'delivering' ||
                            status == 'driver_assigned') ...[
                          const SizedBox(height: 10),
                          OutlinedButton.icon(
                            onPressed: () => _showDeliveryCode(order),
                            icon: Icon(Icons.pin_rounded),
                            label: Text('Código de entrega'),
                          ),
                        ],
                        if (marketOrderCanBeRated(order)) ...[
                          const SizedBox(height: 10),
                          OutlinedButton.icon(
                            onPressed: () => _review(order),
                            icon: Icon(Icons.star_outline_rounded),
                            label: Text('Calificar pedido'),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }
}

/// Diálogo «Califica tu pedido» (comercio o producto, estrellas y opinión).
/// Lo usan «Mis pedidos» y el seguimiento del pedido entregado.
Future<void> _showOrderReviewDialog(
  BuildContext context,
  ExpressService service,
  Map<String, dynamic> order,
  List<Map<String, dynamic>> orderItems,
  void Function(Object) snack,
) async {
  int rating = 5;
  String? productId;
  final items = orderItems.where((item) => item['product_id'] != null).toList();
  final comment = TextEditingController();
  final save = await showDialog<bool>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setLocal) => AlertDialog(
        title: Text('Califica tu pedido'),
        content: SizedBox(
          width: 480,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String?>(
                value: productId,
                decoration: const InputDecoration(
                  labelText: '¿Qué quieres calificar?',
                ),
                items: [
                  const DropdownMenuItem<String?>(
                    value: null,
                    child: Text('El comercio en general'),
                  ),
                  ...items.map(
                    (item) => DropdownMenuItem<String?>(
                      value: item['product_id']?.toString(),
                      child: Text(
                        item['product_name']?.toString() ?? 'Producto',
                      ),
                    ),
                  ),
                ],
                onChanged: (value) => setLocal(() => productId = value),
              ),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(
                  5,
                  (index) => IconButton(
                    onPressed: () => setLocal(() => rating = index + 1),
                    icon: Icon(
                      index < rating
                          ? Icons.star_rounded
                          : Icons.star_border_rounded,
                      color: PassengerPalette.star,
                    ),
                  ),
                ),
              ),
              TextField(
                controller: comment,
                maxLines: 3,
                decoration: InputDecoration(
                  labelText: productId == null
                      ? 'Opinión del comercio'
                      : 'Opinión del producto',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text('Enviar'),
          ),
        ],
      ),
    ),
  );
  if (save == true) {
    try {
      await service.marketplaceSubmitReview(
        orderId: order['id'].toString(),
        rating: rating,
        comment: comment.text.trim(),
        productId: productId,
      );
      snack(
        productId == null
            ? 'Gracias por calificar el comercio.'
            : 'Gracias por calificar el producto.',
      );
    } catch (e) {
      snack(e);
    }
  }
  comment.dispose();
}

class _DeliveryProfileTab extends StatelessWidget {
  final ExpressService service;
  final Map<String, dynamic> home;
  final VoidCallback onAddress;

  const _DeliveryProfileTab({
    required this.service,
    required this.home,
    required this.onAddress,
  });

  @override
  Widget build(BuildContext context) {
    final zone = home['zone'] is Map
        ? Map<String, dynamic>.from(home['zone'] as Map)
        : <String, dynamic>{};
    final country = zone['country_code']?.toString() ?? '';

    final user = supabase.auth.currentUser;
    final displayName =
        (user?.userMetadata?['full_name'] ??
                user?.userMetadata?['name'] ??
                user?.email ??
                'Mi perfil')
            .toString();
    final initials = displayName
        .trim()
        .split(RegExp(r'\s+'))
        .where((part) => part.isNotEmpty)
        .take(2)
        .map((part) => part.characters.first.toUpperCase())
        .join();

    Widget row(
      IconData icon,
      String title,
      String? subtitle,
      VoidCallback? onTap,
    ) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Material(
          color: _dSurface(context),
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: onTap,
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: _dBorderColor(context)),
              ),
              child: Row(
                children: [
                  Icon(icon, color: _dBrand(context)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: TextStyle(
                            color: _dText(context),
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (subtitle != null && subtitle.isNotEmpty)
                          Text(
                            subtitle,
                            style: TextStyle(
                              color: _dMutedText(context),
                              fontSize: 12,
                            ),
                          ),
                      ],
                    ),
                  ),
                  Icon(
                    Icons.chevron_right_rounded,
                    color: _dMutedText(context),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          margin: const EdgeInsets.only(bottom: 14),
          decoration: BoxDecoration(
            color: _dSurface(context),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: _dBorderColor(context)),
          ),
          child: Row(
            children: [
              CircleAvatar(
                radius: 28,
                backgroundColor: _dBrandSoft(context),
                child: Text(
                  initials.isEmpty ? 'E' : initials,
                  style: TextStyle(
                    color: _dBrand(context),
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: _dText(context),
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Tus preferencias se mantienen separadas por país.',
                      style: TextStyle(
                        color: _dMutedText(context),
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        row(
          Icons.location_on_outlined,
          'Direcciones guardadas',
          zone['country']?.toString() ?? '',
          onAddress,
        ),
        row(
          Icons.receipt_long_outlined,
          'Datos de facturación',
          country.isEmpty
              ? 'Selecciona un país'
              : 'Perfil de facturación ' + country,
          country.isEmpty ? null : () => _editBilling(context, country),
        ),
        row(
          Icons.local_offer_outlined,
          'Mis cupones',
          'Guarda y usa descuentos en tus pedidos.',
          () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => DeliveryCustomerCouponsPage(service: service),
            ),
          ),
        ),
        row(
          Icons.bolt_rounded,
          'Express Plus',
          'Envío gratis y descuentos.',
          () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => ExpressPlusPage(service: service),
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _editBilling(BuildContext context, String country) async {
    Map<String, dynamic>? current;
    try {
      current = await service.marketplaceBillingProfile(country);
    } catch (_) {}
    if (!context.mounted) return;
    final name = TextEditingController(
      text: current?['legal_name']?.toString() ?? '',
    );
    final tax = TextEditingController(
      text: current?['tax_id']?.toString() ?? '',
    );
    final email = TextEditingController(
      text: current?['email']?.toString() ?? '',
    );
    final address = TextEditingController(
      text: current?['billing_address']?.toString() ?? '',
    );
    final save = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Datos de facturación'),
        content: SizedBox(
          width: 520,
          child: SingleChildScrollView(
            child: Column(
              children: [
                TextField(
                  controller: name,
                  decoration: const InputDecoration(
                    labelText: 'Nombre / razón social',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: tax,
                  decoration: const InputDecoration(
                    labelText: 'RUT / NIT / identificación fiscal',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: email,
                  decoration: const InputDecoration(labelText: 'Correo'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: address,
                  decoration: const InputDecoration(
                    labelText: 'Dirección de facturación',
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text('Guardar'),
          ),
        ],
      ),
    );
    if (save == true) {
      try {
        await service.marketplaceUpsertBillingProfile(
          countryCode: country,
          legalName: name.text.trim(),
          taxId: tax.text.trim(),
          email: email.text.trim(),
          billingAddress: address.text.trim(),
        );
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Datos de facturación guardados.')),
          );
        }
      } catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text(friendlyAppError(e))));
        }
      }
    }
    name.dispose();
    tax.dispose();
    email.dispose();
    address.dispose();
  }
}

/// Cuenta en la web de un local: pedidos a ese local y cerrar sesión.
class _StoreAccountButton extends StatelessWidget {
  final ExpressService service;
  final OnlyStore store;

  const _StoreAccountButton({required this.service, required this.store});

  void _open(BuildContext context) {
    if (!store.signedIn) {
      store.onSignIn();
      return;
    }
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      backgroundColor: _dSurface(context),
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.receipt_long_outlined),
              title: const Text('Mis pedidos'),
              onTap: () {
                Navigator.pop(sheet);
                Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => MyMarketOrdersPage(
                      service: service,
                      countryCode: store.merchant['country_code']?.toString(),
                      merchantId: store.id,
                    ),
                  ),
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.logout_rounded),
              title: const Text('Cerrar sesión'),
              onTap: () {
                Navigator.pop(sheet);
                unawaited(store.onSignOut());
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => _DRoundButton(
    icon: Icons.person_outline_rounded,
    tooltip: store.signedIn ? 'Mi cuenta' : 'Iniciar sesión',
    onTap: () => _open(context),
  );
}

class _DeliveryMerchantPageV2 extends StatefulWidget {
  final ExpressService service;
  final Map<String, dynamic> merchant;
  final DeliveryAddItem onAdd;
  final VoidCallback onCart;
  final int Function() cartCount;

  /// Carrito vivo y quitar una unidad: los usa la tienda estilo supermercado.
  final List<DeliveryCartItem> Function()? cartItems;
  final ValueChanged<String>? onDecrement;

  /// En lugar de la flecha de volver (web propia del local).
  final Widget? leading;

  const _DeliveryMerchantPageV2({
    this.leading,
    required this.service,
    required this.merchant,
    required this.onAdd,
    required this.onCart,
    required this.cartCount,
    this.cartItems,
    this.onDecrement,
  });

  @override
  State<_DeliveryMerchantPageV2> createState() =>
      _DeliveryMerchantPageV2State();
}

class _DeliveryMerchantPageV2State extends State<_DeliveryMerchantPageV2> {
  int tab = 0;
  String? sectionId;

  // Detalle del local. Los demás locales lo piden en cada reconstrucción (como
  // siempre); la tienda de supermercado lo guarda para no volver a pedir miles
  // de productos con cada cambio del carrito.
  Future<Map<String, dynamic>>? _marketFuture;

  Future<Map<String, dynamic>> _fetchDetail() => widget.service
      .marketplaceMerchantDetailV2(widget.merchant['id'].toString());

  Future<Map<String, dynamic>> _detailFuture() {
    if (_marketFuture != null) return _marketFuture!;
    if (isMarketStoreMerchant(widget.merchant)) {
      return _marketFuture = _fetchDetail();
    }
    return _fetchDetail();
  }

  // Productos y categorías ya convertidos para la tienda de supermercado.
  Object? _marketSource;
  List<Map<String, dynamic>> _marketProducts = const [];
  List<Map<String, dynamic>> _marketCategories = const [];

  @override
  Widget build(BuildContext context) =>
      _DTheme(child: Builder(builder: _buildThemed));

  Widget _marketStore(
    Map<String, dynamic> data,
    Map<String, dynamic> merchant,
  ) {
    if (!identical(_marketSource, data)) {
      _marketSource = data;
      _marketProducts = _dRows(data['products']);
      _marketCategories = _dRows(data['categories']);
    }
    final items = widget.cartItems?.call() ?? const <DeliveryCartItem>[];
    final total = items.fold<double>(0, (sum, item) => sum + item.total);
    return MarketStoreView(
      merchant: merchant,
      products: _marketProducts,
      categories: _marketCategories,
      qtyOf: (id) => items
          .where((item) => item.productId == id)
          .fold<int>(0, (sum, item) => sum + item.quantity),
      cartCount: widget.cartCount(),
      cartTotal: total,
      leading: widget.leading,
      onCart: widget.onCart,
      onOpenProduct: (product) => _openMarketProduct(product),
      onAdd: (product) => _marketAdd(product, merchant),
      onRemove: (product) {
        widget.onDecrement?.call(product['id'].toString());
        setState(() {});
      },
    );
  }

  void _openMarketProduct(Map<String, dynamic> product) {
    Navigator.push(
      context,
      _ProductSheetRoute(
        builder: (_) => _DeliveryProductPage(
          service: widget.service,
          productId: product['id'].toString(),
          onAdd: widget.onAdd,
          onCart: widget.onCart,
          cartCount: widget.cartCount,
        ),
      ),
    ).then(
      (_) => setState(() {
        // Al volver de la hoja se refresca el detalle, como en los demás locales.
        if (_marketFuture != null) _marketFuture = _fetchDetail();
      }),
    );
  }

  /// Suma una unidad con el botón +. Si el producto tiene opciones por elegir
  /// se abre su hoja; si el local está cerrado no se agrega.
  Future<void> _marketAdd(
    Map<String, dynamic> product,
    Map<String, dynamic> merchant,
  ) async {
    if (marketMerchantClosed(merchant, MarketMerchantLive.notifier.value)) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text(kMarketClosedButton)));
      return;
    }
    final hasOptions = _dRows(
      product['modifier_groups'],
    ).any((group) => _dRows(group['options']).isNotEmpty);
    if (hasOptions) {
      _openMarketProduct(product);
      return;
    }
    final unit = _dNumber(
      product['effective_price'] ?? marketPriceInfo(product).current,
    );
    await widget.onAdd(
      DeliveryCartItem(
        product: {...product, 'merchant_name': merchant['name']},
        modifierIds: const [],
        modifiers: const [],
        note: '',
        quantity: 1,
        unitPrice: unit,
      ),
    );
    if (mounted) setState(() {});
  }

  Widget _buildThemed(BuildContext context) {
    return FutureBuilder<Map<String, dynamic>>(
      future: _detailFuture(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData) {
          return const Scaffold(body: ExpressSkeleton(ExpressSkeletonKind.shop));
        }
        if (snapshot.hasError) {
          // Un detalle guardado que falló no se reutiliza: Reintentar lo pide de nuevo.
          _marketFuture = null;
          return Scaffold(
            appBar: AppBar(),
            body: _DeliveryError(
              error: snapshot.error.toString(),
              onRetry: () => setState(() {}),
            ),
          );
        }

        final data = snapshot.data ?? const <String, dynamic>{};
        final merchant = data['merchant'] is Map
            ? Map<String, dynamic>.from(data['merchant'] as Map)
            : widget.merchant;
        if (isMarketStoreMerchant(merchant)) {
          _marketFuture ??= Future.value(data);
          return _marketStore(data, merchant);
        }
        final products = _dRows(data['products']);
        final sections = _dRows(data['menu_sections']);
        final reviews = _dRows(data['reviews']);
        final currency = merchant['currency_code']?.toString() ?? 'CLP';
        final filtered = sectionId == null
            ? products
            : products
                  .where((p) => p['menu_section_id']?.toString() == sectionId)
                  .toList();

        return Scaffold(
          backgroundColor: _dCanvas(context),
          bottomNavigationBar: widget.cartCount() == 0
              ? null
              : SafeArea(
                  minimum: const EdgeInsets.all(14),
                  child: FilledButton.icon(
                    onPressed: widget.onCart,
                    style: FilledButton.styleFrom(
                      backgroundColor: _dBlue,
                      foregroundColor: Colors.white,
                      minimumSize: const Size.fromHeight(50),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    icon: Icon(Icons.shopping_bag_rounded),
                    label: Text(
                      'Ver carrito · ' + widget.cartCount().toString(),
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                ),
          body: ListView(
            padding: const EdgeInsets.only(bottom: 100),
            children: [
              ValueListenableBuilder<Map<String, bool>>(
                valueListenable: MarketMerchantLive.notifier,
                builder: (context, live, _) =>
                    marketMerchantClosed(merchant, live)
                    ? const MarketClosedNotice()
                    : const SizedBox.shrink(),
              ),
              Stack(
                children: [
                  _MerchantCoverHero(
                    merchant: merchant,
                    height: 200,
                    logoFallback: false,
                    icon: Icons.restaurant_rounded,
                    iconSize: 64,
                  ),
                  Positioned(
                    left: 14,
                    top: MediaQuery.of(context).padding.top + 20,
                    child:
                        widget.leading ??
                        _DRoundButton(
                          icon: Icons.arrow_back_rounded,
                          tooltip: 'Volver',
                          onTap: () => Navigator.maybePop(context),
                        ),
                  ),
                  Positioned(
                    right: 14,
                    top: MediaQuery.of(context).padding.top + 20,
                    child: _DRoundButton(
                      icon: Icons.shopping_bag_rounded,
                      tooltip: 'Carrito',
                      badge: widget.cartCount(),
                      onTap: widget.cartCount() > 0 ? widget.onCart : null,
                    ),
                  ),
                ],
              ),
              Container(
                margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                transform: Matrix4.translationValues(0, -26, 0),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: _dSurface(context),
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: _dBorderColor(context)),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x14000000),
                      blurRadius: 18,
                      offset: Offset(0, 7),
                    ),
                  ],
                ),
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 34),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            merchant['name']?.toString() ?? 'Local',
                            style: TextStyle(
                              color: _dText(context),
                              fontSize: 20,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            merchant['description']?.toString() ?? '',
                            style: TextStyle(color: _dMutedText(context)),
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 7,
                            runSpacing: 7,
                            children: [
                              _MiniPill(
                                icon: Icons.star_rounded,
                                label: (merchant['rating'] ?? '5.0').toString(),
                              ),
                              _MiniPill(
                                icon: Icons.schedule_rounded,
                                label:
                                    (merchant['eta_min_minutes'] ?? 15)
                                        .toString() +
                                    '-' +
                                    (merchant['eta_max_minutes'] ?? 40)
                                        .toString() +
                                    ' min',
                              ),
                              _MiniPill(
                                icon: Icons.delivery_dining_rounded,
                                label: _dMoney(
                                  merchant['delivery_fee'],
                                  currency,
                                ),
                              ),
                              if (merchant['plus_enabled'] == true)
                                const _MiniPill(
                                  icon: Icons.bolt_rounded,
                                  label: 'Express Plus',
                                  highlighted: true,
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    Positioned(
                      left: 0,
                      top: -64,
                      child: _MerchantLogoBox(
                        url: merchant['image_url']?.toString(),
                        name: merchant['name']?.toString(),
                        size: 80,
                      ),
                    ),
                  ],
                ),
              ),
              Transform.translate(
                offset: const Offset(0, -14),
                child: Container(
                  margin: const EdgeInsets.symmetric(horizontal: 16),
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(color: _dBorderColor(context)),
                    ),
                  ),
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final entry in const [
                          (0, 'Menú'),
                          (1, 'Opiniones'),
                          (2, 'Información'),
                        ])
                          InkWell(
                            onTap: () => setState(() => tab = entry.$1),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 12,
                              ),
                              decoration: BoxDecoration(
                                border: Border(
                                  bottom: BorderSide(
                                    width: 3,
                                    color: tab == entry.$1
                                        ? _dBrand(context)
                                        : Colors.transparent,
                                  ),
                                ),
                              ),
                              child: Text(
                                entry.$2,
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: tab == entry.$1
                                      ? _dBrand(context)
                                      : _dMutedText(context),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              if (tab == 0) ...[
                if (sections.isNotEmpty)
                  SizedBox(
                    height: 40,
                    child: ListView(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      scrollDirection: Axis.horizontal,
                      children: [
                        ChoiceChip(
                          label: Text('Todo'),
                          selected: sectionId == null,
                          onSelected: (_) => setState(() => sectionId = null),
                        ),
                        const SizedBox(width: 7),
                        ...sections.expand(
                          (section) => [
                            ChoiceChip(
                              label: Text(
                                section['name']?.toString() ?? 'Menú',
                              ),
                              selected: sectionId == section['id']?.toString(),
                              onSelected: (_) => setState(
                                () => sectionId = section['id']?.toString(),
                              ),
                            ),
                            const SizedBox(width: 7),
                          ],
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 12),
                ..._groupProducts(filtered).entries.map(
                  (entry) => Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          entry.key,
                          style: TextStyle(
                            color: _dText(context),
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(height: 8),
                        ...entry.value.map(
                          (product) => Padding(
                            padding: const EdgeInsets.only(bottom: 9),
                            child: _MerchantProductRow(
                              product: product,
                              onTap: () => Navigator.push(
                                context,
                                _ProductSheetRoute(
                                  builder: (_) => _DeliveryProductPage(
                                    service: widget.service,
                                    productId: product['id'].toString(),
                                    onAdd: widget.onAdd,
                                    onCart: widget.onCart,
                                    cartCount: widget.cartCount,
                                  ),
                                ),
                              ).then((_) {
                                if (mounted) setState(() {});
                              }),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ] else if (tab == 1) ...[
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: reviews.isEmpty
                      ? (ExpressRuntimeChannel.previewMode
                            ? const Column(
                                children: [
                                  _PreviewReviewCard(
                                    title: 'Opinión de prueba',
                                    text:
                                        'Muy buena presentación y entrega rápida.',
                                    rating: 5,
                                  ),
                                  _PreviewReviewCard(
                                    title: 'Opinión de prueba',
                                    text: 'Producto recibido correctamente.',
                                    rating: 4,
                                  ),
                                ],
                              )
                            : const _DeliveryEmpty(
                                icon: Icons.rate_review_outlined,
                                title: 'Sin opiniones todavía',
                                text:
                                    'Las opiniones de clientes aparecerán aquí.',
                              ))
                      : Column(
                          children: reviews
                              .map((r) => _ReviewCard(review: r))
                              .toList(),
                        ),
                ),
              ] else
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                  child: Card(
                    child: Column(
                      children: [
                        ListTile(
                          leading: Icon(Icons.location_on_outlined),
                          title: Text('Dirección'),
                          subtitle: Text(
                            merchant['address']?.toString() ?? '—',
                          ),
                        ),
                        const Divider(height: 1),
                        ListTile(
                          leading: Icon(Icons.schedule_outlined),
                          title: Text('Horario'),
                          subtitle: Text(
                            formatBusinessHours(
                                  merchant['business_hours'],
                                ).isNotEmpty
                                ? formatBusinessHours(
                                    merchant['business_hours'],
                                  )
                                : 'Horario de prueba · Lun–Dom 10:00–22:00',
                          ),
                        ),
                        const Divider(height: 1),
                        ListTile(
                          leading: Icon(Icons.shopping_bag_outlined),
                          title: Text('Pedido mínimo'),
                          subtitle: Text(
                            _dMoney(merchant['minimum_order'], currency),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Map<String, List<Map<String, dynamic>>> _groupProducts(
    List<Map<String, dynamic>> rows,
  ) {
    final result = <String, List<Map<String, dynamic>>>{};
    for (final row in rows) {
      final section = row['section_name']?.toString() ?? 'Menú';
      result.putIfAbsent(section, () => []).add(row);
    }
    return result;
  }
}

/// Ruta que muestra una pantalla como hoja que sube desde abajo.
class _ProductSheetRoute<T> extends PageRouteBuilder<T> {
  _ProductSheetRoute({required WidgetBuilder builder})
    : super(
        opaque: false,
        barrierDismissible: true,
        barrierLabel: 'Cerrar',
        barrierColor: const Color(0x80060A18),
        transitionDuration: const Duration(milliseconds: 280),
        reverseTransitionDuration: const Duration(milliseconds: 220),
        pageBuilder: (context, _, __) => Align(
          alignment: Alignment.bottomCenter,
          child: FractionallySizedBox(
            heightFactor: .92,
            widthFactor: 1,
            child: ClipRRect(
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(26),
              ),
              child: builder(context),
            ),
          ),
        ),
        transitionsBuilder: (context, animation, _, child) => SlideTransition(
          position: Tween<Offset>(begin: const Offset(0, 1), end: Offset.zero)
              .animate(
                CurvedAnimation(parent: animation, curve: Curves.easeOutCubic),
              ),
          child: child,
        ),
      );
}

/// Tema común de Express Delivery: botones azules de marca, esquinas
/// redondeadas, tarjetas con borde y campos de texto suaves.
class _DTheme extends StatelessWidget {
  final Widget child;

  const _DTheme({required this.child});

  @override
  Widget build(BuildContext context) {
    final base = Theme.of(context);
    final brand = _dBrand(context);
    final radius = BorderRadius.circular(14);
    OutlineInputBorder border(Color color, [double width = 1]) =>
        OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(color: color, width: width),
        );
    return Theme(
      data: base.copyWith(
        scaffoldBackgroundColor: _dCanvas(context),
        colorScheme: base.colorScheme.copyWith(
          primary: brand,
          onPrimary: _dDark(context) ? PassengerPalette.ink : Colors.white,
          primaryContainer: _dBrandSoft(context),
          onPrimaryContainer: brand,
          secondaryContainer: _dBrandSoft(context),
          onSecondaryContainer: brand,
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            // El relleno es el azul de marca también en modo oscuro.
            backgroundColor: _dBlue,
            foregroundColor: Colors.white,
            disabledBackgroundColor: _dSurfaceAlt(context),
            disabledForegroundColor: _dMutedText(context),
            minimumSize: const Size(0, 48),
            shape: RoundedRectangleBorder(borderRadius: radius),
            textStyle: const TextStyle(fontWeight: FontWeight.w800),
          ),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            foregroundColor: _dText(context),
            minimumSize: const Size(0, 46),
            side: BorderSide(color: _dBorderColor(context)),
            shape: RoundedRectangleBorder(borderRadius: radius),
            textStyle: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
        appBarTheme: base.appBarTheme.copyWith(
          backgroundColor: _dSurface(context),
          foregroundColor: _dText(context),
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
        ),
        cardTheme: CardThemeData(
          color: _dSurface(context),
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(color: _dBorderColor(context)),
          ),
        ),
        chipTheme: base.chipTheme.copyWith(
          backgroundColor: _dSurface(context),
          selectedColor: _dBrandSoft(context),
          side: BorderSide(
            color: _dDark(context)
                ? _dBorderColor(context)
                : PassengerPalette.fieldLine,
          ),
          showCheckmark: false,
          labelStyle: TextStyle(
            color: _dText(context),
            fontSize: 13,
            fontWeight: FontWeight.w700,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: _dSurface(context),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 12,
          ),
          enabledBorder: border(_dBorderColor(context)),
          border: border(_dBorderColor(context)),
          focusedBorder: border(brand, 1.6),
        ),
        dividerTheme: DividerThemeData(color: _dBorderColor(context)),
      ),
      child: child,
    );
  }
}

/// Barra flotante «Ver carrito · N · total» de las portadas.
class _CoverCartBar extends StatelessWidget {
  final int count;
  final double total;
  final String currency;
  final VoidCallback onTap;

  const _CoverCartBar({
    required this.count,
    required this.total,
    required this.currency,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: PassengerPalette.blue,
      elevation: 6,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: SizedBox(
          height: 52,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                Icons.shopping_bag_rounded,
                color: Colors.white,
                size: 20,
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  'Ver carrito · $count · ${_dMoney(total, currency)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Botón redondo sobre la portada (volver, carrito).
class _DRoundButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;
  final int badge;

  const _DRoundButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.badge = 0,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: _dSurface(context),
        shape: const CircleBorder(),
        elevation: 3,
        shadowColor: const Color(0x2911182A),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: 52,
            height: 52,
            // Centrado: con la insignia visible, Badge no centra el ícono solo.
            child: Center(
              child: Badge(
                isLabelVisible: badge > 0,
                label: Text(badge.toString()),
                child: Icon(
                  icon,
                  color: onTap == null ? _dMutedText(context) : _dText(context),
                  size: 21,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DeliveryProductPage extends StatefulWidget {
  final ExpressService service;
  final String productId;
  final DeliveryAddItem onAdd;
  final VoidCallback onCart;
  final int Function() cartCount;

  const _DeliveryProductPage({
    required this.service,
    required this.productId,
    required this.onAdd,
    required this.onCart,
    required this.cartCount,
  });

  @override
  State<_DeliveryProductPage> createState() => _DeliveryProductPageState();
}

class _DeliveryProductPageState extends State<_DeliveryProductPage> {
  int quantity = 1;
  final selected = <String>{};
  final note = TextEditingController();

  @override
  void dispose() {
    note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      _DTheme(child: Builder(builder: _buildThemed));

  Widget _buildThemed(BuildContext context) {
    return FutureBuilder<Map<String, dynamic>>(
      future: widget.service.marketplaceProductDetailV2(widget.productId),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData) {
          return const Scaffold(body: ExpressSkeleton(ExpressSkeletonKind.shop));
        }
        if (snapshot.hasError) {
          return Scaffold(
            appBar: AppBar(),
            body: _DeliveryError(error: snapshot.error.toString()),
          );
        }

        final data = snapshot.data ?? const <String, dynamic>{};
        final product = data['product'] is Map
            ? Map<String, dynamic>.from(data['product'] as Map)
            : <String, dynamic>{};
        final groups = _dRows(data['modifier_groups']);
        final reviews = _dRows(data['reviews']);
        final recommendations = _dRows(data['recommendations']);
        final currency = product['currency_code']?.toString() ?? 'CLP';
        final base = _dNumber(product['effective_price']);
        double extras = 0;
        final selectedOptions = <Map<String, dynamic>>[];
        for (final group in groups) {
          for (final option in _dRows(group['options'])) {
            if (selected.contains(option['id']?.toString())) {
              extras += _dNumber(option['price_delta']);
              selectedOptions.add(option);
            }
          }
        }
        final total = (base + extras) * quantity;

        return Scaffold(
          backgroundColor: _dCanvas(context),
          bottomNavigationBar: SafeArea(
            minimum: const EdgeInsets.fromLTRB(16, 10, 16, 14),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  decoration: BoxDecoration(
                    color: _dSurface(context),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: _dBorderColor(context)),
                  ),
                  child: Row(
                    children: [
                      _CartQtyButton(
                        icon: Icons.remove_rounded,
                        onTap: quantity > 1
                            ? () => setState(() => quantity--)
                            : () {},
                      ),
                      SizedBox(
                        width: 30,
                        child: Text(
                          quantity.toString(),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: _dText(context),
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                      _CartQtyButton(
                        icon: Icons.add_rounded,
                        onTap: () => setState(() => quantity++),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ValueListenableBuilder<Map<String, bool>>(
                    valueListenable: MarketMerchantLive.notifier,
                    builder: (context, live, _) {
                      final closed = marketMerchantIdClosed(
                        product['merchant_id']?.toString(),
                        live,
                        openOverride:
                            product['merchant_open_override'] ??
                            product['open_override'],
                      );
                      return FilledButton(
                        onPressed: closed
                            ? null
                            : () => _add(
                                product,
                                groups,
                                selectedOptions,
                                base + extras,
                              ),
                        style: FilledButton.styleFrom(
                          backgroundColor: _dBlue,
                          foregroundColor: Colors.white,
                          minimumSize: const Size.fromHeight(50),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        child: Text(
                          closed
                              ? kMarketClosedButton
                              : 'Agregar · ' + _dMoney(total, currency),
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
          body: ListView(
            padding: const EdgeInsets.only(bottom: 100),
            children: [
              Stack(
                children: [
                  _NetworkHero(
                    url: product['image_url']?.toString(),
                    icon: Icons.fastfood_rounded,
                    height: 210,
                  ),
                  Positioned(
                    right: 14,
                    top: 14,
                    child: _DRoundButton(
                      icon: Icons.close_rounded,
                      tooltip: 'Cerrar',
                      onTap: () => Navigator.maybePop(context),
                    ),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (_dNumber(product['effective_price']) <
                        _dNumber(product['price']))
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: _dDark(context)
                              ? const Color(0xFF143326)
                              : PassengerPalette.greenLight,
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Text(
                          product['promo_label']?.toString() ?? 'Promoción',
                          style: TextStyle(
                            color: PassengerPalette.green,
                            fontWeight: FontWeight.w900,
                            fontSize: 11,
                          ),
                        ),
                      ),
                    const SizedBox(height: 8),
                    Text(
                      product['name']?.toString() ?? 'Producto',
                      style: TextStyle(
                        color: _dText(context),
                        fontSize: 21,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      product['description']?.toString() ?? '',
                      style: TextStyle(
                        color: _dMutedText(context),
                        height: 1.35,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Text(
                          _dMoney(product['effective_price'], currency),
                          style: TextStyle(
                            color: _dText(context),
                            fontSize: 20,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        if (_dNumber(product['effective_price']) <
                            _dNumber(product['price'])) ...[
                          const SizedBox(width: 8),
                          Text(
                            _dMoney(product['price'], currency),
                            style: TextStyle(
                              color: _dMutedText(context),
                              decoration: TextDecoration.lineThrough,
                            ),
                          ),
                        ],
                        const Spacer(),
                        Icon(
                          Icons.star_rounded,
                          color: PassengerPalette.star,
                          size: 18,
                        ),
                        Text(
                          ' ' + (product['rating'] ?? 0).toString(),
                          style: TextStyle(
                            color: _dText(context),
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    ...groups.map(
                      (group) => _ModifierGroup(
                        group: group,
                        selected: selected,
                        onToggle: (id) => setState(() {
                          final max = (_dNumber(
                            group['max_select'],
                          ).round()).clamp(1, 99);
                          final options = _dRows(group['options']);
                          final ids = options
                              .map((e) => e['id']?.toString())
                              .whereType<String>()
                              .toSet();
                          final selectedInGroup = selected
                              .where(ids.contains)
                              .toList();
                          if (selected.contains(id)) {
                            selected.remove(id);
                          } else {
                            if (max == 1) {
                              selected.removeAll(ids);
                            } else if (selectedInGroup.length >= max) {
                              return;
                            }
                            selected.add(id);
                          }
                        }),
                        currency: currency,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: note,
                      maxLines: 1,
                      decoration: const InputDecoration(
                        isDense: true,
                        labelText: 'Nota del producto',
                        hintText: 'Ej. sin cebolla',
                        prefixIcon: Icon(Icons.notes_rounded, size: 18),
                      ),
                    ),
                    if (recommendations.isNotEmpty) ...[
                      const SizedBox(height: 20),
                      const _SectionTitle(
                        title: 'Otras personas lo combinaron con',
                      ),
                      const SizedBox(height: 10),
                      ContentSizedHorizontalList(
                        itemCount: recommendations.length,
                        separatorBuilder: (_, __) => const SizedBox(width: 10),
                        itemBuilder: (context, index) => SizedBox(
                          width: 160,
                          child: _ProductCard(
                            product: recommendations[index],
                            onTap: () => Navigator.pushReplacement(
                              context,
                              _ProductSheetRoute(
                                builder: (_) => _DeliveryProductPage(
                                  service: widget.service,
                                  productId: recommendations[index]['id']
                                      .toString(),
                                  onAdd: widget.onAdd,
                                  onCart: widget.onCart,
                                  cartCount: widget.cartCount,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                    if (reviews.isNotEmpty) ...[
                      const SizedBox(height: 20),
                      const _SectionTitle(title: 'Opiniones del producto'),
                      const SizedBox(height: 8),
                      ...reviews.take(5).map((r) => _ReviewCard(review: r)),
                    ],
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _add(
    Map<String, dynamic> product,
    List<Map<String, dynamic>> groups,
    List<Map<String, dynamic>> selectedOptions,
    double unitPrice,
  ) async {
    for (final group in groups) {
      final options = _dRows(group['options']);
      final ids = options
          .map((e) => e['id']?.toString())
          .whereType<String>()
          .toSet();
      final count = selected.where(ids.contains).length;
      final min = _dNumber(group['min_select']).round();
      final max = _dNumber(group['max_select']).round();
      if (count < min ||
          count > max ||
          (group['required'] == true && count == 0)) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Completa la opción: ' +
                  (group['name']?.toString() ?? 'Selección'),
            ),
          ),
        );
        return;
      }
    }

    final added = await widget.onAdd(
      DeliveryCartItem(
        product: product,
        modifierIds: selected.toList(),
        modifiers: selectedOptions,
        note: note.text.trim(),
        quantity: quantity,
        unitPrice: unitPrice,
      ),
    );
    if (!added || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Producto agregado al carrito.')),
    );
    Navigator.of(context).maybePop();
  }
}

class _DeliveryCartPage extends StatefulWidget {
  final ExpressService service;
  final List<DeliveryCartItem> items;
  final Map<String, dynamic> home;
  final VoidCallback onChanged;
  final VoidCallback onClear;

  final ValueChanged<String?>? onAddress;

  const _DeliveryCartPage({
    this.onAddress,
    required this.service,
    required this.items,
    required this.home,
    required this.onChanged,
    required this.onClear,
  });

  @override
  State<_DeliveryCartPage> createState() => _DeliveryCartPageState();
}

class _DeliveryCartPageState extends State<_DeliveryCartPage> {
  Future<Map<String, dynamic>>? recommendationsFuture;
  String? _merchantId;
  Object? _detailOpenOverride;
  Object? _minimumOrder;

  @override
  void initState() {
    super.initState();
    if (widget.items.isNotEmpty) {
      _merchantId = widget.items.first.merchantId;
      final future = widget.service.marketplaceMerchantDetailV2(_merchantId!);
      recommendationsFuture = future;
      // Respaldo si aún no llega el estado en vivo: open_override del detalle.
      future
          .then((detail) {
            final m = detail['merchant'];
            if (mounted && m is Map) {
              setState(() {
                _detailOpenOverride = m['open_override'];
                _minimumOrder = m['minimum_order'];
              });
            }
          })
          .catchError((_) {});
    }
  }

  double get subtotal =>
      widget.items.fold<double>(0, (sum, item) => sum + item.total);

  @override
  Widget build(BuildContext context) =>
      _DTheme(child: Builder(builder: _buildThemed));

  Widget _buildThemed(BuildContext context) {
    final currency = widget.items.isEmpty
        ? 'CLP'
        : widget.items.first.product['currency_code']?.toString() ?? 'CLP';
    final merchantName = widget.items.isEmpty
        ? 'Express Delivery'
        : widget.items.first.product['merchant_name']?.toString() ??
              'Tu pedido';
    final itemCount = widget.items.fold<int>(
      0,
      (sum, item) => sum + item.quantity,
    );

    return Scaffold(
      backgroundColor: _dCanvas(context),
      appBar: AppBar(
        backgroundColor: _dSurface(context),
        surfaceTintColor: _dSurface(context),
        foregroundColor: _dText(context),
        title: Text(
          'Carrito',
          style: TextStyle(color: _dText(context), fontWeight: FontWeight.w900),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 14),
            child: Center(
              child: Badge(
                label: Text(itemCount.toString()),
                isLabelVisible: itemCount > 0,
                child: Icon(Icons.shopping_bag_rounded, color: _dText(context)),
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: widget.items.isEmpty
          ? null
          : SafeArea(
              minimum: const EdgeInsets.fromLTRB(14, 8, 14, 12),
              child: ValueListenableBuilder<Map<String, bool>>(
                valueListenable: MarketMerchantLive.notifier,
                builder: (context, live, _) {
                  final closed = marketMerchantIdClosed(
                    _merchantId,
                    live,
                    openOverride: _detailOpenOverride,
                  );
                  final missing = marketMinimumMissing(
                    subtotal,
                    _minimumOrder,
                    currency,
                  );
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (closed) const MarketClosedNotice(),
                      if (!closed && missing != null)
                        _MinimumOrderNotice(missing),
                      FilledButton(
                        onPressed:
                            closed || missing != null ? null : _checkout,
                        style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(50),
                        ),
                        child: Text(
                          closed
                              ? kMarketClosedButton
                              : 'Ir a pagar · ' + _dMoney(subtotal, currency),
                          style: const TextStyle(fontWeight: FontWeight.w900),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
      body: widget.items.isEmpty
          ? const _DeliveryEmpty(
              icon: Icons.shopping_bag_outlined,
              title: 'Tu carrito está vacío',
              text: 'Agrega productos para continuar.',
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 18),
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: _dSurface(context),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: _dBorderColor(context)),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: _dSoftBlue(context),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(
                          Icons.storefront_rounded,
                          color: _dBlue,
                          size: 21,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              merchantName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: _dText(context),
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            Text(
                              itemCount.toString() +
                                  (itemCount == 1 ? ' producto' : ' productos'),
                              style: TextStyle(
                                color: _dMutedText(context),
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        _dMoney(subtotal, currency),
                        style: TextStyle(
                          color: _dBrand(context),
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                ...List.generate(widget.items.length, (index) {
                  final item = widget.items[index];
                  final unitLabel =
                      _dMoney(item.unitPrice, currency) +
                      ' × ' +
                      item.quantity.toString();
                  return Container(
                    margin: const EdgeInsets.only(bottom: 9),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: _dSurface(context),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: _dBorderColor(context)),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(11),
                          child: SizedBox(
                            width: 64,
                            height: 64,
                            child: _NetworkHero(
                              url: item.product['image_url']?.toString(),
                              icon: Icons.fastfood_rounded,
                              height: 64,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                item.product['name']?.toString() ?? 'Producto',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: _dText(context),
                                  fontWeight: FontWeight.w900,
                                  height: 1.08,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                unitLabel,
                                style: TextStyle(
                                  color: _dMutedText(context),
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              if (item.modifiers.isNotEmpty) ...[
                                const SizedBox(height: 4),
                                Wrap(
                                  spacing: 4,
                                  runSpacing: 3,
                                  children: item.modifiers
                                      .map(
                                        (e) => Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 6,
                                            vertical: 3,
                                          ),
                                          decoration: BoxDecoration(
                                            color: _dSurfaceAlt(context),
                                            borderRadius: BorderRadius.circular(
                                              8,
                                            ),
                                          ),
                                          child: Text(
                                            e['name']?.toString() ?? '',
                                            style: TextStyle(
                                              color: _dMutedText(context),
                                              fontSize: 9.5,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                      )
                                      .toList(),
                                ),
                              ],
                              if (item.note.isNotEmpty) ...[
                                const SizedBox(height: 4),
                                Row(
                                  children: [
                                    const Icon(
                                      Icons.notes_rounded,
                                      size: 13,
                                      color: _dBlue,
                                    ),
                                    const SizedBox(width: 4),
                                    Expanded(
                                      child: Text(
                                        item.note,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: _dMutedText(context),
                                          fontSize: 10,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                              const SizedBox(height: 5),
                              Text(
                                _dMoney(item.total, currency),
                                style: TextStyle(
                                  color: _dBrand(context),
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          decoration: BoxDecoration(
                            color: _dSurfaceAlt(context),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _CartQtyButton(
                                icon: Icons.add_rounded,
                                onTap: () => setState(() {
                                  item.quantity++;
                                  widget.onChanged();
                                }),
                              ),
                              Text(
                                item.quantity.toString(),
                                style: TextStyle(
                                  color: _dText(context),
                                  fontSize: 12,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                              _CartQtyButton(
                                icon: Icons.remove_rounded,
                                onTap: () => setState(() {
                                  item.quantity--;
                                  if (item.quantity <= 0) {
                                    widget.items.removeAt(index);
                                  }
                                  widget.onChanged();
                                }),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                }),
                FutureBuilder<Map<String, dynamic>>(
                  future: recommendationsFuture,
                  builder: (context, snapshot) {
                    final inCart = widget.items
                        .map((row) => row.productId)
                        .toSet();
                    final recommendations = _dRows(snapshot.data?['products'])
                        .where(
                          (row) =>
                              !inCart.contains(row['id']?.toString()) &&
                              row['active'] != false,
                        )
                        .take(8)
                        .toList();
                    if (recommendations.isEmpty) {
                      return const SizedBox.shrink();
                    }
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: 8),
                        const _SectionTitle(
                          title: 'Productos sugeridos',
                          subtitle: 'Puedes agregar algo más del mismo local.',
                        ),
                        const SizedBox(height: 8),
                        ContentSizedHorizontalList(
                            itemCount: recommendations.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(width: 9),
                            itemBuilder: (context, index) => SizedBox(
                              width: 154,
                              child: _ProductCard(
                                product: recommendations[index],
                                onTap: () => Navigator.push(
                                  context,
                                  _ProductSheetRoute(
                                    builder: (_) => _DeliveryProductPage(
                                      service: widget.service,
                                      productId: recommendations[index]['id']
                                          .toString(),
                                      onAdd: (item) async {
                                        setState(() {
                                          final existing = widget.items
                                              .indexWhere(
                                                (row) =>
                                                    row.lineKey == item.lineKey,
                                              );
                                          if (existing >= 0) {
                                            widget.items[existing].quantity +=
                                                item.quantity;
                                          } else {
                                            widget.items.add(item);
                                          }
                                          widget.onChanged();
                                        });
                                        return true;
                                      },
                                      onCart: () => Navigator.pop(context),
                                      cartCount: () => widget.items.fold<int>(
                                        0,
                                        (sum, row) => sum + row.quantity,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.restaurant_menu_rounded),
                  label: const Text('Volver al local y agregar más'),
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 11,
                  ),
                  decoration: BoxDecoration(
                    color: _dSurface(context),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: _dBorderColor(context)),
                  ),
                  child: Row(
                    children: [
                      Text(
                        'Subtotal',
                        style: TextStyle(
                          color: _dText(context),
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const Spacer(),
                      Text(
                        _dMoney(subtotal, currency),
                        style: TextStyle(
                          color: _dBrand(context),
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }

  void _checkout() {
    if (widget.items.isEmpty) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        settings: const RouteSettings(name: kMarketShoppingRoute),
        builder: (_) => _DeliveryCheckoutV2Page(
          service: widget.service,
          items: widget.items,
          home: widget.home,
          onAddress: widget.onAddress,
          onOrderPlaced: () {
            widget.onClear();
            if (mounted) setState(() {});
          },
        ),
      ),
    );
  }
}

class _MinimumOrderNotice extends StatelessWidget {
  const _MinimumOrderNotice(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: _dText(context),
            fontWeight: FontWeight.w800,
          ),
        ),
      );
}

class _DeliveryCheckoutV2Page extends StatefulWidget {
  final ExpressService service;
  final List<DeliveryCartItem> items;
  final Map<String, dynamic> home;
  final VoidCallback onOrderPlaced;
  final ValueChanged<String?>? onAddress;

  const _DeliveryCheckoutV2Page({
    this.onAddress,
    required this.service,
    required this.items,
    required this.home,
    required this.onOrderPlaced,
  });

  @override
  State<_DeliveryCheckoutV2Page> createState() =>
      _DeliveryCheckoutV2PageState();
}

class _DeliveryCheckoutV2PageState extends State<_DeliveryCheckoutV2Page> {
  // Vacío hasta que la cotización diga qué tiene prendido el local.
  String paymentMethod = '';
  bool quoteFailed = false;
  String deliveryOption = 'door';
  double tip = 0;
  double donation = 0;
  bool priority = false;
  bool placing = false;
  final coupon = TextEditingController();
  final merchantNote = TextEditingController();
  final deliveryInstructions = TextEditingController();
  Map<String, dynamic>? quote;
  int _quoteRequest = 0;
  // Los métodos de pago cambian en vivo: aviso del local y al volver a la app.
  StreamSubscription<String>? _liveChanges;
  late final AppLifecycleListener _lifecycle;
  Map<String, dynamic> merchantDetail = <String, dynamic>{};
  Map<String, dynamic> selectedCheckoutAddress = <String, dynamic>{};
  String? billingProfileId;
  // Prueba real de Veripagos (cuentas de Prueba en zonas con el interruptor).
  bool realQrTest = false;

  // Se guardan al abrir: el carrito se vacía al confirmar y `items.first` fallaría.
  late final String _merchantId = widget.items.first.merchantId;
  late final Map<String, dynamic> _firstProduct;

  @override
  void initState() {
    super.initState();
    _firstProduct = widget.items.first.product;
    if (widget.home['selected_address'] is Map) {
      selectedCheckoutAddress = Map<String, dynamic>.from(
        widget.home['selected_address'] as Map,
      );
    }
    _loadBillingAndQuote();
    _loadRealQrTest();
    _liveChanges = MarketMerchantLive.changes.listen((id) {
      if (id.isEmpty || id == _merchantId) _requoteLive();
    });
    _lifecycle = AppLifecycleListener(onResume: _requoteLive);
  }

  Future<void> _loadRealQrTest() async {
    if (widget.home['channel']?.toString() != 'preview') return;
    final on = await widget.service.marketplaceVeripagosRealTestEnabled(
      zoneId: zone['id']?.toString(),
    );
    if (mounted && on != realQrTest) setState(() => realQrTest = on);
  }

  /// Vuelve a pedir la cotización sin que el cliente toque nada.
  void _requoteLive() {
    if (!mounted || quote == null || placing) return;
    unawaited(_requote(silent: true));
  }

  @override
  void dispose() {
    _liveChanges?.cancel();
    _lifecycle.dispose();
    coupon.dispose();
    merchantNote.dispose();
    deliveryInstructions.dispose();
    super.dispose();
  }

  Map<String, dynamic> get address => selectedCheckoutAddress;

  Map<String, dynamic> get zone {
    return widget.home['zone'] is Map
        ? Map<String, dynamic>.from(widget.home['zone'] as Map)
        : <String, dynamic>{};
  }

  Map<String, dynamic> get merchant =>
      merchantDetail.isNotEmpty ? merchantDetail : _firstProduct;

  Future<void> _loadBillingAndQuote() async {
    try {
      final detail = await widget.service.marketplaceMerchantDetailV2(
        _merchantId,
      );
      if (detail['merchant'] is Map) {
        merchantDetail = Map<String, dynamic>.from(detail['merchant'] as Map);
      }
    } catch (_) {}
    final country = zone['country_code']?.toString();
    if (country != null && country.isNotEmpty) {
      try {
        final profile = await widget.service.marketplaceBillingProfile(country);
        billingProfileId = profile?['id']?.toString();
      } catch (_) {}
    }
    await _requote();
  }

  Future<void> _requote({
    bool notifyCoupon = false,
    bool silent = false,
  }) async {
    final request = ++_quoteRequest;
    if (mounted && quoteFailed) setState(() => quoteFailed = false);
    try {
      final distance = _distanceKm(
        _dNumber(merchant['latitude']) == 0
            ? null
            : _dNumber(merchant['latitude']),
        _dNumber(merchant['longitude']) == 0
            ? null
            : _dNumber(merchant['longitude']),
        _dNumber(address['latitude']) == 0
            ? null
            : _dNumber(address['latitude']),
        _dNumber(address['longitude']) == 0
            ? null
            : _dNumber(address['longitude']),
      );
      final value = await widget.service.marketplaceQuoteV2(
        merchantId: _merchantId,
        items: widget.items.map((e) => e.toRpc()).toList(),
        distanceKm: distance,
        tip: tip,
        priority: priority,
        couponCode: coupon.text.trim().isEmpty ? null : coupon.text.trim(),
        donation: donation,
      );
      // Otra cotización más nueva ya está en camino.
      if (!mounted || request != _quoteRequest) return;
      final hadQuote = quote != null;
      final previous = paymentMethod;
      setState(() {
        quote = value;
        quoteFailed = false;
        paymentMethod = marketPaymentMethodFor(value, previous);
      });
      if (hadQuote && previous.isNotEmpty && previous != paymentMethod) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'El local ya no acepta ${_paymentName(previous)}. '
              'Revisa tu método de pago.',
            ),
          ),
        );
      }
      // Aviso de cupón que no sirve (solo al tocar «Aplicar»).
      if (notifyCoupon && mounted && coupon.text.trim().isNotEmpty) {
        final info = value['coupon'];
        if (info is Map && info['valid'] != true) {
          final reason = info['reason']?.toString().trim() ?? '';
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(reason.isEmpty ? 'Cupón no válido.' : reason),
            ),
          );
        }
      }
    } catch (e) {
      if (mounted && request == _quoteRequest && quote == null) {
        setState(() => quoteFailed = true);
      }
      if (mounted && !silent) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(friendlyAppError(e))));
      }
    }
  }

  List<Widget> _paymentCards() => [
    for (final method in marketPaymentMethodsOf(quote)) ...[
      switch (method) {
        'cash' => _paymentCard(
          method,
          'Efectivo',
          'Paga al recibir',
          Icons.payments_rounded,
        ),
        // En Bolivia el servidor convierte la transferencia en QR automático
        // (VeriPagos; en Prueba, QR de prueba).
        'transfer' => _paymentCard(
          method,
          zone['country_code']?.toString().toUpperCase() == 'BO'
              ? 'QR'
              : realQrTest
              ? 'QR Veripagos'
              : 'Transferencia',
          zone['country_code']?.toString().toUpperCase() == 'BO'
              ? 'Pago automático con QR'
              : realQrTest
              ? 'Prueba real · 1 Bs'
              : 'Al local · Banco',
          Icons.qr_code_2_rounded,
        ),
        _ => _paymentCard(
          method,
          'Mercado Pago',
          'Paga directo al local',
          Icons.credit_card_rounded,
        ),
      },
      const SizedBox(width: 8),
    ],
  ];

  Widget _paymentCard(
    String value,
    String label,
    String subtitle,
    IconData icon,
  ) => _PaymentChoiceCard(
    value: value,
    label: label,
    subtitle: subtitle,
    icon: icon,
    selected: paymentMethod == value,
    onTap: () => setState(() => paymentMethod = value),
  );

  Widget _paymentMethods() {
    if (quote != null) {
      return ListView(
        scrollDirection: Axis.horizontal,
        children: [
          if (paymentMethod.isEmpty)
            Center(
              child: Text(
                'Este local no tiene métodos de pago activos ahora.',
                style: TextStyle(color: _dText(context)),
              ),
            ),
          ..._paymentCards(),
        ],
      );
    }
    if (quoteFailed) {
      return Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            'No pudimos cargar los métodos de pago',
            textAlign: TextAlign.center,
            style: TextStyle(color: _dText(context)),
          ),
          TextButton(onPressed: _requote, child: const Text('Reintentar')),
        ],
      );
    }
    return const ExpressSkeleton.inline(ExpressSkeletonKind.list, count: 1);
  }

  String _paymentName(String method) => switch (method) {
    'cash' => 'efectivo',
    'transfer' =>
      zone['country_code']?.toString().toUpperCase() == 'BO' || realQrTest
          ? 'pago con QR'
          : 'transferencia',
    _ => 'Mercado Pago',
  };

  Future<void> _pickCheckoutAddress() async {
    final zoneId = zone['id']?.toString();
    if (zoneId == null || zoneId.isEmpty) return;

    List<Map<String, dynamic>> rows;
    try {
      rows = await widget.service.marketplaceSavedAddressesV2(zoneId: zoneId);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(friendlyAppError(e))));
      return;
    }
    if (!mounted) return;

    final here = widget.home['current_place'] is Map
        ? Map<String, dynamic>.from(widget.home['current_place'] as Map)
        : null;
    final result = await showModalBottomSheet<Map<String, String?>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: _dSurface(context),
      builder: (sheetContext) => _AddressZoneSheet(
        service: widget.service,
        // El pedido ya es de esta ciudad: aquí no se cambia de zona.
        zones: const [],
        addresses: rows,
        currentPlace: here,
        currentPlaceZoneId: zoneId,
        currentZoneId: zoneId,
        currentAddressId: address['current'] == true
            ? kMarketCurrentPlace
            : address['id']?.toString(),
        initialLatitude: _dNumber(here?['latitude']) == 0
            ? null
            : _dNumber(here?['latitude']),
        initialLongitude: _dNumber(here?['longitude']) == 0
            ? null
            : _dNumber(here?['longitude']),
      ),
    );
    final choice = result?['address_id'];
    if (choice == null || !mounted) return;
    if (choice == kMarketCurrentPlace) {
      if (here == null) return;
      setState(() => selectedCheckoutAddress = here);
      widget.onAddress?.call(choice);
      await _requote();
      return;
    }

    try {
      final refreshed = await widget.service.marketplaceHomeV2(
        zoneId: zoneId,
        addressId: choice,
      );
      if (!mounted) return;
      final selected = refreshed['selected_address'];
      if (selected is Map) {
        setState(() {
          selectedCheckoutAddress = Map<String, dynamic>.from(selected);
        });
        widget.onAddress?.call(choice);
        await _requote();
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(friendlyAppError(e))));
    }
  }

  @override
  Widget build(BuildContext context) =>
      _DTheme(child: Builder(builder: _buildThemed));

  Widget _buildThemed(BuildContext context) {
    final currency =
        quote?['currency_code']?.toString() ??
        zone['currency_code']?.toString() ??
        'CLP';

    final storeLat = _dNumber(merchant['latitude']);
    final storeLng = _dNumber(merchant['longitude']);
    final userLat = _dNumber(address['latitude']);
    final userLng = _dNumber(address['longitude']);

    return Scaffold(
      backgroundColor: _dCanvas(context),
      appBar: AppBar(
        backgroundColor: _dSurface(context),
        surfaceTintColor: _dSurface(context),
        foregroundColor: _dText(context),
        title: Text(
          'Último paso',
          style: TextStyle(color: _dText(context), fontWeight: FontWeight.w900),
        ),
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(14, 8, 14, 12),
        child: ValueListenableBuilder<Map<String, bool>>(
          valueListenable: MarketMerchantLive.notifier,
          builder: (context, live, _) {
            final closed = marketMerchantIdClosed(
              _merchantId,
              live,
              openOverride: merchantDetail['open_override'],
            );
            final missing = widget.items.isEmpty
                ? null
                : marketMinimumMissing(
                    widget.items.fold<double>(0, (sum, i) => sum + i.total),
                    merchantDetail['minimum_order'],
                    currency,
                  );
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (closed) const MarketClosedNotice(),
                if (!closed && missing != null) _MinimumOrderNotice(missing),
                FilledButton(
                  onPressed: placing ||
                          closed ||
                          missing != null ||
                          paymentMethod.isEmpty
                      ? null
                      : _placeOrder,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(54),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  child: placing
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Text(
                          closed
                              ? kMarketClosedButton
                              : quote == null
                              ? 'Confirmar'
                              : (_willPayWithQr
                                        ? 'Pagar con QR · '
                                        : 'Confirmar · ') +
                                    _dMoney(quote?['total_amount'], currency),
                          style: const TextStyle(fontWeight: FontWeight.w900),
                        ),
                ),
              ],
            );
          },
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 18),
        children: [
          _CheckoutBlock(
            title: 'Entrega',
            icon: Icons.location_on_outlined,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _CheckoutMiniMap(
                  storeLatitude: storeLat == 0 ? null : storeLat,
                  storeLongitude: storeLng == 0 ? null : storeLng,
                  userLatitude: userLat == 0 ? null : userLat,
                  userLongitude: userLng == 0 ? null : userLng,
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    const Icon(
                      Icons.home_work_outlined,
                      size: 17,
                      color: _dBlue,
                    ),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            address.isEmpty
                                ? 'Selecciona una dirección'
                                : (address['label']?.toString() ??
                                      'Dirección seleccionada'),
                            style: TextStyle(
                              color: _dText(context),
                              fontWeight: FontWeight.w900,
                              fontSize: 12,
                            ),
                          ),
                          Text(
                            address['address']?.toString() ??
                                'Necesitamos una ubicación para calcular y mostrar la entrega.',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: _dMutedText(context),
                              fontSize: 10.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    TextButton(
                      onPressed: _pickCheckoutAddress,
                      child: Text(address.isEmpty ? 'Seleccionar' : 'Cambiar'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          _CheckoutBlock(
            title: 'Cómo entregar',
            icon: Icons.door_front_door_outlined,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _deliveryOptionChip('door', 'En puerta'),
                      const SizedBox(width: 6),
                      _deliveryOptionChip('call', 'Llamarme'),
                      const SizedBox(width: 6),
                      _deliveryOptionChip('concierge', 'Conserjería'),
                      const SizedBox(width: 6),
                      _deliveryOptionChip('leave_at_door', 'Dejar afuera'),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: deliveryInstructions,
                  maxLines: 1,
                  decoration: const InputDecoration(
                    isDense: true,
                    labelText: 'Indicaciones al repartidor',
                    prefixIcon: Icon(Icons.notes_rounded, size: 18),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          _CheckoutBlock(
            title: 'Nota para el local',
            icon: Icons.storefront_outlined,
            child: TextField(
              controller: merchantNote,
              maxLines: 1,
              decoration: const InputDecoration(
                isDense: true,
                hintText: 'Ej. no enviar cubiertos',
                prefixIcon: Icon(Icons.edit_note_rounded, size: 18),
              ),
            ),
          ),
          const SizedBox(height: 8),
          _CheckoutBlock(
            title: 'Propina',
            icon: Icons.volunteer_activism_outlined,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (var i = 0; i < _tipOptions(currency).length; i++) ...[
                    ChoiceChip(
                      visualDensity: VisualDensity.compact,
                      labelPadding: const EdgeInsets.symmetric(horizontal: 2),
                      label: Text(
                        _tipOptions(currency)[i] == 0
                            ? 'Sin propina'
                            : _dMoney(_tipOptions(currency)[i], currency),
                        style: const TextStyle(fontSize: 11),
                      ),
                      selected: tip == _tipOptions(currency)[i],
                      onSelected: (_) {
                        setState(() => tip = _tipOptions(currency)[i]);
                        _requote();
                      },
                    ),
                    if (i < _tipOptions(currency).length - 1)
                      const SizedBox(width: 6),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          // Apagada en la zona: no se muestra.
          if (quote?['priority_enabled'] == true) ...[
            _CheckoutBlock(
              title: 'Express Plus',
              icon: Icons.bolt_rounded,
              child: SwitchListTile.adaptive(
                dense: true,
                visualDensity: VisualDensity.compact,
                contentPadding: EdgeInsets.zero,
                value: priority,
                onChanged: (value) {
                  setState(() => priority = value);
                  _requote();
                },
                title: Text(
                  'Entrega prioritaria',
                  style: TextStyle(
                    color: _dText(context),
                    fontSize: 12,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                subtitle: Text(
                  quote?['plus_priority_included_applied'] == true
                      ? 'Incluida con tu beneficio.'
                      : 'Prioriza la asignación.',
                  style: TextStyle(color: _dMutedText(context), fontSize: 10),
                ),
              ),
            ),
            const SizedBox(height: 8),
          ],
          _CheckoutBlock(
            title: 'Cupón',
            icon: Icons.local_offer_outlined,
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: coupon,
                    textCapitalization: TextCapitalization.characters,
                    decoration: const InputDecoration(
                      isDense: true,
                      hintText: 'Código promocional',
                    ),
                  ),
                ),
                const SizedBox(width: 7),
                FilledButton.tonal(
                  style: FilledButton.styleFrom(
                    backgroundColor: _dBrandSoft(context),
                    foregroundColor: _dBrand(context),
                  ),
                  onPressed: () => _requote(notifyCoupon: true),
                  child: const Text('Aplicar'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          _CheckoutBlock(
            title: 'Método de pago',
            icon: Icons.payments_outlined,
            child: SizedBox(height: 96, child: _paymentMethods()),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _CheckoutCompactAction(
                  icon: Icons.receipt_long_outlined,
                  label: billingProfileId == null
                      ? 'Facturación'
                      : 'Facturación ✓',
                  onTap: _editBilling,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _CheckoutCompactAction(
                  icon: Icons.favorite_outline_rounded,
                  label: donation > 0
                      ? 'Donación ' + _dMoney(donation, currency)
                      : 'Donación',
                  onTap: () => _pickDonation(currency),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _CheckoutBlock(
            title: 'Resumen',
            icon: Icons.receipt_outlined,
            child: Column(
              children: [
                _summaryRow('Productos', quote?['subtotal'], currency),
                if (_dNumber(quote?['product_discount']) > 0)
                  _summaryRow(
                    'Descuentos',
                    -_dNumber(quote?['product_discount']),
                    currency,
                  ),
                _summaryRow('Envío', quote?['customer_delivery_fee'], currency),
                if (_dNumber(quote?['priority_fee']) > 0)
                  _summaryRow('Prioridad', quote?['priority_fee'], currency),
                if (_dNumber(quote?['tip_amount']) > 0)
                  _summaryRow('Propina', quote?['tip_amount'], currency),
                if (_dNumber(quote?['donation_amount']) > 0)
                  _summaryRow('Donación', quote?['donation_amount'], currency),
                const Divider(height: 12),
                _summaryRow(
                  'Total',
                  quote?['total_amount'],
                  currency,
                  bold: true,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _pickDonation(String currency) async {
    final selected = await showModalBottomSheet<double>(
      context: context,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final value in _donationOptions(currency))
                ChoiceChip(
                  label: Text(
                    value == 0 ? 'No ahora' : _dMoney(value, currency),
                  ),
                  selected: donation == value,
                  onSelected: (_) => Navigator.pop(context, value),
                ),
            ],
          ),
        ),
      ),
    );
    if (selected != null) {
      setState(() => donation = selected);
      _requote();
    }
  }

  List<double> _tipOptions(String currency) =>
      currency == 'CLP' ? const [0, 500, 1000, 2000] : const [0, 2, 5, 10];

  List<double> _donationOptions(String currency) =>
      currency == 'CLP' ? const [0, 500, 1000] : const [0, 1, 2];

  Widget _deliveryOptionChip(String value, String label) => ChoiceChip(
    visualDensity: VisualDensity.compact,
    labelPadding: const EdgeInsets.symmetric(horizontal: 2),
    label: Text(label, style: const TextStyle(fontSize: 10.5)),
    selected: deliveryOption == value,
    onSelected: (_) => setState(() => deliveryOption = value),
  );

  Widget _summaryRow(
    String label,
    Object? amount,
    String currency, {
    bool bold = false,
  }) {
    final value = _dNumber(amount);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                color: _dText(context),
                fontWeight: bold ? FontWeight.w900 : FontWeight.w600,
              ),
            ),
          ),
          Text(
            (value < 0 ? '- ' : '') + _dMoney(value.abs(), currency),
            style: TextStyle(
              color: bold ? _dBlue : _dText(context),
              fontWeight: bold ? FontWeight.w900 : FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _editBilling() async {
    final country = zone['country_code']?.toString();
    if (country == null || country.isEmpty) return;
    Map<String, dynamic>? current;
    try {
      current = await widget.service.marketplaceBillingProfile(country);
    } catch (_) {}
    if (!mounted) return;
    final name = TextEditingController(
      text: current?['legal_name']?.toString() ?? '',
    );
    final tax = TextEditingController(
      text: current?['tax_id']?.toString() ?? '',
    );
    final email = TextEditingController(
      text: current?['email']?.toString() ?? '',
    );
    final billing = TextEditingController(
      text: current?['billing_address']?.toString() ?? '',
    );
    final save = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Datos de facturación'),
        content: SizedBox(
          width: 500,
          child: SingleChildScrollView(
            child: Column(
              children: [
                TextField(
                  controller: name,
                  decoration: const InputDecoration(
                    labelText: 'Nombre / razón social',
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: tax,
                  decoration: const InputDecoration(labelText: 'RUT / NIT'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: email,
                  decoration: const InputDecoration(labelText: 'Correo'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: billing,
                  decoration: const InputDecoration(
                    labelText: 'Dirección de facturación',
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text('Guardar'),
          ),
        ],
      ),
    );
    if (save == true) {
      try {
        final result = await widget.service.marketplaceUpsertBillingProfile(
          countryCode: country,
          legalName: name.text.trim(),
          taxId: tax.text.trim(),
          email: email.text.trim(),
          billingAddress: billing.text.trim(),
        );
        if (mounted) {
          setState(() => billingProfileId = result['id']?.toString());
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text(friendlyAppError(e))));
        }
      }
    }
    name.dispose();
    tax.dispose();
    email.dispose();
    billing.dispose();
  }

  /// «Transferencia» se convierte en QR (Bolivia o prueba real): se paga antes de enviar.
  bool get _willPayWithQr =>
      paymentMethod == 'transfer' &&
      (zone['country_code']?.toString().toUpperCase() == 'BO' || realQrTest);

  Widget _qrPaymentPage(String orderId, {VoidCallback? onPaid}) =>
      MarketQrPaymentPage(
        service: widget.service,
        orderId: orderId,
        onPaid: onPaid,
        fromCheckout: true,
        trackingBuilder: (id) => _DeliveryOrderTrackingPage(
          service: widget.service,
          orderId: id,
          closeToRoot: true,
          categoryKey: marketOrderCategoryHint,
        ),
      );

  Future<void> _placeOrder() async {
    if (address['address'] == null && widget.home['selected_address'] == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Selecciona una dirección de entrega.')),
      );
      return;
    }
    setState(() => placing = true);
    try {
      if (await _resumePendingGlobalQrOrder()) return;
      final distance = _distanceKm(
        _dNumber(merchant['latitude']) == 0
            ? null
            : _dNumber(merchant['latitude']),
        _dNumber(merchant['longitude']) == 0
            ? null
            : _dNumber(merchant['longitude']),
        _dNumber(address['latitude']) == 0
            ? null
            : _dNumber(address['latitude']),
        _dNumber(address['longitude']) == 0
            ? null
            : _dNumber(address['longitude']),
      );
      final result = await widget.service.marketplaceCreateOrderV2(
        merchantId: _merchantId,
        items: widget.items.map((e) => e.toRpc()).toList(),
        paymentMethod: paymentMethod,
        dropoffAddress: address['address']?.toString() ?? 'Mi ubicación actual',
        dropoffLatitude: _dNumber(address['latitude']) == 0
            ? null
            : _dNumber(address['latitude']),
        dropoffLongitude: _dNumber(address['longitude']) == 0
            ? null
            : _dNumber(address['longitude']),
        savedAddressId: address['id']?.toString(),
        distanceKm: distance,
        tip: tip,
        priority: priority,
        couponCode: coupon.text.trim().isEmpty ? null : coupon.text.trim(),
        merchantNote: merchantNote.text.trim(),
        deliveryInstructions: deliveryInstructions.text.trim(),
        deliveryOption: deliveryOption,
        donation: donation,
        billingProfileId: billingProfileId,
      );
      final order = result['order'] is Map
          ? Map<String, dynamic>.from(result['order'] as Map)
          : <String, dynamic>{};

      final orderId = order['id']?.toString();
      final qrPending = marketOrderNeedsQrPayment(order);
      // Con QR el carrito se vacía solo cuando el pago se confirma.
      if (!qrPending) widget.onOrderPlaced();
      if (!mounted) return;
      if (orderId == null || orderId.isEmpty) {
        throw StateError('El pedido se creó sin identificador de seguimiento.');
      }
      if (qrPending) {
        // El QR se paga antes de entrar al seguimiento; «atrás» vuelve al checkout.
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) =>
                _qrPaymentPage(orderId, onPaid: widget.onOrderPlaced),
          ),
        );
        return;
      }
      if (order['payment_method'] == 'mercado_pago') {
        await Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (_) => _mpPaymentPage(
              widget.service,
              orderId,
              onDone: (ctx) => Navigator.of(ctx).pushReplacement(
                MaterialPageRoute(
                  builder: (_) => _DeliveryOrderTrackingPage(
                    service: widget.service,
                    orderId: orderId,
                    closeToRoot: true,
                    categoryKey: marketOrderCategoryHint,
                  ),
                ),
              ),
            ),
          ),
        );
        return;
      }
      await Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => _DeliveryOrderTrackingPage(
            service: widget.service,
            orderId: orderId,
            closeToRoot: true,
            categoryKey: marketOrderCategoryHint,
          ),
        ),
      );
    } catch (e) {
      try {
        if (await _resumePendingGlobalQrOrder()) return;
      } catch (_) {}
      // Si falló porque cambió el método de pago, se muestra lo que hay ahora.
      if (mounted) unawaited(_requote(silent: true));
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(friendlyAppError(e))));
      }
    } finally {
      if (mounted) setState(() => placing = false);
    }
  }

  Future<bool> _resumePendingGlobalQrOrder() async {
    final pending = await widget.service.marketplacePendingGlobalQrOrder();
    final orderId = pending?['id']?.toString();
    if (!mounted) return true;
    if (orderId == null || orderId.isEmpty) return false;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Tienes un pago con QR pendiente. Págalo o cancélalo para hacer otro pedido.',
        ),
      ),
    );
    await Navigator.push(
      context,
      MaterialPageRoute(
        // Reanudación: no se vacía el carrito (puede ser otro distinto del QR).
        builder: (_) => _qrPaymentPage(orderId),
      ),
    );
    return true;
  }
}

MarketMpPaymentPage _mpPaymentPage(
  ExpressService service,
  String orderId, {
  required void Function(BuildContext context) onDone,
}) => MarketMpPaymentPage(
  createPayment: () => service.marketplaceCreateOnlinePayment(orderId),
  verify: () => service.marketplaceVerifyOnlinePayment(orderId),
  readOrder: () => service.marketplaceOrderDetail(orderId),
  onDone: onDone,
);

/// El paso de pago suelto, para probarlo.
@visibleForTesting
Widget marketCheckoutPage({
  required ExpressService service,
  required List<DeliveryCartItem> items,
  required Map<String, dynamic> home,
}) => _DeliveryCheckoutV2Page(
  service: service,
  items: items,
  home: home,
  onOrderPlaced: () {},
);

/// Seguimiento de un pedido, para abrirlo desde «En curso» en el inicio.
Widget marketOrderTrackingPage({
  required ExpressService service,
  required String orderId,
  String? categoryKey,
}) =>
    _DeliveryOrderTrackingPage(
      service: service,
      orderId: orderId,
      categoryKey: categoryKey,
    );

class _DeliveryOrderTrackingPage extends StatefulWidget {
  final ExpressService service;
  final String orderId;
  final bool closeToRoot;
  final String? categoryKey;

  const _DeliveryOrderTrackingPage({
    required this.service,
    required this.orderId,
    this.closeToRoot = false,
    this.categoryKey,
  });

  @override
  State<_DeliveryOrderTrackingPage> createState() =>
      _DeliveryOrderTrackingPageState();
}

class _DeliveryOrderTrackingPageState
    extends State<_DeliveryOrderTrackingPage> {
  late Future<Map<String, dynamic>> future;
  Timer? timer;
  RealtimeChannel? _liveChannel;
  bool _reloading = false;
  bool _uploadingReceipt = false;
  bool _cancelling = false;
  bool _mapFullscreen = false;

  /// Alto real de la tarjeta: el mapa encuadra la ruta en lo que deja libre.
  final ValueNotifier<double> _panelHeight = ValueNotifier(0);

  // Ubicación en vivo del repartidor: igual que el taxi, se vuelve a leer su
  // perfil cada pocos segundos (sin recargar todo el pedido) y se mueve el marcador.
  Timer? _driverTimer;
  bool _driverPolling = false;
  String _driverId = '';
  bool _orderDone = false;
  Map<String, dynamic>? _driverLive;

  @override
  void initState() {
    super.initState();
    unawaited(
      saveTrackedMarketOrder(widget.orderId, categoryKey: widget.categoryKey),
    );
    future = _load();
    _driverTimer = Timer.periodic(
      const Duration(seconds: 4),
      (_) => unawaited(_pollDriver()),
    );
    _onResume = AppLifecycleListener(onResume: _checkOnResume);
    // Respaldo: el tiempo real avisa al instante; el timer solo cubre cortes.
    timer = Timer.periodic(const Duration(seconds: 20), (_) => _reload());
    _liveChannel = supabase
        .channel('market-order-${widget.orderId}')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'marketplace_order_live',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'order_id',
            value: widget.orderId,
          ),
          callback: (_) => _reload(),
        )
        .subscribe();
  }

  late final AppLifecycleListener _onResume;
  Timer? _resumeTimer;

  /// Al volver de Mercado Pago se verifica el pago enseguida, y otra vez a los
  /// pocos segundos por si aún se estaba registrando.
  void _checkOnResume() {
    _reload();
    _resumeTimer?.cancel();
    _resumeTimer = Timer(const Duration(seconds: 5), _reload);
  }

  @override
  void dispose() {
    timer?.cancel();
    _driverTimer?.cancel();
    _onResume.dispose();
    _resumeTimer?.cancel();
    _panelHeight.dispose();
    unawaited(clearTrackedMarketOrder(onlyIfOrderId: widget.orderId));
    final channel = _liveChannel;
    if (channel != null) unawaited(supabase.removeChannel(channel));
    super.dispose();
  }

  Future<void> _pollDriver() async {
    final id = _driverId;
    if (!mounted || _driverPolling || _orderDone || id.isEmpty) return;
    _driverPolling = true;
    try {
      final driver = await widget.service.driverProfileById(id);
      if (!mounted || id != _driverId || driver == null) return;
      setState(() => _driverLive = driver);
    } catch (_) {
      // Sin señal: se conserva la última posición hasta el siguiente intento.
    } finally {
      _driverPolling = false;
    }
  }

  Future<void> _cancelOrder(Map<String, dynamic> order) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('¿Cancelar pedido?'),
        content: const Text('El local todavía no lo aceptó.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Volver'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Cancelar pedido'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _cancelling = true);
    try {
      if (order['payment_method'] == 'mercado_pago') {
        // Si ya pagó y aún no se registró, se registra antes de cancelar.
        try {
          await widget.service.marketplaceVerifyOnlinePayment(widget.orderId);
        } catch (_) {}
      }
      await widget.service.marketplaceCustomerCancelOrder(widget.orderId);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(friendlyAppError(e))));
      }
    } finally {
      if (mounted) setState(() => _cancelling = false);
    }
    _reload();
  }

  /// Elige la foto del comprobante, la sube y la envía como 'receipt'.
  Future<void> _uploadReceipt() async {
    if (_uploadingReceipt) return;
    setState(() => _uploadingReceipt = true);
    try {
      final path = await marketplacePickAndUploadChatImage(widget.orderId);
      if (path != null) {
        await widget.service.marketplaceSendOrderMessage(
          orderId: widget.orderId,
          attachmentUrl: path,
          messageType: 'receipt',
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(friendlyAppError(e))));
      }
    } finally {
      if (mounted) setState(() => _uploadingReceipt = false);
    }
    _reload();
  }

  Widget _transferCard(
    BuildContext context,
    Map<String, dynamic> order,
    Map<String, dynamic> merchant,
    List<Map<String, dynamic>> messages,
    String currency,
  ) {
    final status = order['status']?.toString() ?? '';
    final payStatus = order['payment_status']?.toString() ?? '';
    final merchantName =
        merchant['name']?.toString() ??
        order['merchant_name']?.toString() ??
        'El restaurante';
    final total = _dMoney(order['total_amount'], currency);
    String? bankBody;
    for (final m in messages) {
      if (m['message_type'] == 'bank_details' &&
          (m['body']?.toString() ?? '').trim().isNotEmpty) {
        bankBody = m['body'].toString();
      }
    }
    Widget notice(String text, Color bg, Color fg) => Container(
      width: double.infinity,
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        text,
        style: TextStyle(color: fg, fontWeight: FontWeight.w800, fontSize: 13),
      ),
    );
    Widget totalRow() => Row(
      children: [
        Expanded(
          child: Text(
            'Total a transferir',
            style: TextStyle(
              color: _dMutedText(context),
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        Text(
          total,
          style: TextStyle(
            color: _dText(context),
            fontWeight: FontWeight.w900,
            fontSize: 18,
          ),
        ),
      ],
    );
    final children = <Widget>[];
    if (status == 'awaiting_merchant') {
      children.addAll([
        notice(
          'Todavía no transfieras',
          PassengerPalette.blueLight,
          PassengerPalette.blueDark,
        ),
        const SizedBox(height: 8),
        Text(
          '$merchantName revisa tu pedido y te enviará su cuenta aquí mismo.',
          style: TextStyle(color: _dText(context), height: 1.3),
        ),
        const SizedBox(height: 8),
        totalRow(),
      ]);
    } else if (status == 'awaiting_transfer') {
      children.addAll([
        Text(
          'Transfiere y sube tu comprobante',
          style: TextStyle(
            color: _dText(context),
            fontWeight: FontWeight.w900,
            fontSize: 16,
          ),
        ),
        const SizedBox(height: 8),
        if (payStatus == 'rejected') ...[
          notice(
            'Tu comprobante no fue aprobado. Revisa el monto y sube otro comprobante.',
            PassengerPalette.redLight,
            PassengerPalette.red,
          ),
          const SizedBox(height: 8),
        ],
        if (bankBody != null)
          MarketplaceBankDetailsCard(body: bankBody)
        else
          Text(
            'El restaurante te enviará sus datos aquí.',
            style: TextStyle(color: _dMutedText(context)),
          ),
        const SizedBox(height: 8),
        totalRow(),
        const SizedBox(height: 10),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: _uploadingReceipt ? null : _uploadReceipt,
            icon: _uploadingReceipt
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.photo_camera_rounded),
            label: Text(
              _uploadingReceipt
                  ? 'Subiendo comprobante...'
                  : 'Subir foto del comprobante',
            ),
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
          ),
        ),
      ]);
    } else if (status == 'payment_review') {
      final receipt = order['transfer_receipt_url']?.toString() ?? '';
      children.addAll([
        Text(
          'Verificando tu pago',
          style: TextStyle(
            color: _dText(context),
            fontWeight: FontWeight.w900,
            fontSize: 16,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          'El restaurante revisa tu comprobante',
          style: TextStyle(color: _dMutedText(context)),
        ),
        if (receipt.isNotEmpty) ...[
          const SizedBox(height: 10),
          Center(
            child: MarketplaceChatAttachment(
              objectPath: receipt,
              zoomable: true,
            ),
          ),
        ],
        const SizedBox(height: 8),
        Text(
          'Enviado ✓ · Te avisamos cuando lo aprueben.',
          style: TextStyle(color: _dText(context), fontWeight: FontWeight.w800),
        ),
        // Sin botón «Cambiar comprobante»: el servidor solo admite comprobantes
        // en estado awaiting_transfer.
      ]);
    } else {
      return const SizedBox.shrink();
    }
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _dSurface(context),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _dBorderColor(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: children,
      ),
    );
  }

  Future<Map<String, dynamic>> _load() async {
    var detail = await widget.service.marketplaceOrderDetail(widget.orderId);
    var result = Map<String, dynamic>.from(detail);
    var order = result['order'] is Map
        ? Map<String, dynamic>.from(result['order'] as Map)
        : <String, dynamic>{};
    if (order['payment_method'] == 'global_qr' &&
        order['payment_status'] == 'qr_pending' &&
        !marketOrderNeedsQrPayment(order)) {
      try {
        final hasQr =
            (order['online_checkout_url']?.toString() ?? '').isNotEmpty;
        await widget.service.marketplaceGlobalQrAction(
          orderId: widget.orderId,
          action: hasQr ? 'verify' : 'create',
        );
        detail = await widget.service.marketplaceOrderDetail(widget.orderId);
        result = Map<String, dynamic>.from(detail);
        order = result['order'] is Map
            ? Map<String, dynamic>.from(result['order'] as Map)
            : <String, dynamic>{};
      } catch (_) {
        // Keep the order visible with its cancel option even if VeriPagos is
        // temporarily unavailable; the next refresh retries safely.
      }
    }
    if (order['payment_method'] == 'mercado_pago' &&
        order['payment_status'] != 'paid') {
      // Respaldo del webhook: consulta el pago con el token del local.
      try {
        final r = await widget.service.marketplaceVerifyOnlinePayment(
          widget.orderId,
        );
        if (r['approved'] == true) {
          detail = await widget.service.marketplaceOrderDetail(widget.orderId);
          result = Map<String, dynamic>.from(detail);
          order = result['order'] is Map
              ? Map<String, dynamic>.from(result['order'] as Map)
              : <String, dynamic>{};
        }
      } catch (_) {}
    }
    final driverId = order['assigned_driver_id']?.toString();
    if (driverId != null && driverId.isNotEmpty) {
      if (driverId != _driverId) _driverLive = null;
      _driverId = driverId;
      try {
        final driver = await widget.service.driverProfileById(driverId);
        if (driver != null) {
          result['driver_live'] = driver;
          _driverLive = driver;
        }
      } catch (_) {}
    } else {
      _driverId = '';
      _driverLive = null;
    }
    if (order['status'] == 'cancelled' &&
        order['cancelled_by'] == 'merchant' &&
        order['payment_status'] == 'paid') {
      try {
        final refund = await widget.service.marketplaceOrderRefundView(
          widget.orderId,
        );
        result['refund_status'] = refund['status'];
      } catch (_) {} // Sin respuesta queda el texto de siempre.
    }
    _orderDone = marketOrderStatusIsDone(order['status']?.toString());
    if (marketOrderStatusIsDone(order['status']?.toString())) {
      unawaited(clearTrackedMarketOrder(onlyIfOrderId: widget.orderId));
    }
    return _lastLoaded = result;
  }

  Map<String, dynamic>? _lastLoaded;

  bool _qrRedirected = false;

  void _redirectToQrPayment() {
    if (_qrRedirected) return;
    _qrRedirected = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => MarketQrPaymentPage(
            service: widget.service,
            orderId: widget.orderId,
            trackingBuilder: (id) => _DeliveryOrderTrackingPage(
              service: widget.service,
              orderId: id,
              closeToRoot: true,
              categoryKey: widget.categoryKey,
            ),
          ),
        ),
      );
    });
  }

  void _reload() {
    if (!mounted || _reloading) return;
    _reloading = true;
    final next = _load();
    setState(() {
      future = next;
    });
    unawaited(
      next.then<void>((_) {}, onError: (_) {}).whenComplete(() {
        _reloading = false;
      }),
    );
  }

  /// Pedido de Mercado Pago que todavía no se paga (igual que «En curso»).
  bool _mpUnpaid(String status, Map<String, dynamic> order) =>
      status == 'pending' &&
      order['payment_method'] == 'mercado_pago' &&
      const {'pending', 'rejected', 'expired'}
          .contains(order['payment_status']);

  /// Título por etapa (mismo estilo que taxi y envíos).
  String _stageText(String status) {
    switch (status) {
      case 'preparing':
        return 'El local está preparando tu pedido';
      case 'ready':
      case 'searching_driver':
        return 'Buscando repartidor…';
      case 'driver_assigned':
        return 'Repartidor camino al local';
      case 'picked_up':
      case 'delivering':
        return 'Pedido en camino';
      case 'delivered':
        return 'Pedido entregado';
      case 'cancelled':
        return 'Pedido cancelado';
      default:
        return 'Esperando al local';
    }
  }

  String _waitingSubtitle(String status, Map<String, dynamic> order) {
    if (_mpUnpaid(status, order)) return 'Esperando tu pago con Mercado Pago';
    switch (status) {
      case 'awaiting_payment':
        return 'Esperando tu pago con QR Global';
      case 'awaiting_merchant':
        return order['payment_method'] == 'transfer'
            ? 'Esperando datos bancarios'
            : 'Esperando que el local acepte';
      case 'awaiting_transfer':
        return 'Sube tu comprobante';
      case 'payment_review':
        return 'Verificando tu pago';
      case 'confirmed':
        return 'El local confirmó tu pedido';
      case 'preparing':
        return 'Te avisaremos cuando salga';
      case 'ready':
      case 'searching_driver':
        return 'Buscando un repartidor cerca del local';
      case 'driver_assigned':
      case 'picked_up':
      case 'delivering':
        // Con repartidor asignado la maqueta no muestra texto.
        return '';
      case 'cancelled':
        return 'El pedido fue cancelado';
      case 'delivered':
        return 'Entrega completada';
      default:
        return 'Recibimos tu pedido';
    }
  }

  /// Misma tarjeta del viaje de taxi del pasajero (`ExpressTripCard`); solo
  /// cambian los datos: aquí vienen del pedido del restaurante.
  ///
  /// [extraDetails] se añade al detalle que sube y baja con la tarjeta, y
  /// [scrollController] es el del panel que la contiene (ver ExpressTripCard).
  Widget _trackingActiveCard(
    Map<String, dynamic> order,
    Map<String, dynamic> merchant,
    Map<String, dynamic> driver,
    String status, {
    List<Widget> extraDetails = const [],
    ScrollController? scrollController,
  }) {
    final hasDriver = driver.isNotEmpty;
    final stage = _mpUnpaid(status, order)
        ? 'Falta pagar tu pedido'
        : _stageText(status);
    final merchantName =
        (merchant['name'] ?? order['merchant_name'] ?? 'El local')
            .toString()
            .trim();
    final driverName =
        (driver['full_name'] ?? driver['display_name'] ?? driver['name'] ?? '')
            .toString()
            .trim();
    final courierId = (order['assigned_driver_id'] ?? driver['id'] ?? '')
        .toString()
        .trim();
    final deliveryId = (order['delivery_request_id'] ?? '').toString().trim();
    final codeStage =
        status == 'driver_assigned' ||
        status == 'picked_up' ||
        status == 'delivering';
    final showDriver =
        hasDriver && status != 'delivered' && status != 'cancelled';
    final vehicle = (driver['vehicle_summary'] ?? '').toString().trim();
    final plate = (driver['plate'] ?? driver['vehicle_plate'] ?? '')
        .toString()
        .trim();
    final vehicleLine = vehicle.isEmpty
        ? 'Ubicación en tiempo real'
        : vehicle + (plate.isEmpty ? '' : ' · ' + plate);
    final rating = (driver['rating'] ?? '').toString().trim();
    final completed = (driver['completed_trips'] as num?)?.toInt() ?? 0;
    final payNote = order['payment_method'] == 'transfer'
        ? ' · ' +
              deliveryPaymentStatusLabel(
                order['payment_status']?.toString() ?? '',
              )
        : '';
    final subtitle = showDriver ? vehicleLine : merchantName + payNote;
    final soft = ExpressTripColors.soft(context);
    final leading = showDriver
        ? ExpressDriverPortrait(
            driverId: driver['id']?.toString(),
            approvedPath: driver['profile_photo_path']?.toString(),
            fallbackUrl: driver['avatar_url']?.toString(),
          )
        : CircleAvatar(
            radius: 25,
            backgroundColor: _dBlue.withValues(alpha: .12),
            child: Icon(
              status == 'delivered'
                  ? Icons.check_rounded
                  : status == 'cancelled'
                  ? Icons.close_rounded
                  : Icons.storefront_rounded,
              color: _dBlue,
            ),
          );
    return ExpressTripCard(
      scrollController: scrollController,
      leading: leading,
      title: stage,
      subtitle: subtitle,
      actions: [
        if (showDriver && deliveryId.isNotEmpty)
          ExpressTripQuickAction(
            icon: Icons.chat_bubble_outline_rounded,
            label: 'Chat',
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => ServiceChatPage(
                  service: widget.service,
                  title: 'Chat del pedido',
                  deliveryId: deliveryId,
                ),
              ),
            ),
          ),
        // Misma llamada del taxi (internet con plan B de llamada normal).
        // Solo cuando ya lleva el pedido; antes, chat.
        if (showDriver &&
            deliveryId.isNotEmpty &&
            courierId.isNotEmpty &&
            customerCanCallCourier(status))
          ExpressTripQuickAction(
            icon: Icons.phone_outlined,
            label: 'Llamar',
            onTap: () => openDeliveryContact(
              context: context,
              service: widget.service,
              deliveryId: deliveryId,
              customerId: (order['customer_id'] ?? widget.service.userId)
                  .toString(),
              courierId: courierId,
            ),
          ),
        if (status != 'delivered' && status != 'cancelled')
          ExpressTripQuickAction(
            icon: Icons.storefront_outlined,
            label: 'Chat local',
            onTap: () => showOrderChat(
              context,
              service: widget.service,
              orderId: widget.orderId,
              title: 'Chat con $merchantName',
              asCustomer: true,
            ),
          ),
        if (codeStage)
          ExpressTripQuickAction(
            icon: Icons.pin_outlined,
            label: 'Código',
            accent: _dBlue,
            onTap: _showDeliveryCode,
          ),
      ],
      belowActions: Padding(
        padding: const EdgeInsets.only(top: 12),
        child: _orderStagesStrip(context, status),
      ),
      expandable: status != 'delivered' && status != 'cancelled',
      details: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 12),
          if (_waitingSubtitle(status, order).isNotEmpty)
            Text(
              _waitingSubtitle(status, order),
              style: TextStyle(
                color: ExpressTripColors.muted(context),
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          if (showDriver) ...[
            const SizedBox(height: 13),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: soft,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: ExpressTripColors.border(context)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    driverName.isNotEmpty ? driverName : 'Tu repartidor',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: ExpressTripColors.text(context),
                      fontSize: 16,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '★ ${rating.isEmpty ? '5.0' : rating}' +
                        (completed > 0 ? ' · $completed entregas' : '') +
                        ' · ' +
                        vehicleLine,
                    style: TextStyle(
                      color: ExpressTripColors.muted(context),
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (extraDetails.isNotEmpty)
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: extraDetails,
            ),
        ],
      ),
    );
  }

  // Etapas del pedido dentro de la tarjeta (colores de la tarjeta del taxi).
  Widget _orderStagesStrip(BuildContext context, String status) {
    const stages = [
      'Pedido',
      'Preparando',
      'Repartidor',
      'En camino',
      'Entregado',
    ];
    final current = switch (status) {
      'confirmed' || 'preparing' => 1,
      'ready' || 'searching_driver' || 'driver_assigned' => 2,
      'picked_up' || 'delivering' => 3,
      'delivered' => 4,
      'cancelled' => -1,
      _ => 0,
    };
    final on = _dBlue;
    final off = ExpressTripColors.border(context);
    final muted = ExpressTripColors.muted(context);
    if (current < 0) {
      return Align(
        alignment: Alignment.centerLeft,
        child: Text(
          'Pedido cancelado',
          style: TextStyle(
            color: ExpressTripColors.text(context),
            fontWeight: FontWeight.w800,
          ),
        ),
      );
    }
    return Row(
      children: [
        for (var i = 0; i < stages.length; i++)
          Expanded(
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Container(
                        height: 3,
                        color: i == 0
                            ? Colors.transparent
                            : (i <= current ? on : off),
                      ),
                    ),
                    Container(
                      width: 20,
                      height: 20,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: i <= current ? on : off,
                      ),
                      child: i < current
                          ? const Icon(
                              Icons.check_rounded,
                              size: 14,
                              color: Colors.white,
                            )
                          : i == current
                          ? const Icon(
                              Icons.circle,
                              size: 9,
                              color: Colors.white,
                            )
                          : null,
                    ),
                    Expanded(
                      child: Container(
                        height: 3,
                        color: i == stages.length - 1
                            ? Colors.transparent
                            : (i < current ? on : off),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                  stages[i],
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  style: TextStyle(
                    color: i <= current
                        ? ExpressTripColors.text(context)
                        : muted,
                    fontSize: 11,
                    fontWeight: i == current
                        ? FontWeight.w900
                        : FontWeight.w600,
                  ),
                ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Future<void> _showDeliveryCode() async {
    try {
      final result = await widget.service.marketplaceIssueOrderCode(
        orderId: widget.orderId,
        kind: 'delivery',
      );
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Código de entrega'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Entrégalo únicamente al repartidor cuando recibas el pedido.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 14),
              Text(
                result['code']?.toString() ?? '—',
                style: const TextStyle(
                  fontSize: 34,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 6,
                ),
              ),
            ],
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Listo'),
            ),
          ],
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(friendlyAppError(e))));
    }
  }

  @override
  Widget build(BuildContext context) =>
      _DTheme(child: Builder(builder: _buildThemed));

  Widget _buildThemed(BuildContext context) {
    return PopScope(
      canPop: !widget.closeToRoot,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop || !widget.closeToRoot) return;
        Navigator.of(context).popUntil((route) => route.isFirst);
      },
      child: Scaffold(
        backgroundColor: _dCanvas(context),
        appBar: AppBar(
          backgroundColor: _dSurface(context),
          surfaceTintColor: _dSurface(context),
          foregroundColor: _dText(context),
          titleSpacing: 0,
          title: const FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              'Seguimiento del pedido',
              style: TextStyle(fontWeight: FontWeight.w900, fontSize: 18),
            ),
          ),
          actions: [
            IconButton(
              tooltip: 'Actualizar',
              onPressed: _reload,
              icon: const Icon(Icons.refresh_rounded),
            ),
          ],
        ),
        body: FutureBuilder<Map<String, dynamic>>(
          future: future,
          builder: (context, snapshot) {
            // Si una recarga falla, se queda lo último que se vio.
            final loaded = snapshot.data ?? _lastLoaded;
            if (loaded == null) {
              if (snapshot.hasError &&
                  snapshot.connectionState != ConnectionState.waiting) {
                return _DeliveryError(
                  error: snapshot.error.toString(),
                  onRetry: _reload,
                  skeleton: ExpressSkeletonKind.detail,
                );
              }
              return const ExpressSkeleton(ExpressSkeletonKind.detail);
            }

            final data = loaded;
            final order = data['order'] is Map
                ? Map<String, dynamic>.from(data['order'] as Map)
                : <String, dynamic>{};
            final merchant = data['merchant'] is Map
                ? Map<String, dynamic>.from(data['merchant'] as Map)
                : <String, dynamic>{};
            // La lectura en vivo (cada 4 s) manda sobre la de la última carga.
            final liveDriver = _driverLive ?? data['driver_live'];
            final driver = liveDriver is Map
                ? Map<String, dynamic>.from(liveDriver)
                : <String, dynamic>{};
            // Pedido QR sin pagar: aún no es un seguimiento, va a la pantalla de pago.
            if (marketOrderNeedsQrPayment(order)) {
              _redirectToQrPayment();
              return const ExpressSkeleton(ExpressSkeletonKind.qr);
            }
            final items = _dRows(data['items']);
            final status = order['status']?.toString() ?? 'pending';
            final currency = order['currency_code']?.toString() ?? 'CLP';
            final done = status == 'delivered' || status == 'cancelled';

            // Pagos que piden algo al cliente: siempre a la vista.
            final paymentActions = <Widget>[
              if (order['payment_method'] == 'transfer')
                _transferCard(
                  context,
                  order,
                  merchant,
                  _dRows(data['messages']),
                  currency,
                ),
              if (order['payment_method'] == 'mercado_pago' &&
                  order['payment_status'] != 'paid' &&
                  status != 'cancelled') ...[
                const SizedBox(height: 10),
                FilledButton.icon(
                  onPressed: () async {
                    await Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => _mpPaymentPage(
                          widget.service,
                          widget.orderId,
                          onDone: (ctx) => Navigator.of(ctx).pop(),
                        ),
                      ),
                    );
                    if (mounted) _reload();
                  },
                  icon: const Icon(Icons.credit_card_rounded),
                  label: const Text('Pagar con Mercado Pago'),
                ),
                const SizedBox(height: 6),
                Text(
                  '¿Ya pagaste? Se confirma solo en unos segundos.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: _dMutedText(context)),
                ),
              ],
              if (order['payment_method'] == 'global_qr') ...[
                const SizedBox(height: 10),
                _GlobalQrPaymentCard(
                  service: widget.service,
                  order: order,
                  onChanged: _reload,
                ),
              ],
            ];
            // Local, dirección, productos y pago.
            final orderInfo = <Widget>[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(13),
                decoration: BoxDecoration(
                  color: _dSurface(context),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: _dBorderColor(context)),
                ),
                child: Column(
                  children: [
                    Material(
                      type: MaterialType.transparency,
                      child: ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(
                          Icons.storefront_rounded,
                          color: _dBlue,
                        ),
                        title: Text(
                          merchant['name']?.toString() ??
                              order['merchant_name']?.toString() ??
                              'Express Delivery',
                          style: TextStyle(
                            color: _dText(context),
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        subtitle: Text(
                          merchant['address']?.toString() ?? 'Local del pedido',
                          style: TextStyle(
                            color: _dMutedText(context),
                            fontSize: 11,
                          ),
                        ),
                      ),
                    ),
                    const Divider(height: 1),
                    Material(
                      type: MaterialType.transparency,
                      child: ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(
                          Icons.location_on_rounded,
                          color: _dBlue,
                        ),
                        title: const Text(
                          'Dirección de entrega',
                          style: TextStyle(fontSize: 13),
                        ),
                        subtitle: Text(
                          order['dropoff_address']?.toString() ?? '—',
                          style: TextStyle(
                            color: _dMutedText(context),
                            fontSize: 11,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (items.isNotEmpty) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(13),
                  decoration: BoxDecoration(
                    color: _dSurface(context),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: _dBorderColor(context)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Tu pedido',
                        style: TextStyle(
                          color: _dText(context),
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 6),
                      for (final item in items)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            children: [
                              Text(
                                (item['quantity'] ?? 1).toString() + '×',
                                style: const TextStyle(
                                  color: _dBlue,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                              const SizedBox(width: 7),
                              Expanded(
                                child: Text(
                                  item['product_name']?.toString() ??
                                      'Producto',
                                  style: TextStyle(
                                    color: _dText(context),
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              Text(
                                _dMoney(item['line_total'], currency),
                                style: TextStyle(
                                  color: _dText(context),
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(13),
                decoration: BoxDecoration(
                  color: _dSurface(context),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: _dBorderColor(context)),
                ),
                child: Column(
                  children: [
                    _trackingInfoRow(
                      context,
                      'Pago',
                      _deliveryPaymentMethodLabel(
                        order['payment_method']?.toString() ?? '',
                      ),
                    ),
                    _trackingInfoRow(
                      context,
                      'Estado de pago',
                      deliveryPaymentStatusLabel(
                        order['payment_status']?.toString() ?? '',
                      ),
                    ),
                    const Divider(height: 14),
                    _trackingInfoRow(
                      context,
                      'Total',
                      _dMoney(order['total_amount'], currency),
                      strong: true,
                    ),
                  ],
                ),
              ),
            ];
            if (done) {
              final sheetChildren = <Widget>[
                _trackingActiveCard(order, merchant, driver, status),
                if (status == 'delivered')
                  DeliveryPhotoCard.order(widget.orderId),
                if (status == 'cancelled' && order['cancelled_by'] == 'customer')
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(top: 10),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: _dSurface(context),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: _dBorderColor(context)),
                    ),
                    child: Text(
                      'Cancelaste el pedido',
                      style: TextStyle(
                        color: _dText(context),
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                if (status == 'cancelled' && order['cancelled_by'] == 'merchant')
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(top: 10),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: _dSurface(context),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: _dBorderColor(context)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'El local canceló tu pedido',
                          style: TextStyle(
                            color: _dText(context),
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Motivo: ${order['cancel_reason'] ?? 'Sin motivo'}',
                          style: TextStyle(color: _dText(context)),
                        ),
                        if (order['payment_status'] == 'paid' ||
                            order['payment_status'] == 'refunded')
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(
                              marketCancelRefundText(
                                paymentStatus: order['payment_status']?.toString(),
                                refundStatus: data['refund_status']?.toString(),
                                amount: _dMoney(order['total_amount'], currency),
                              ),
                              style: TextStyle(color: _dMutedText(context)),
                            ),
                          ),
                      ],
                    ),
                  ),
                // «Calificar pedido» vive en el pedido entregado, hasta calificarlo.
                if (marketOrderCanBeRated(order, reviewed: data['reviewed'])) ...[
                  const SizedBox(height: 10),
                  FilledButton.icon(
                    onPressed: () async {
                      await _showOrderReviewDialog(
                        context,
                        widget.service,
                        order,
                        items,
                        (value) {
                          if (!mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                value is String
                                    ? value
                                    : friendlyAppError(value),
                              ),
                            ),
                          );
                        },
                      );
                      // Al calificar, el botón desaparece.
                      _reload();
                    },
                    style: FilledButton.styleFrom(
                      backgroundColor: PassengerPalette.blue,
                      minimumSize: const Size.fromHeight(52),
                    ),
                    icon: const Icon(Icons.star_rounded),
                    label: const Text('Calificar pedido'),
                  ),
                ],
                ...paymentActions,
                ...orderInfo,
              ];
              return RefreshIndicator(
                onRefresh: () async {
                  final next = await _load();
                  if (mounted) {
                    setState(() {
                      future = Future.value(next);
                    });
                  }
                },
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 22),
                  children: sheetChildren,
                ),
              );
            }
            // Igual que el viaje de taxi: mapa a pantalla completa y, abajo,
            // la tarjeta en un panel fijo (Align), no en una hoja deslizable.
            // La tarjeta sube y baja con el dedo desde cualquier parte, también
            // desde las etapas, y la información del pedido va en su detalle.
            return LayoutBuilder(
              builder: (context, box) {
                return Stack(
                  children: [
                    Positioned.fill(
                      child: ValueListenableBuilder<double>(
                        valueListenable: _panelHeight,
                        builder: (context, panel, _) => _DeliveryOrderLiveMap(
                          merchant: merchant,
                          order: order,
                          driver: driver,
                          status: status,
                          bottomInset: _mapFullscreen
                              ? 0
                              : panel > 0
                                  ? panel
                                  : box.maxHeight * .46,
                          fullscreen: _mapFullscreen,
                          onToggleFullscreen: () =>
                              setState(() => _mapFullscreen = !_mapFullscreen),
                        ),
                      ),
                    ),
                    if (!_mapFullscreen)
                      ExpressTripPanel(
                        maxHeight: box.maxHeight * 0.92,
                        onHeight: (height) => _panelHeight.value = height,
                        color: _dCanvas(context),
                        builder: (context, scroll) => [
                          _trackingActiveCard(
                            order,
                            merchant,
                            driver,
                            status,
                            extraDetails: orderInfo,
                            scrollController: scroll,
                          ),
                          ...paymentActions,
                          if (marketOrderCustomerCanCancel(order)) ...[
                            const SizedBox(height: 10),
                            SizedBox(
                              width: double.infinity,
                              child: OutlinedButton(
                                onPressed: _cancelling
                                    ? null
                                    : () => _cancelOrder(order),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: PassengerPalette.red,
                                  side: const BorderSide(
                                    color: PassengerPalette.red,
                                  ),
                                  minimumSize: const Size.fromHeight(48),
                                  shape: const StadiumBorder(),
                                ),
                                child: const Text('Cancelar pedido'),
                              ),
                            ),
                          ],
                        ],
                      ),
                  ],
                );
              },
            );
          },
        ),
      ),
    );
  }

  Widget _trackingInfoRow(
    BuildContext context,
    String label,
    String value, {
    bool strong = false,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(color: _dMutedText(context), fontSize: 11),
            ),
          ),
          Text(
            value,
            style: TextStyle(
              color: strong ? _dBrand(context) : _dText(context),
              fontWeight: strong ? FontWeight.w900 : FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _GlobalQrPaymentCard extends StatefulWidget {
  final ExpressService service;
  final Map<String, dynamic> order;
  final VoidCallback onChanged;

  const _GlobalQrPaymentCard({
    required this.service,
    required this.order,
    required this.onChanged,
  });

  @override
  State<_GlobalQrPaymentCard> createState() => _GlobalQrPaymentCardState();
}

class _GlobalQrPaymentCardState extends State<_GlobalQrPaymentCard> {
  Timer? _clock;
  bool _busy = false;
  String? _message;

  bool get _previewTest =>
      widget.order['channel']?.toString() == 'preview' &&
      widget.order['provider_data'] is Map &&
      (widget.order['provider_data'] as Map)['preview_test_qr'] == true;

  /// Prueba real: QR de Veripagos real por un monto fijo en Bs (no se simula).
  bool get _realTest =>
      widget.order['channel']?.toString() == 'preview' &&
      widget.order['provider_data'] is Map &&
      (widget.order['provider_data'] as Map)['preview_real_qr'] == true;

  @override
  void initState() {
    super.initState();
    _clock = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _clock?.cancel();
    super.dispose();
  }

  String _timeLeft() {
    final expiry = DateTime.tryParse(
      widget.order['payment_expires_at']?.toString() ?? '',
    )?.toUtc();
    if (expiry == null) return '—';
    final seconds = expiry.difference(DateTime.now().toUtc()).inSeconds;
    if (seconds <= 0) return '00:00';
    final minutes = seconds ~/ 60;
    final rest = seconds % 60;
    return '${minutes.toString().padLeft(2, '0')}:'
        '${rest.toString().padLeft(2, '0')}';
  }

  Widget _qrImage() {
    final raw = widget.order['online_checkout_url']?.toString() ?? '';
    if (_previewTest && raw.isNotEmpty) {
      return Container(
        color: Colors.white,
        padding: const EdgeInsets.all(8),
        child: QrImageView(
          data: raw,
          version: QrVersions.auto,
          size: 210,
          backgroundColor: Colors.white,
        ),
      );
    }
    final payload = raw.contains(',')
        ? raw.substring(raw.indexOf(',') + 1)
        : raw;
    if (payload.isEmpty) {
      return ExpressSkeleton.box(width: 210, height: 210);
    }
    try {
      return Container(
        color: Colors.white,
        padding: const EdgeInsets.all(8),
        child: Image.memory(
          base64Decode(payload.replaceAll(RegExp(r'\s'), '')),
          width: 210,
          height: 210,
          fit: BoxFit.contain,
          errorBuilder: (_, __, ___) => const SizedBox(
            width: 210,
            height: 210,
            child: Center(child: Text('No pudimos mostrar el QR.')),
          ),
        ),
      );
    } catch (_) {
      return const SizedBox(
        width: 210,
        height: 210,
        child: Center(child: Text('El QR recibido no es válido.')),
      );
    }
  }

  Future<void> _action(String action) async {
    if (_busy) return;
    if (action == 'cancel') {
      final cancel = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('¿Quitar este QR?'),
          content: Text(
            _previewTest
                ? 'Se quitará este QR de prueba y podrás crear otro pedido. '
                      'No se realizará ningún cobro.'
                : 'Se deshabilitará este QR para este pedido y se quitará del bloqueo '
                      'de Express para que puedas crear otro pedido o cambiar el monto. '
                      'VeriPagos no anula el código y podría seguir cobrable hasta que '
                      'venza. No pagues con el QR anterior.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Volver'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Deshabilitar QR'),
            ),
          ],
        ),
      );
      if (cancel != true || !mounted) return;
    }
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final result = await widget.service.marketplaceGlobalQrAction(
        orderId: widget.order['id'].toString(),
        action: action,
      );
      if (!mounted) return;
      final status = result['status']?.toString();
      setState(() {
        _message = status == 'paid'
            ? _previewTest
                  ? 'Pago de prueba confirmado. No se hizo ningún cobro.'
                  : 'Pago confirmado.'
            : status == 'disabled'
            ? _previewTest
                  ? 'QR de prueba quitado. No se hizo ningún cobro.'
                  : 'QR deshabilitado para este pedido. Ya puedes iniciar otro; '
                        'no uses el código anterior.'
            : status == 'expired'
            ? 'El QR venció. Puedes realizar otro pedido.'
            : action == 'verify'
            ? 'El pago todavía está pendiente.'
            : null;
      });
      widget.onChanged();
    } catch (_) {
      if (mounted) {
        setState(
          () =>
              _message = 'No se pudo actualizar el pago. Inténtalo nuevamente.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final paymentStatus = widget.order['payment_status']?.toString() ?? '';
    final pending = paymentStatus == 'qr_pending';
    final paid = paymentStatus == 'paid';
    final orderCancelled = widget.order['status']?.toString() == 'cancelled';
    final canVerifyOldQr =
        orderCancelled &&
        (widget.order['provider_reference']?.toString() ?? '').isNotEmpty;
    final currency = widget.order['currency_code']?.toString() ?? 'BOB';
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: _dSurface(context),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _dBorderColor(context)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Icon(
                paid ? Icons.verified_rounded : Icons.qr_code_2_rounded,
                color: paid ? PassengerPalette.green : _dBlue,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  paid
                      ? _previewTest
                            ? 'Pago de prueba confirmado'
                            : 'Pago confirmado'
                      : paymentStatus == 'disabled'
                      ? 'QR deshabilitado'
                      : _previewTest
                      ? 'QR de prueba'
                      : 'Paga con QR Global',
                  style: TextStyle(
                    color: _dText(context),
                    fontWeight: FontWeight.w900,
                    fontSize: 16,
                  ),
                ),
              ),
            ],
          ),
          if (pending) ...[
            const SizedBox(height: 12),
            _qrImage(),
            const SizedBox(height: 10),
            if (_realTest) ...[
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: PassengerPalette.gray,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Text(
                  'Prueba real: este QR cobra 1 Bs con Veripagos.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: PassengerPalette.ink,
                    fontWeight: FontWeight.w900,
                    fontSize: 13,
                  ),
                ),
              ),
              const SizedBox(height: 10),
            ],
            Text(
              '${_dMoney(widget.order['total_amount'], currency)} · vence en ${_timeLeft()}',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: _dText(context),
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              _previewTest
                  ? 'Este QR solo sirve para la prueba. No lo acepta ningún banco ni realiza un cobro.'
                  : 'Escanéalo desde tu banco. El pedido se confirma al verificarse el pago.',
              textAlign: TextAlign.center,
              style: TextStyle(color: _dMutedText(context), fontSize: 12),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _busy ? null : () => _action('cancel'),
                    child: const Text('Cancelar QR'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton.tonalIcon(
                    onPressed: _busy
                        ? null
                        : () => _action(_previewTest ? 'simulate' : 'verify'),
                    icon: _busy
                        ? const SizedBox.square(
                            dimension: 15,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Icon(
                            _previewTest
                                ? Icons.check_circle_outline_rounded
                                : Icons.refresh_rounded,
                          ),
                    label: Text(_previewTest ? 'Simular pago' : 'Verificar'),
                  ),
                ),
              ],
            ),
          ] else if (paid) ...[
            const SizedBox(height: 8),
            Text(
              orderCancelled
                  ? 'El QR anterior se pagó después de cancelar el pedido. '
                        'Contacta con soporte para resolverlo.'
                  : 'El local ya puede preparar tu pedido.',
              style: TextStyle(color: _dMutedText(context)),
            ),
          ] else ...[
            const SizedBox(height: 8),
            Text(
              paymentStatus == 'expired'
                  ? 'El QR venció. Puedes realizar otro pedido.'
                  : paymentStatus == 'disabled'
                  ? _previewTest
                        ? 'El QR de prueba se quitó y no hubo ningún cobro. Puedes iniciar otro pedido.'
                        : 'El QR quedó deshabilitado para este pedido y se quitó del '
                              'bloqueo de Express. El banco podría mantener el código '
                              'anterior activo hasta que venza. Puedes iniciar otro pedido.'
                  : 'El pedido se cerró en Express. Puedes iniciar otro pedido.',
              style: TextStyle(color: _dMutedText(context)),
            ),
            if (canVerifyOldQr) ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: _busy ? null : () => _action('verify'),
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Verificar pago del QR anterior'),
              ),
            ],
          ],
          if (_message != null) ...[
            const SizedBox(height: 8),
            Text(
              _message!,
              textAlign: TextAlign.center,
              style: TextStyle(color: _dMutedText(context)),
            ),
          ],
        ],
      ),
    );
  }
}

/// Ruta por calles (mismo proveedor que el viaje de taxi: `ExpressMapProvider.
/// drivingRoute`, el que envuelve `_expressRoadRoute` en video_style_home.dart).
/// Si falla o solo hay línea recta, devuelve vacío y el mapa no dibuja nada.
Future<List<LatLng>> _dRoadRoute(LatLng from, LatLng to) async {
  try {
    final route = await ExpressMapProvider.drivingRoute(from: from, to: to);
    return route.provider == 'direct' || route.points.length < 2
        ? const <LatLng>[]
        : route.points;
  } catch (_) {
    return const <LatLng>[];
  }
}

class _DeliveryOrderLiveMap extends StatefulWidget {
  final Map<String, dynamic> merchant;
  final Map<String, dynamic> order;
  final Map<String, dynamic> driver;
  final String status;

  /// Alto de la hoja inferior que tapa el mapa (para encuadrar la ruta).
  final double bottomInset;
  final bool fullscreen;
  final VoidCallback? onToggleFullscreen;

  const _DeliveryOrderLiveMap({
    required this.merchant,
    required this.order,
    required this.driver,
    required this.status,
    this.bottomInset = 0,
    this.fullscreen = false,
    this.onToggleFullscreen,
  });

  @override
  State<_DeliveryOrderLiveMap> createState() => _DeliveryOrderLiveMapState();
}

class _DeliveryOrderLiveMapState extends State<_DeliveryOrderLiveMap> {
  // El mapa se crea una sola vez: antes se recreaba con cada posición nueva del
  // conductor y las teselas volvían a cargarse desde cero (parpadeo en negro).
  final MapController _mapController = MapController();
  bool _userMoved = false;
  String? _fitKey;
  double? _fitInset;

  // Ruta por calles: se recalcula solo al cambiar de etapa o si el repartidor
  // se mueve más de ~80 m desde el último cálculo.
  late final RoadRoute _road = RoadRoute(
    load: _dRoadRoute,
    onChanged: () {
      if (mounted) setState(() {});
    },
  );
  String _stage = 'none';
  int _routeLength = 0;

  @override
  void dispose() {
    _road.dispose();
    _mapController.dispose();
    super.dispose();
  }

  LatLng? _point(Object? latRaw, Object? lngRaw) {
    final lat = _dNumber(latRaw);
    final lng = _dNumber(lngRaw);
    if (lat == 0 || lng == 0) return null;
    return LatLng(lat, lng);
  }

  void _fit(List<LatLng> points, {bool force = false}) {
    if (points.length < 2) return;
    // Al subir o bajar la tarjeta la ruta se vuelve a encuadrar siempre.
    if (force || _fitInset != widget.bottomInset) _userMoved = false;
    final key =
        '$_stage:${points.length}:$_routeLength:${widget.bottomInset.round()}';
    if (!force &&
        (_userMoved || (_fitKey == key && _fitInset == widget.bottomInset))) {
      return;
    }
    _fitKey = key;
    _fitInset = widget.bottomInset;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      try {
        final fit = driverRouteFit(
          points: points,
          viewport: context.size ?? Size.zero,
          safeArea: EdgeInsets.zero,
          cardHeight: math.max(0, widget.bottomInset - driverRequestCardMargin),
          topInset: 24,
          rightInset: 64,
        );
        if (fit != null) _mapController.fitCamera(fit);
      } catch (_) {}
    });
  }

  Widget _mapButton(IconData icon, String tooltip, VoidCallback? onTap) {
    return Material(
      color: Colors.white,
      elevation: 3,
      shape: const CircleBorder(),
      child: IconButton(
        tooltip: tooltip,
        onPressed: onTap,
        icon: Icon(icon, color: PassengerPalette.ink),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = _point(
      widget.merchant['latitude'],
      widget.merchant['longitude'],
    );
    final customer = _point(
      widget.order['dropoff_latitude'],
      widget.order['dropoff_longitude'],
    );
    final driverPoint = _point(
      widget.driver['latitude'],
      widget.driver['longitude'],
    );
    final available = <LatLng>[
      if (store != null) store,
      if (customer != null) customer,
      if (driverPoint != null) driverPoint,
    ];

    if (available.isEmpty) {
      return Container(
        alignment: Alignment.center,
        color: _dSurface(context),
        child: Text(
          'Esperando coordenadas para mostrar el seguimiento.',
          textAlign: TextAlign.center,
          style: TextStyle(color: _dMutedText(context)),
        ),
      );
    }

    // Objetivo de la ruta: repartidor → local antes de recoger; repartidor →
    // cliente después; sin repartidor, local → cliente.
    LatLng? routeFrom;
    LatLng? routeTo;
    String routeStage = 'none';
    if (driverPoint != null &&
        widget.status == 'driver_assigned' &&
        store != null) {
      routeFrom = driverPoint;
      routeTo = store;
      routeStage = 'to_store';
    } else if (driverPoint != null &&
        (widget.status == 'picked_up' || widget.status == 'delivering') &&
        customer != null) {
      routeFrom = driverPoint;
      routeTo = customer;
      routeStage = 'to_customer';
    } else if (store != null && customer != null) {
      routeFrom = store;
      routeTo = customer;
      routeStage = 'store_to_customer';
    }
    if (routeFrom != null && routeTo != null) {
      _road.request(routeStage, routeFrom, routeTo);
    } else {
      _road.cancel();
    }
    // Sin ruta por calles solo se ven los marcadores: nunca una recta.
    final route = _road.pointsFor(routeStage);
    _stage = routeStage;
    _routeLength = route.length;
    final fitPoints = route.length >= 2 ? route : available;
    _fit(fitPoints);

    final center = LatLng(
      available.map((p) => p.latitude).reduce((a, b) => a + b) /
          available.length,
      available.map((p) => p.longitude).reduce((a, b) => a + b) /
          available.length,
    );

    return Stack(
      children: [
        Positioned.fill(
          child: FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: center,
              initialZoom: 14,
              onPositionChanged: (camera, hasGesture) {
                if (hasGesture) _userMoved = true;
              },
            ),
            children: [
              const ExpressBaseTileLayer(),
              if (route.length >= 2)
                PolylineLayer(
                  polylines: [
                    Polyline(points: route, color: _dBlue, strokeWidth: 5),
                  ],
                ),
              MarkerLayer(
                markers: [
                  if (store != null)
                    Marker(
                      point: store,
                      width: 32,
                      height: 32,
                      child: _DeliveryMapBubble(
                        icon: Icons.storefront_rounded,
                        color: _dBlue,
                      ),
                    ),
                  if (customer != null)
                    Marker(
                      point: customer,
                      width: 32,
                      height: 32,
                      child: const _DeliveryMapBubble(
                        icon: Icons.home_rounded,
                        color: PassengerPalette.green,
                      ),
                    ),
                  if (driverPoint != null)
                    Marker(
                      point: driverPoint,
                      width: 36,
                      height: 36,
                      child: const _DeliveryMapBubble(
                        icon: Icons.two_wheeler_rounded,
                        color: PassengerPalette.orange,
                      ),
                    ),
                ],
              ),
              const ExpressMapAttribution(),
            ],
          ),
        ),
        Positioned(
          top: 12,
          right: 12,
          child: Column(
            children: [
              if (widget.onToggleFullscreen != null)
                _mapButton(
                  widget.fullscreen
                      ? Icons.fullscreen_exit_rounded
                      : Icons.fullscreen_rounded,
                  widget.fullscreen
                      ? 'Salir de pantalla completa'
                      : 'Mapa a pantalla completa',
                  widget.onToggleFullscreen,
                ),
              const SizedBox(height: 8),
              _mapButton(
                Icons.my_location_rounded,
                'Centrar ruta',
                () => _fit(fitPoints, force: true),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _DeliveryMapBubble extends StatelessWidget {
  final IconData icon;
  final Color color;

  const _DeliveryMapBubble({required this.icon, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 2),
        boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 7)],
      ),
      child: Icon(icon, color: Colors.white, size: 17),
    );
  }
}

class _DeliveryNotificationsPage extends StatefulWidget {
  final ExpressService service;
  final String? countryCode;

  const _DeliveryNotificationsPage({
    required this.service,
    required this.countryCode,
  });

  @override
  State<_DeliveryNotificationsPage> createState() =>
      _DeliveryNotificationsPageState();
}

class _DeliveryNotificationsPageState
    extends State<_DeliveryNotificationsPage> {
  int revision = 0;

  @override
  Widget build(BuildContext context) =>
      _DTheme(child: Builder(builder: _buildThemed));

  Widget _buildThemed(BuildContext context) {
    return Scaffold(
      backgroundColor: _dCanvas(context),
      appBar: AppBar(
        title: Text(
          'Notificaciones',
          style: TextStyle(fontWeight: FontWeight.w900),
        ),
      ),
      body: FutureBuilder<List<Map<String, dynamic>>>(
        key: ValueKey(revision),
        future: widget.service.marketplaceDeliveryNotifications(
          countryCode: widget.countryCode,
        ),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting &&
              !snapshot.hasData) {
            return const ExpressSkeleton(ExpressSkeletonKind.list);
          }
          if (snapshot.hasError) {
            return _DeliveryError(error: snapshot.error.toString());
          }
          final rows = snapshot.data ?? const <Map<String, dynamic>>[];
          if (rows.isEmpty) {
            return const _DeliveryEmpty(
              icon: Icons.notifications_none_rounded,
              title: 'Sin notificaciones',
              text: 'Tus pedidos, promociones y avisos aparecerán aquí.',
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: rows.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final row = rows[index];
              final unread = row['is_read'] != true;
              return Material(
                color: unread ? _dBrandSoft(context) : _dSurface(context),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                  side: BorderSide(color: _dBorderColor(context)),
                ),
                child: ListTile(
                  contentPadding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
                  leading: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: _dSurface(context),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      _notificationIcon(row['type']?.toString()),
                      color: _dBrand(context),
                      size: 20,
                    ),
                  ),
                  title: Text(
                    row['title']?.toString() ?? 'Express Delivery',
                    style: TextStyle(
                      color: _dText(context),
                      fontWeight: unread ? FontWeight.w900 : FontWeight.w700,
                    ),
                  ),
                  subtitle: Text(row['body']?.toString() ?? ''),
                  trailing: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (unread)
                        Container(
                          width: 9,
                          height: 9,
                          margin: const EdgeInsets.only(bottom: 4),
                          decoration: BoxDecoration(
                            color: _dBrand(context),
                            shape: BoxShape.circle,
                          ),
                        ),
                      Text(
                        _dDate(row['created_at']),
                        style: TextStyle(
                          color: _dMutedText(context),
                          fontSize: 9,
                        ),
                      ),
                    ],
                  ),
                  onTap: () async {
                    if (unread) {
                      await widget.service.marketplaceMarkNotificationRead(
                        row['id'].toString(),
                      );
                      if (mounted) setState(() => revision++);
                    }
                  },
                ),
              );
            },
          );
        },
      ),
    );
  }
}

/// «¿Dónde quieres recibir?»: ubicación actual, direcciones guardadas, agregar
/// una nueva y la ciudad. Tocar una dirección la elige y cierra la hoja. La
/// misma hoja sirve en la portada y en el pago (sin cambio de ciudad).
class _AddressZoneSheet extends StatefulWidget {
  final ExpressService service;
  final List<Map<String, dynamic>> zones;
  final List<Map<String, dynamic>> addresses;
  final Map<String, dynamic>? currentPlace;
  final String? currentPlaceZoneId;
  final String? currentZoneId;
  final String? currentAddressId;
  final double? initialLatitude;
  final double? initialLongitude;

  const _AddressZoneSheet({
    required this.service,
    required this.zones,
    required this.addresses,
    required this.currentZoneId,
    required this.currentAddressId,
    this.currentPlace,
    this.currentPlaceZoneId,
    this.initialLatitude,
    this.initialLongitude,
  });

  @override
  State<_AddressZoneSheet> createState() => _AddressZoneSheetState();
}

class _AddressZoneSheetState extends State<_AddressZoneSheet> {
  late String? selectedZoneId;
  String? selectedAddressId;
  late List<Map<String, dynamic>> addresses;

  @override
  void initState() {
    super.initState();
    selectedZoneId = widget.currentZoneId;
    selectedAddressId = widget.currentAddressId;
    addresses = [...widget.addresses];
  }

  void _done(String? addressId, [String? zone, String? city]) =>
      Navigator.pop(context, {
        'zone_id': zone ?? selectedZoneId,
        'address_id': addressId,
        'city': city,
      });

  /// En el pago el pedido ya es de una ciudad y no se puede cambiar.
  bool get _fixedCity => widget.zones.isEmpty;

  bool _outside(String? zone) =>
      zone != null &&
      zone.isNotEmpty &&
      selectedZoneId != null &&
      zone != selectedZoneId;

  static IconData _icon(String label) {
    final name = label.toLowerCase();
    if (name.contains('casa')) return Icons.home_rounded;
    if (name.contains('trabajo') || name.contains('oficina')) {
      return Icons.work_rounded;
    }
    return Icons.location_on_rounded;
  }

  Widget _row({
    required Key key,
    required IconData icon,
    required String title,
    String? subtitle,
    Widget? trailing,
    FontWeight weight = FontWeight.w700,
    VoidCallback? onTap,
  }) => ListTile(
    key: key,
    enabled: onTap != null,
    minTileHeight: 56,
    contentPadding: const EdgeInsets.symmetric(horizontal: 10),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    leading: Icon(
      icon,
      color: onTap == null ? _dMutedText(context) : _dBrand(context),
    ),
    title: Text(title, style: TextStyle(fontSize: 15, fontWeight: weight)),
    subtitle: subtitle == null || subtitle.isEmpty
        ? null
        : Text(subtitle, maxLines: 2, overflow: TextOverflow.ellipsis),
    trailing: trailing,
    onTap: onTap,
  );

  @override
  Widget build(BuildContext context) {
    final currentZone = widget.zones.firstWhere(
      (z) => z['id']?.toString() == selectedZoneId,
      orElse: () => <String, dynamic>{},
    );
    final here = widget.currentPlace;
    // Sin cobertura no se puede elegir; en otra ciudad sí, salvo en el pago.
    final hereBlocked =
        widget.currentPlaceZoneId == null ||
        (_fixedCity && _outside(widget.currentPlaceZoneId));
    final check = Icon(Icons.check_circle_rounded, color: _dBrand(context));

    return ListView(
      shrinkWrap: true,
      padding: EdgeInsets.fromLTRB(
        12,
        0,
        12,
        16 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
          child: Text(
            '¿Dónde quieres recibir?',
            style: TextStyle(
              color: _dText(context),
              fontSize: 17,
              fontWeight: FontWeight.w900,
            ),
          ),
        ),
        if (here != null)
          _row(
            key: const ValueKey('market-place-current'),
            icon: Icons.my_location_rounded,
            title: 'Ubicación actual',
            subtitle: hereBlocked
                ? 'Fuera de la zona de entrega'
                : here['address']?.toString(),
            trailing: selectedAddressId == kMarketCurrentPlace ? check : null,
            onTap: hereBlocked
                ? null
                : () => _done(kMarketCurrentPlace, widget.currentPlaceZoneId),
          ),
        for (final row in addresses)
          () {
            final zone = row['zone_id']?.toString();
            final outside = _outside(zone);
            final uncovered =
                (zone == null || zone.isEmpty) && row['latitude'] != null;
            // En la portada, una dirección de otra ciudad muestra sus locales.
            final blocked = uncovered || (outside && _fixedCity);
            final city = row['zone_city']?.toString();
            final label = row['label']?.toString() ?? 'Dirección';
            return _row(
              key: ValueKey('market-place-${row['id']}'),
              icon: _icon(label),
              title: label,
              subtitle: blocked
                  ? '${row['address'] ?? ''}\nFuera de la zona de entrega'
                  : outside
                  ? '${row['address'] ?? ''}\n'
                        'Verás los locales de ${city ?? 'esa ciudad'}'
                  : row['address']?.toString(),
              trailing: selectedAddressId == row['id']?.toString()
                  ? check
                  : null,
              onTap: blocked
                  ? null
                  : () => _done(
                      row['id']?.toString(),
                      outside ? zone : null,
                      city,
                    ),
            );
          }(),
        const Divider(),
        _row(
          key: const ValueKey('market-place-new'),
          icon: Icons.add_location_alt_rounded,
          title: 'Agregar nueva dirección',
          weight: FontWeight.w900,
          onTap: _addAddress,
        ),
        if (widget.zones.isNotEmpty) ...[
          const Divider(),
          _row(
            key: const ValueKey('market-place-zone'),
            icon: Icons.public_rounded,
            title: currentZone.isEmpty
                ? 'Elegir ciudad'
                : [currentZone['city'], currentZone['country']]
                      .where((v) => v != null && v.toString().isNotEmpty)
                      .join(', '),
            subtitle: 'Ciudad de entrega',
            trailing: Text(
              'Cambiar',
              style: TextStyle(
                color: _dBrand(context),
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
            ),
            onTap: _pickZone,
          ),
        ],
      ],
    );
  }

  Future<void> _pickZone() async {
    final value = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: widget.zones
              .map(
                (zone) => ListTile(
                  leading: Icon(Icons.location_city_rounded),
                  title: Text(zone['city']?.toString() ?? 'Zona'),
                  subtitle: Text(
                    (zone['country']?.toString() ?? '') +
                        ' · ' +
                        (zone['currency_code']?.toString() ?? ''),
                  ),
                  trailing: selectedZoneId == zone['id']?.toString()
                      ? Icon(Icons.check_rounded, color: _dBlue)
                      : null,
                  onTap: () => Navigator.pop(context, zone['id']?.toString()),
                ),
              )
              .toList(),
        ),
      ),
    );
    // Otra ciudad: se abre su portada; la dirección se elige allí.
    if (value != null && value != selectedZoneId && mounted) _done(null, value);
  }

  Future<void> _addAddress() async {
    final picked = await Navigator.push<PickedLocation>(
      context,
      MaterialPageRoute(
        builder: (_) => LocationPickerPage(
          title: 'Nueva dirección',
          initialLabel: 'Mi ubicación actual',
          initialLatitude: widget.initialLatitude,
          initialLongitude: widget.initialLongitude,
        ),
      ),
    );
    if (picked == null || !mounted) return;

    final label = TextEditingController(text: 'Casa');
    final instructions = TextEditingController();
    bool makeDefault = true;
    final save = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          title: Text('Guardar dirección'),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(
                children: [
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: CircleAvatar(
                      backgroundColor: _dSoftBlue(context),
                      child: Icon(Icons.location_on_rounded, color: _dBlue),
                    ),
                    title: Text(
                      picked.label,
                      style: TextStyle(fontWeight: FontWeight.w900),
                    ),
                  ),
                  TextField(
                    controller: label,
                    decoration: const InputDecoration(
                      labelText: 'Etiqueta',
                      hintText: 'Casa, Trabajo…',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: instructions,
                    decoration: const InputDecoration(
                      labelText: 'Indicaciones de entrega',
                      hintText: 'Ej. llamar al llegar',
                    ),
                  ),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    value: makeDefault,
                    onChanged: (value) => setLocal(() => makeDefault = value),
                    title: Text('Dirección predeterminada'),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text('Guardar'),
            ),
          ],
        ),
      ),
    );

    if (save == true) {
      try {
        final row = await widget.service.marketplaceAddSavedAddressV2(
          label: label.text.trim(),
          address: picked.label,
          latitude: picked.latitude,
          longitude: picked.longitude,
          zoneId: selectedZoneId,
          instructions: instructions.text.trim(),
          makeDefault: makeDefault,
        );
        if (!mounted) return;
        final zone = row['zone_id']?.toString();
        if (_fixedCity && _outside(zone)) {
          setState(() => addresses = [...addresses, row]);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Guardada. Está en otra ciudad: para este pedido elige una '
                'dirección en la ciudad del local.',
              ),
            ),
          );
          return;
        }
        _done(row['id']?.toString(), zone);
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text(friendlyAppError(e))));
        }
      }
    }
    label.dispose();
    instructions.dispose();
  }
}

/// Portada del inicio: azul de marca con mensaje corto y botón.
class _DHeroBanner extends StatelessWidget {
  final String title;
  final String subtitle;
  final VoidCallback? onTap;

  const _DHeroBanner({
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      clipBehavior: Clip.antiAlias,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [PassengerPalette.blue, PassengerPalette.blueDark],
        ),
      ),
      child: Stack(
        children: [
          Positioned(
            right: -10,
            bottom: -16,
            child: Icon(
              Icons.delivery_dining_rounded,
              size: 118,
              color: Colors.white.withValues(alpha: .16),
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 24,
                  height: 1.1,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                subtitle,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: .88),
                  fontSize: 13,
                ),
              ),
              if (onTap != null) ...[
                const SizedBox(height: 14),
                FilledButton(
                  onPressed: onTap,
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: PassengerPalette.blue,
                    minimumSize: const Size(0, 40),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: const Text(
                    'Ver restaurantes',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

/// Tarjeta grande de servicio (Restaurantes, Mercados).
class _DServiceTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final List<Color> colors;
  final VoidCallback onTap;

  const _DServiceTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.colors,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: _dSurface(context),
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: _dBorderColor(context)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                height: 84,
                width: double.infinity,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: colors,
                  ),
                ),
                child: Icon(icon, color: Colors.white, size: 40),
              ),
              const SizedBox(height: 10),
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: _dText(context),
                  fontSize: 16,
                  fontWeight: FontWeight.w900,
                ),
              ),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: _dMutedText(context), fontSize: 12),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Categoría redonda del carrusel del inicio.
class _DCategoryCircle extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _DCategoryCircle({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: onTap,
      child: SizedBox(
        width: 78,
        child: Column(
          children: [
            Container(
              width: 62,
              height: 62,
              decoration: BoxDecoration(
                color: _dBrandSoft(context),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Icon(icon, color: _dBrand(context), size: 28),
            ),
            const SizedBox(height: 6),
            Text(
              label,
              maxLines: 2,
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: _dText(context),
                fontSize: 11.5,
                height: 1.1,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Franja azul de Express Plus con locales de envío gratis.
class _DPlusBanner extends StatelessWidget {
  final List<Map<String, dynamic>> merchants;
  final ValueChanged<Map<String, dynamic>> onMerchant;
  final VoidCallback onMore;

  const _DPlusBanner({
    required this.merchants,
    required this.onMerchant,
    required this.onMore,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 0, 16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [PassengerPalette.blueDark, PassengerPalette.blue],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: PassengerPalette.blueLight,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Text(
                          'Express Plus',
                          style: TextStyle(
                            color: PassengerPalette.blue,
                            fontSize: 11,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Envío gratis y descuentos solo para ti',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          height: 1.2,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                FilledButton(
                  onPressed: onMore,
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: PassengerPalette.blue,
                    minimumSize: const Size(0, 40),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: const Text(
                    'Conocer más',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 190,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.only(right: 16),
              itemCount: merchants.length,
              separatorBuilder: (_, __) => const SizedBox(width: 10),
              itemBuilder: (context, index) => _DMiniMerchantCard(
                merchant: merchants[index],
                onTap: () => onMerchant(merchants[index]),
                height: 190,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Tarjeta chica de local para carruseles horizontales.
class _DMiniMerchantCard extends StatelessWidget {
  final Map<String, dynamic> merchant;
  final VoidCallback onTap;
  final double height;

  const _DMiniMerchantCard({
    required this.merchant,
    required this.onTap,
    this.height = 206,
  });

  @override
  Widget build(BuildContext context) =>
      MarketClosedDim(merchant: merchant, child: _card(context));

  Widget _card(BuildContext context) {
    final currency = merchant['currency_code']?.toString() ?? 'CLP';
    final fee = _dNumber(merchant['delivery_fee']);
    return SizedBox(
      width: 210,
      height: height,
      child: Material(
        color: _dSurface(context),
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Stack(
                children: [
                  _MerchantCoverHero(merchant: merchant, height: 104),
                  if (merchant['has_deals'] == true)
                    Positioned(
                      left: 8,
                      top: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: _dAmberSoft(context),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          'PROMO',
                          style: TextStyle(
                            color: _dAmber(context),
                            fontSize: 11,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      merchant['name']?.toString() ?? 'Local',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: _dText(context),
                        fontSize: 14.5,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '★ ' +
                          (merchant['rating'] ?? '5.0').toString() +
                          ' · ' +
                          (merchant['eta_min_minutes'] ?? 15).toString() +
                          '-' +
                          (merchant['eta_max_minutes'] ?? 40).toString() +
                          ' min',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: _dMutedText(context),
                        fontSize: 12,
                      ),
                    ),
                    Text(
                      fee <= 0
                          ? 'Envío según zona'
                          : 'Envío ' + _dMoney(fee, currency),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: _dMutedText(context),
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DeliverySearchBar extends StatefulWidget {
  final String hint;
  final List<Map<String, dynamic>> merchants;
  final List<Map<String, dynamic>> products;
  final ValueChanged<Map<String, dynamic>> onMerchant;
  final ValueChanged<Map<String, dynamic>> onProduct;

  /// Gris y sin borde (portadas de Restaurante y Súper).
  final bool flat;

  const _DeliverySearchBar({
    this.flat = false,
    required this.hint,
    required this.merchants,
    required this.products,
    required this.onMerchant,
    required this.onProduct,
  });

  @override
  State<_DeliverySearchBar> createState() => _DeliverySearchBarState();
}

class _DeliverySearchBarState extends State<_DeliverySearchBar> {
  String query = '';

  @override
  Widget build(BuildContext context) {
    final normalized = query.trim().toLowerCase();
    final merchants = normalized.isEmpty
        ? const <Map<String, dynamic>>[]
        : widget.merchants
              .where((row) {
                return [
                      row['name'],
                      row['description'],
                      row['category_name'],
                      row['search_terms'],
                    ]
                    .whereType<Object>()
                    .map((e) => e.toString())
                    .join(' ')
                    .toLowerCase()
                    .contains(normalized);
              })
              .take(6)
              .toList();
    final products = normalized.isEmpty
        ? const <Map<String, dynamic>>[]
        : widget.products
              .where((row) {
                return [row['name'], row['merchant_name'], row['tags']]
                    .whereType<Object>()
                    .map((e) => e.toString())
                    .join(' ')
                    .toLowerCase()
                    .contains(normalized);
              })
              .take(8)
              .toList();

    return Column(
      children: [
        TextField(
          onChanged: (value) => setState(() => query = value),
          decoration: InputDecoration(
            hintText: widget.hint,
            prefixIcon: Icon(Icons.search_rounded, color: _dMutedText(context)),
            filled: true,
            fillColor: widget.flat
                ? PassengerPalette.soft(context)
                : _dSurface(context),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 14,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: widget.flat
                  ? BorderSide.none
                  : BorderSide(color: _dBorderColor(context)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(color: _dBrand(context), width: 1.6),
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: widget.flat
                  ? BorderSide.none
                  : BorderSide(color: _dBorderColor(context)),
            ),
          ),
        ),
        if (normalized.isNotEmpty)
          Container(
            margin: const EdgeInsets.only(top: 5),
            decoration: BoxDecoration(
              color: _dSurface(context),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: _dBorderColor(context)),
            ),
            child: Column(
              children: [
                ...merchants.map(
                  (row) => Material(
                    type: MaterialType.transparency,
                    child: ListTile(
                      dense: true,
                      leading: Icon(Icons.storefront_rounded),
                      title: Text(row['name']?.toString() ?? 'Local'),
                      subtitle: Text('Local'),
                      onTap: () => widget.onMerchant(row),
                    ),
                  ),
                ),
                ...products.map(
                  (row) => Material(
                    type: MaterialType.transparency,
                    child: ListTile(
                      dense: true,
                      leading: Icon(Icons.fastfood_rounded),
                      title: Text(row['name']?.toString() ?? 'Producto'),
                      subtitle: Text(
                        row['merchant_name']?.toString() ?? 'Producto',
                      ),
                      onTap: () => widget.onProduct(row),
                    ),
                  ),
                ),
                if (merchants.isEmpty && products.isEmpty)
                  const Material(
                    type: MaterialType.transparency,
                    child: ListTile(title: Text('No encontramos resultados')),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _ModifierGroup extends StatelessWidget {
  final Map<String, dynamic> group;
  final Set<String> selected;
  final ValueChanged<String> onToggle;
  final String currency;

  const _ModifierGroup({
    required this.group,
    required this.selected,
    required this.onToggle,
    required this.currency,
  });

  @override
  Widget build(BuildContext context) {
    final options = _dRows(group['options']);
    final min = _dNumber(group['min_select']).round();
    final max = _dNumber(group['max_select']).round();
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _dSurface(context),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _dBorderColor(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  group['name']?.toString() ?? 'Elige una opción',
                  style: TextStyle(
                    color: _dText(context),
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              Text(
                min > 0
                    ? 'Elige ' +
                          (min == max
                              ? min.toString()
                              : min.toString() + '-' + max.toString())
                    : 'Opcional',
                style: TextStyle(
                  color: _dMutedText(context),
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          if ((group['description']?.toString() ?? '').isNotEmpty) ...[
            const SizedBox(height: 3),
            Text(
              group['description'].toString(),
              style: TextStyle(color: _dMutedText(context), fontSize: 11),
            ),
          ],
          const SizedBox(height: 8),
          ...options.map((option) {
            final on = selected.contains(option['id']?.toString());
            final single = max == 1;
            final delta = _dNumber(option['price_delta']);
            return Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Material(
                color: on ? _dBrandSoft(context) : _dSurface(context),
                borderRadius: BorderRadius.circular(14),
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => onToggle(option['id'].toString()),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: on ? _dBrand(context) : _dBorderColor(context),
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 20,
                          height: 20,
                          decoration: BoxDecoration(
                            color: on ? _dBrand(context) : Colors.transparent,
                            shape: single
                                ? BoxShape.circle
                                : BoxShape.rectangle,
                            borderRadius: single
                                ? null
                                : BorderRadius.circular(6),
                            border: Border.all(
                              color: on
                                  ? _dBrand(context)
                                  : _dMutedText(context),
                              width: 2,
                            ),
                          ),
                          child: on
                              ? const Icon(
                                  Icons.check_rounded,
                                  size: 14,
                                  color: Colors.white,
                                )
                              : null,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            option['name']?.toString() ?? 'Opción',
                            style: TextStyle(
                              color: _dText(context),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        Text(
                          delta == 0
                              ? 'Incluido'
                              : '+ ' + _dMoney(delta, currency),
                          style: TextStyle(
                            color: delta == 0
                                ? _dMutedText(context)
                                : _dText(context),
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }),
        ],
      ),
    );
  }
}

class _MerchantCard extends StatelessWidget {
  final Map<String, dynamic> merchant;
  final VoidCallback onTap;

  const _MerchantCard({required this.merchant, required this.onTap});

  @override
  Widget build(BuildContext context) =>
      MarketClosedDim(merchant: merchant, child: _card(context));

  Widget _card(BuildContext context) {
    final currency = merchant['currency_code']?.toString() ?? 'CLP';
    return Material(
      color: _dSurface(context),
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              children: [
                _MerchantCoverHero(merchant: merchant, height: 108),
                if (merchant['is_sponsored'] == true)
                  const Positioned(
                    left: 8,
                    top: 8,
                    child: _TinyTag(label: 'Anuncio'),
                  ),
                if (merchant['has_deals'] == true)
                  const Positioned(
                    right: 8,
                    top: 8,
                    child: _TinyTag(label: 'PROMO', highlighted: true),
                  ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    merchant['name']?.toString() ?? 'Local',
                    style: TextStyle(
                      color: _dText(context),
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Wrap(
                    spacing: 6,
                    runSpacing: 5,
                    children: [
                      _MiniPill(
                        icon: Icons.star_rounded,
                        label: (merchant['rating'] ?? '5.0').toString(),
                      ),
                      _MiniPill(
                        icon: Icons.schedule_rounded,
                        label:
                            (merchant['eta_min_minutes'] ?? 15).toString() +
                            '-' +
                            (merchant['eta_max_minutes'] ?? 40).toString() +
                            ' min',
                      ),
                      if (_dNumber(merchant['delivery_fee']) <= 0)
                        const _MiniPill(
                          icon: Icons.local_shipping_outlined,
                          label: 'Envío según zona',
                        )
                      else
                        _MiniPill(
                          icon: Icons.delivery_dining_rounded,
                          label: _dMoney(merchant['delivery_fee'], currency),
                        ),
                      if (merchant['plus_enabled'] == true)
                        const _MiniPill(
                          icon: Icons.bolt_rounded,
                          label: 'Plus',
                          highlighted: true,
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Fila compacta de un local: logo y nombre pequeños, para ver más locales
/// a la vez. Alterna con [_MerchantCard] desde [_MerchantListSection].
class _MerchantCompactRow extends StatelessWidget {
  final Map<String, dynamic> merchant;
  final VoidCallback onTap;

  const _MerchantCompactRow({required this.merchant, required this.onTap});

  @override
  Widget build(BuildContext context) =>
      MarketClosedDim(merchant: merchant, child: _card(context));

  Widget _card(BuildContext context) {
    final currency = merchant['currency_code']?.toString() ?? 'CLP';
    final fee = _dNumber(merchant['delivery_fee']);
    return Material(
      color: _dSurface(context),
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: _dBorderColor(context)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: SizedBox(
                  width: 56,
                  height: 56,
                  child: _MerchantLogoBox(
                    url: merchant['image_url']?.toString(),
                    name: merchant['name']?.toString(),
                    size: 56,
                    radius: 14,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            merchant['name']?.toString() ?? 'Local',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: _dText(context),
                              fontSize: 15,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Icon(
                          Icons.star_rounded,
                          size: 15,
                          color: _dText(context),
                        ),
                        const SizedBox(width: 2),
                        Text(
                          (merchant['rating'] ?? '5.0').toString(),
                          style: TextStyle(
                            color: _dText(context),
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      (merchant['eta_min_minutes'] ?? 15).toString() +
                          '-' +
                          (merchant['eta_max_minutes'] ?? 40).toString() +
                          ' min · ' +
                          (fee <= 0
                              ? 'Envío según zona'
                              : 'Envío ' + _dMoney(fee, currency)),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: _dMutedText(context),
                        fontSize: 12,
                      ),
                    ),
                    if (merchant['has_deals'] == true ||
                        merchant['plus_enabled'] == true) ...[
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          if (merchant['has_deals'] == true)
                            const _TinyTag(label: 'PROMO', highlighted: true),
                          if (merchant['plus_enabled'] == true)
                            const _MiniPill(
                              icon: Icons.bolt_rounded,
                              label: 'Plus',
                              highlighted: true,
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Lista de locales con selector de vista: tarjetas con foto grande o lista
/// compacta con logo y nombre pequeños.
class _MerchantListSection extends StatefulWidget {
  final String title;
  final List<Map<String, dynamic>> merchants;
  final ValueChanged<Map<String, dynamic>> onMerchant;

  const _MerchantListSection({
    required this.title,
    required this.merchants,
    required this.onMerchant,
  });

  @override
  State<_MerchantListSection> createState() => _MerchantListSectionState();
}

class _MerchantListSectionState extends State<_MerchantListSection> {
  bool compact = false;

  Widget _toggleButton(
    IconData icon,
    String tooltip,
    bool selected,
    bool value,
  ) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => setState(() => compact = value),
        child: Container(
          width: 44,
          height: 34,
          decoration: BoxDecoration(
            color: selected ? _dBlue : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          alignment: Alignment.center,
          child: Icon(
            icon,
            size: 19,
            color: selected ? Colors.white : _dMutedText(context),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) =>
      ValueListenableBuilder<Map<String, bool>>(
        valueListenable: MarketMerchantLive.notifier,
        builder: (context, live, _) => _content(context, live),
      );

  Widget _content(BuildContext context, Map<String, bool> live) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: _SectionTitle(
                title: widget.title,
                subtitle: widget.merchants.length.toString() + ' disponibles',
              ),
            ),
            Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: _dDark(context)
                    ? _dSurfaceAlt(context)
                    : PassengerPalette.line,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _toggleButton(
                    Icons.view_agenda_outlined,
                    'Ver con fotos grandes',
                    !compact,
                    false,
                  ),
                  _toggleButton(
                    Icons.view_list_rounded,
                    'Ver lista compacta',
                    compact,
                    true,
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        ...marketClosedLast(widget.merchants, live).map(
          (merchant) => Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: compact
                ? _MerchantCompactRow(
                    merchant: merchant,
                    onTap: () => widget.onMerchant(merchant),
                  )
                : _MerchantCard(
                    merchant: merchant,
                    onTap: () => widget.onMerchant(merchant),
                  ),
          ),
        ),
      ],
    );
  }
}

class _ProductCard extends StatelessWidget {
  final Map<String, dynamic> product;
  final VoidCallback onTap;

  const _ProductCard({required this.product, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final currency = product['currency_code']?.toString() ?? 'CLP';
    final effective = _dNumber(product['effective_price'] ?? product['price']);
    final regular = _dNumber(product['price']);
    final discount = _dNumber(product['discount_percent']).round();

    return Material(
      color: _dSurface(context),
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              children: [
                _NetworkHero(
                  url: product['image_url']?.toString(),
                  icon: Icons.fastfood_rounded,
                  height: 104,
                ),
                if (product['is_sponsored'] == true)
                  const Positioned(
                    left: 7,
                    top: 7,
                    child: _TinyTag(label: 'Anuncio'),
                  ),
                if (discount > 0)
                  Positioned(
                    right: 7,
                    top: 7,
                    child: _TinyTag(
                      label: discount.toString() + '% DCTO',
                      highlighted: true,
                    ),
                  ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    product['name']?.toString() ?? 'Producto',
                    style: TextStyle(
                      color: _dText(context),
                      fontWeight: FontWeight.w900,
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    product['merchant_name']?.toString() ?? '',
                    style: TextStyle(color: _dMutedText(context), fontSize: 10),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _dMoney(effective, currency),
                    style: TextStyle(
                      color: _dBrand(context),
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  if (effective < regular)
                    Text(
                      _dMoney(regular, currency),
                      style: TextStyle(
                        color: _dMutedText(context),
                        fontSize: 10,
                        decoration: TextDecoration.lineThrough,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MerchantProductRow extends StatelessWidget {
  final Map<String, dynamic> product;
  final VoidCallback onTap;

  const _MerchantProductRow({required this.product, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final currency = product['currency_code']?.toString() ?? 'CLP';
    final effective = _dNumber(product['effective_price']);
    final regular = _dNumber(product['price']);
    return Material(
      color: _dSurface(context),
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: _dBorderColor(context)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      product['name']?.toString() ?? 'Producto',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: _dText(context),
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    if ((product['description']?.toString() ?? '').isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 3),
                        child: Text(
                          product['description'].toString(),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: _dMutedText(context),
                            fontSize: 12.5,
                            height: 1.35,
                          ),
                        ),
                      ),
                    const SizedBox(height: 8),
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 6,
                      runSpacing: 2,
                      children: [
                        Text(
                          _dMoney(effective, currency),
                          style: TextStyle(
                            color: _dText(context),
                            fontSize: 15,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        if (effective < regular) ...[
                          Text(
                            _dMoney(regular, currency),
                            style: TextStyle(
                              color: _dMutedText(context),
                              fontSize: 12,
                              decoration: TextDecoration.lineThrough,
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: _dDark(context)
                                  ? _dSurfaceAlt(context)
                                  : PassengerPalette.redLight,
                              borderRadius: BorderRadius.circular(7),
                            ),
                            child: Text(
                              '-' +
                                  (((regular - effective) / regular) * 100)
                                      .round()
                                      .toString() +
                                  '%',
                              style: TextStyle(
                                color: PassengerPalette.red,
                                fontSize: 11,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Stack(
                clipBehavior: Clip.none,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: SizedBox(
                      width: 88,
                      height: 88,
                      child: _NetworkHero(
                        url: product['image_url']?.toString(),
                        icon: Icons.fastfood_rounded,
                        height: 88,
                      ),
                    ),
                  ),
                  Positioned(
                    right: -6,
                    bottom: -6,
                    child: Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: _dBrand(context),
                        borderRadius: BorderRadius.circular(11),
                        border: Border.all(color: _dSurface(context), width: 2),
                      ),
                      child: const Icon(
                        Icons.add_rounded,
                        color: Colors.white,
                        size: 20,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PreviewReviewCard extends StatelessWidget {
  final String title;
  final String text;
  final int rating;

  const _PreviewReviewCard({
    required this.title,
    required this.text,
    required this.rating,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _dSurface(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _dBorderColor(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              for (var i = 0; i < 5; i++)
                Icon(
                  i < rating ? Icons.star_rounded : Icons.star_border_rounded,
                  color: PassengerPalette.star,
                  size: 17,
                ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: _dSoftBlue(context),
                  borderRadius: BorderRadius.circular(99),
                ),
                child: const Text(
                  'DEMO',
                  style: TextStyle(
                    color: _dBlue,
                    fontSize: 9,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 7),
          Text(
            title,
            style: TextStyle(
              color: _dText(context),
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            text,
            style: TextStyle(
              color: _dMutedText(context),
              fontSize: 11,
              height: 1.3,
            ),
          ),
        ],
      ),
    );
  }
}

class _ReviewCard extends StatelessWidget {
  final Map<String, dynamic> review;

  const _ReviewCard({required this.review});

  @override
  Widget build(BuildContext context) {
    final rating = _dNumber(review['rating']).round();
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                for (var i = 0; i < 5; i++)
                  Icon(
                    i < rating ? Icons.star_rounded : Icons.star_border_rounded,
                    color: PassengerPalette.star,
                    size: 17,
                  ),
                const Spacer(),
                Text(
                  _dDate(review['created_at']),
                  style: TextStyle(color: _dMutedText(context), fontSize: 10),
                ),
              ],
            ),
            if ((review['comment']?.toString() ?? '').isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                review['comment'].toString(),
                style: TextStyle(color: _dText(context), height: 1.35),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _CartQtyButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;

  const _CartQtyButton({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(9),
      child: SizedBox(
        width: 30,
        height: 28,
        child: Icon(icon, size: 17, color: _dText(context)),
      ),
    );
  }
}

class _PaymentChoiceCard extends StatelessWidget {
  final String value;
  final String label;
  final String subtitle;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const _PaymentChoiceCard({
    required this.value,
    required this.label,
    required this.subtitle,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedScale(
      duration: const Duration(milliseconds: 160),
      scale: selected ? 1 : .97,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        width: 148,
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
        decoration: BoxDecoration(
          color: selected ? _dSoftBlue(context) : _dSurfaceAlt(context),
          borderRadius: BorderRadius.circular(15),
          border: Border.all(
            color: selected ? _dBlue : _dBorderColor(context),
            width: selected ? 1.7 : 1,
          ),
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: selected
                      ? _dBlue.withValues(alpha: .12)
                      : _dSurface(context),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(
                  icon,
                  color: selected ? _dBlue : _dMutedText(context),
                  size: 20,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: _dText(context),
                        fontSize: 11.5,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: _dMutedText(context),
                        fontSize: 9.5,
                      ),
                    ),
                  ],
                ),
              ),
              if (selected)
                const Icon(Icons.check_circle_rounded, color: _dBlue, size: 17),
            ],
          ),
        ),
      ),
    );
  }
}

class _CheckoutCompactAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _CheckoutCompactAction({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: _dSurface(context),
      borderRadius: BorderRadius.circular(15),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(15),
        child: Container(
          height: 48,
          padding: const EdgeInsets.symmetric(horizontal: 11),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(15),
            border: Border.all(color: _dBorderColor(context)),
          ),
          child: Row(
            children: [
              Icon(icon, color: _dBlue, size: 19),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: _dText(context),
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                color: _dMutedText(context),
                size: 18,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CheckoutMiniMap extends StatelessWidget {
  final double? storeLatitude;
  final double? storeLongitude;
  final double? userLatitude;
  final double? userLongitude;

  const _CheckoutMiniMap({
    required this.storeLatitude,
    required this.storeLongitude,
    required this.userLatitude,
    required this.userLongitude,
  });

  @override
  Widget build(BuildContext context) {
    if (storeLatitude == null ||
        storeLongitude == null ||
        userLatitude == null ||
        userLongitude == null) {
      return Container(
        height: 116,
        width: double.infinity,
        decoration: BoxDecoration(
          color: _dSurfaceAlt(context),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: _dBorderColor(context)),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.map_outlined, color: _dBlue, size: 26),
            const SizedBox(height: 5),
            Text(
              'El mapa aparecerá al confirmar la ubicación',
              textAlign: TextAlign.center,
              style: TextStyle(color: _dMutedText(context), fontSize: 10),
            ),
          ],
        ),
      );
    }

    return DeliveryRouteMiniMap(
      store: LatLng(storeLatitude!, storeLongitude!),
      home: LatLng(userLatitude!, userLongitude!),
      loadRoute: _dRoadRoute,
    );
  }
}

class _DeliveryQuickDrawer extends StatelessWidget {
  final VoidCallback? onRide;
  final VoidCallback? onRestaurant;
  final VoidCallback? onDriver;
  final VoidCallback? onServices;

  const _DeliveryQuickDrawer({
    this.onRide,
    this.onRestaurant,
    this.onDriver,
    this.onServices,
  });

  void _closeThen(BuildContext context, VoidCallback? action) {
    Navigator.pop(context);
    action?.call();
  }

  @override
  Widget build(BuildContext context) {
    return Drawer(
      width: 284,
      backgroundColor: _dSurface(context),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: _dBlue,
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: const Icon(Icons.bolt_rounded, color: Colors.white),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'EXPRESS',
                          style: TextStyle(
                            color: _dText(context),
                            fontSize: 17,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        Text(
                          'Accesos rápidos',
                          style: TextStyle(
                            color: _dMutedText(context),
                            fontSize: 10.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              _QuickDrawerTile(
                icon: Icons.local_taxi_rounded,
                title: 'Viajes Express',
                subtitle: 'Solicitar moto o auto',
                onTap: () => _closeThen(context, onRide),
              ),
              const SizedBox(height: 8),
              _QuickDrawerTile(
                icon: Icons.restaurant_rounded,
                title: 'Restaurantes',
                subtitle: 'Express Delivery',
                selected: true,
                onTap: () => _closeThen(context, onRestaurant),
              ),
              const SizedBox(height: 8),
              if (!kIsWeb || ExpressRuntimeChannel.webDriverModeAllowed)
                _QuickDrawerTile(
                  icon: Icons.delivery_dining_rounded,
                  title: 'Conductor',
                  subtitle: 'Cambiar al modo conductor',
                  onTap: () => _closeThen(context, onDriver),
                ),
              const SizedBox(height: 8),
              if (onServices != null) ...[
                const Divider(height: 18),
                _QuickDrawerTile(
                  icon: Icons.apps_rounded,
                  title: 'Todos los servicios',
                  subtitle: 'Volver al selector principal',
                  onTap: () => _closeThen(context, onServices),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _QuickDrawerTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  const _QuickDrawerTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.selected = false,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? _dSoftBlue(context) : _dSurfaceAlt(context),
      borderRadius: BorderRadius.circular(15),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(15),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: selected
                      ? _dBlue.withValues(alpha: .12)
                      : _dSurface(context),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  icon,
                  color: selected ? _dBlue : _dMutedText(context),
                  size: 20,
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        color: _dText(context),
                        fontSize: 12,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    Text(
                      subtitle,
                      style: TextStyle(
                        color: _dMutedText(context),
                        fontSize: 9.5,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                selected
                    ? Icons.check_circle_rounded
                    : Icons.chevron_right_rounded,
                color: selected ? _dBlue : _dMutedText(context),
                size: 18,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CheckoutBlock extends StatelessWidget {
  final String title;
  final IconData icon;
  final Widget child;

  const _CheckoutBlock({
    required this.title,
    required this.icon,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 13, 14, 14),
      decoration: BoxDecoration(
        color: _dSurface(context),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _dBorderColor(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: _dBrand(context), size: 18),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  title,
                  style: TextStyle(
                    color: _dText(context),
                    fontWeight: FontWeight.w900,
                    fontSize: 13,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          // Los ListTile de dentro pintan sobre este Material.
          Material(type: MaterialType.transparency, child: child),
        ],
      ),
    );
  }
}

class _NetworkHero extends StatelessWidget {
  final String? url;
  final IconData icon;
  final double height;

  /// false (por defecto): la foto llena todo el recuadro (BoxFit.cover, sin
  /// padding ni fondo). true: foto completa y centrada (solo si se pide).
  final bool contain;

  const _NetworkHero({
    required this.url,
    required this.icon,
    required this.height,
    this.contain = false,
  });

  @override
  Widget build(BuildContext context) {
    final value = url?.trim() ?? '';
    if (value.isEmpty) {
      return Container(
        height: height,
        width: double.infinity,
        color: _dSoftBlue(context),
        alignment: Alignment.center,
        child: Icon(icon, color: _dBlue, size: 42),
      );
    }
    Widget errorBox(BuildContext _) => Container(
      color: _dSoftBlue(context),
      alignment: Alignment.center,
      child: Icon(icon, color: _dBlue, size: 42),
    );
    if (!contain) {
      return SizedBox(
        height: height,
        width: double.infinity,
        child: Image.network(
          value,
          fit: BoxFit.cover,
          errorBuilder: (c, __, ___) => errorBox(c),
        ),
      );
    }
    return SizedBox(
      height: height,
      width: double.infinity,
      child: ColoredBox(
        color: _dSurfaceAlt(context),
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: Image.network(
            value,
            fit: BoxFit.contain,
            alignment: Alignment.center,
            errorBuilder: (c, __, ___) => errorBox(c),
          ),
        ),
      ),
    );
  }
}

/// Cabecera/imagen de un local: portada (`cover_image_url`) con cover; si no
/// hay portada, con [logoFallback] el logo entero (contain) sobre blanco y,
/// si no, un fondo neutro del tema.
class _MerchantCoverHero extends StatelessWidget {
  final Map<String, dynamic> merchant;
  final double height;
  final bool logoFallback;
  final IconData icon;
  final double iconSize;

  const _MerchantCoverHero({
    required this.merchant,
    required this.height,
    this.logoFallback = true,
    this.icon = Icons.storefront_rounded,
    this.iconSize = 42,
  });

  @override
  Widget build(BuildContext context) {
    final cover = merchant['cover_image_url']?.toString().trim() ?? '';
    final logo = merchant['image_url']?.toString().trim() ?? '';
    if (cover.isNotEmpty) {
      return _NetworkHero(
        url: cover,
        icon: Icons.storefront_rounded,
        height: height,
        contain: false,
      );
    }
    if (logoFallback && logo.isNotEmpty) {
      return Container(
        height: height,
        width: double.infinity,
        color: Colors.white,
        padding: const EdgeInsets.all(10),
        child: Image.network(
          logo,
          fit: BoxFit.contain,
          errorBuilder: (_, __, ___) =>
              Icon(Icons.storefront_rounded, color: _dBlue, size: 42),
        ),
      );
    }
    return Container(
      height: height,
      width: double.infinity,
      color: _dSoftBlue(context),
      alignment: Alignment.center,
      child: Icon(icon, color: _dBlue, size: iconSize),
    );
  }
}

/// Logo del local en recuadro blanco con esquinas redondeadas (contain).
class _MerchantLogoBox extends StatelessWidget {
  final String? url;

  /// Nombre del local: sin foto se muestra su inicial sobre azul.
  final String? name;
  final double size;
  final double radius;

  const _MerchantLogoBox({
    this.url,
    this.name,
    this.size = 80,
    this.radius = 18,
  });

  @override
  Widget build(BuildContext context) {
    final value = url?.trim() ?? '';
    final initial = (name ?? '').trim();
    final fallback = initial.isEmpty
        ? Icon(Icons.storefront_rounded, color: Colors.white, size: size * 0.45)
        : Center(
            child: Text(
              initial.substring(0, 1).toUpperCase(),
              style: TextStyle(
                color: Colors.white,
                fontSize: size * 0.45,
                fontWeight: FontWeight.w900,
              ),
            ),
          );
    return Container(
      width: size,
      height: size,
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: value.isEmpty ? _dBlue : Colors.white,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: _dBorderColor(context)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1F000000),
            blurRadius: 10,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: value.isEmpty
          ? fallback
          : ClipRRect(
              borderRadius: BorderRadius.circular(radius * 0.6),
              child: Image.network(
                value,
                fit: BoxFit.contain,
                errorBuilder: (_, __, ___) => fallback,
              ),
            ),
    );
  }
}

class _MiniPill extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool highlighted;

  const _MiniPill({
    required this.icon,
    required this.label,
    this.highlighted = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: highlighted ? _dSoftBlue(context) : _dSurfaceAlt(context),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 13,
            color: highlighted ? _dBlue : _dMutedText(context),
          ),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              color: highlighted ? _dBlue : _dText(context),
              fontSize: 10,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

class _TinyTag extends StatelessWidget {
  final String label;
  final bool highlighted;

  const _TinyTag({required this.label, this.highlighted = false});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
      decoration: BoxDecoration(
        color: highlighted ? PassengerPalette.green : _dSurface(context),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: highlighted ? Colors.white : _dText(context),
          fontSize: 9,
          fontWeight: FontWeight.w900,
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String title;
  final String? subtitle;

  const _SectionTitle({required this.title, this.subtitle});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(
            color: _dText(context),
            fontSize: 18,
            fontWeight: FontWeight.w900,
          ),
        ),
        if (subtitle != null && subtitle!.isNotEmpty)
          Text(
            subtitle!,
            style: TextStyle(color: _dMutedText(context), fontSize: 11),
          ),
      ],
    );
  }
}

class _FilterChipButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final VoidCallback onTap;

  const _FilterChipButton({
    required this.label,
    required this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ActionChip(
      avatar: Icon(icon, size: 16),
      label: Text(label),
      onPressed: onTap,
    );
  }
}

class _DeliveryEmpty extends StatelessWidget {
  final IconData icon;
  final String title;
  final String text;
  final String? actionLabel;
  final VoidCallback? onAction;

  const _DeliveryEmpty({
    required this.icon,
    required this.title,
    required this.text,
    this.actionLabel,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        margin: const EdgeInsets.all(18),
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: _dSurface(context),
          borderRadius: BorderRadius.circular(22),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: _dBlue, size: 42),
            const SizedBox(height: 10),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: _dText(context),
                fontSize: 17,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 5),
            Text(
              text,
              textAlign: TextAlign.center,
              style: TextStyle(color: _dMutedText(context), height: 1.35),
            ),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 12),
              FilledButton(onPressed: onAction, child: Text(actionLabel!)),
            ],
          ],
        ),
      ),
    );
  }
}

/// Error al cargar. Si falló la conexión se ve el esqueleto y se reintenta solo;
/// el mensaje queda para los demás casos.
class _DeliveryError extends StatefulWidget {
  final String error;
  final VoidCallback? onRetry;
  final ExpressSkeletonKind skeleton;

  const _DeliveryError({
    required this.error,
    this.onRetry,
    this.skeleton = ExpressSkeletonKind.cards,
  });

  @override
  State<_DeliveryError> createState() => _DeliveryErrorState();
}

class _DeliveryErrorState extends State<_DeliveryError> {
  Timer? _retry;

  bool get _reconnecting =>
      widget.onRetry != null && isConnectionError(widget.error);

  @override
  void initState() {
    super.initState();
    if (_reconnecting) {
      _retry = Timer.periodic(
          const Duration(seconds: 3), (_) => widget.onRetry?.call());
    }
  }

  @override
  void dispose() {
    _retry?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_reconnecting) return ExpressSkeleton(widget.skeleton);
    return _DeliveryEmpty(
      icon: Icons.error_outline_rounded,
      title: 'No pudimos cargar Express Delivery',
      text: friendlyAppError(widget.error),
      actionLabel: widget.onRetry == null ? null : 'Reintentar',
      onAction: widget.onRetry,
    );
  }
}

IconData _deliveryCategoryIcon(String? key) {
  switch (key) {
    case 'restaurant':
      return Icons.restaurant_rounded;
    case 'shopping_basket':
      return Icons.shopping_basket_rounded;
    case 'local_cafe':
      return Icons.local_cafe_rounded;
    case 'set_meal':
      return Icons.set_meal_rounded;
    case 'shopping_bag':
      return Icons.shopping_bag_rounded;
    case 'pets':
      return Icons.pets_rounded;
    default:
      return Icons.storefront_rounded;
  }
}

IconData _notificationIcon(String? type) {
  switch (type) {
    case 'marketplace_promo':
      return Icons.local_offer_rounded;
    case 'marketplace_plus':
      return Icons.bolt_rounded;
    case 'marketplace_order':
      return Icons.receipt_long_rounded;
    default:
      return Icons.notifications_rounded;
  }
}

String _orderStatusLabel(String status) {
  switch (status) {
    case 'awaiting_payment':
      return 'Esperando pago';
    case 'awaiting_merchant':
    case 'awaiting_transfer':
      return 'Esperando transferencia';
    case 'payment_review':
      return 'Verificando pago';
    case 'confirmed':
      return 'Pedido confirmado';
    case 'preparing':
      return 'Preparando';
    case 'ready':
      return 'Listo para retiro';
    case 'searching_driver':
      return 'Buscando repartidor';
    case 'driver_assigned':
      return 'Repartidor asignado';
    case 'picked_up':
      return 'Retirado del local';
    case 'delivering':
      return 'En camino';
    case 'delivered':
      return 'Entregado';
    case 'cancelled':
      return 'Cancelado';
    default:
      return 'Pedido recibido';
  }
}

String _deliveryPaymentMethodLabel(String method) => switch (method) {
  'global_qr' => 'QR Global · VeriPagos',
  'transfer' => 'Transferencia',
  'mercado_pago' => 'Mercado Pago',
  'cash' => 'Efectivo',
  '' => '—',
  _ => method,
};

String deliveryPaymentStatusLabel(String status) => switch (status) {
  'refunded' => 'Reembolsado',
  'qr_pending' => 'Esperando pago',
  'paid' => 'Pagado',
  'cancelled' => 'Cancelado',
  'disabled' => 'QR deshabilitado en Express',
  'expired' => 'Vencido',
  'awaiting_merchant' => 'Esperando restaurante',
  'awaiting_receipt' => 'Esperando comprobante',
  'under_review' => 'En revisión',
  'rejected' => 'Rechazado',
  'pending' => 'Pendiente',
  '' => 'Pendiente',
  _ => status.replaceAll('_', ' '),
};

/// Un pedido entregado se califica una sola vez.
bool marketOrderCanBeRated(Map<String, dynamic> order, {Object? reviewed}) =>
    order['status']?.toString() == 'delivered' &&
    (reviewed ?? order['reviewed']) != true;

/// Etiqueta del estado de un pedido de comida o súper (para el Historial).
String marketOrderStatusLabel(String status) => _orderStatusLabel(status);

/// Detalle de un pedido de comida o súper abierto desde el Historial: el mismo
/// seguimiento de siempre, con «Código de entrega» y «Calificar pedido».
class MarketOrderDetailPage extends StatelessWidget {
  final ExpressService service;
  final Map<String, dynamic> order;

  const MarketOrderDetailPage({
    super.key,
    required this.service,
    required this.order,
  });

  @override
  Widget build(BuildContext context) => _DeliveryOrderTrackingPage(
        service: service,
        orderId: order['id'].toString(),
      );
}
