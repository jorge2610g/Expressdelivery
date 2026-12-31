/// Datos y reglas del módulo de envíos para empresas (`category_key == 'companies'`).
/// Las pantallas están en los demás `shipping_*.dart`; la guía es la maqueta J1–J20
/// (`docs/maquetas/flujo-restaurante/generador/envios.js`).
library;

import 'dart:math';

import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import 'core/runtime_channel.dart';
import 'core/supabase_client.dart';
import 'friendly_app_error.dart';
import 'live_rows.dart';
import 'map_provider.dart';
import 'services/express_service.dart';
import 'platform_support.dart';

typedef ShippingRpc = Future<dynamic> Function(String fn, Map<String, dynamic> params);
typedef ShippingRoute = ({List<LatLng> points, double? meters, double? seconds});
typedef ShippingPlace = ({String label, double latitude, double longitude});

/// Todo lo que el módulo pide fuera de la pantalla. En las pruebas se reemplaza.
class ShippingDeps {
  ShippingDeps({
    ShippingRpc? rpc,
    Future<ShippingRoute> Function(LatLng from, LatLng to)? route,
    Future<List<ShippingPlace>> Function(String query, String country, LatLng near)? search,
    Future<String?> Function(LatLng point, String country)? reverse,
    Stream<List<Map<String, dynamic>>> Function(String tripId)? messages,
    Future<void> Function(String tripId, String body)? sendMessage,
    String Function()? userId,
    String Function()? email,
    Future<String?> Function(String path)? proofUrl,
    Future<bool> Function(Uri uri)? open,
    DateTime Function()? now,
    this.tiles = true,
  })  : rpc = rpc ?? _rpc,
        route = route ?? _route,
        search = search ?? _search,
        reverse = reverse ?? _reverse,
        messages = messages ?? _messages,
        sendMessage = sendMessage ?? _send,
        userId = userId ?? (() => supabase.auth.currentUser?.id ?? ''),
        email = email ?? (() => supabase.auth.currentUser?.email ?? '—'),
        proofUrl = proofUrl ?? _proofUrl,
        open = open ?? _open,
        now = now ?? DateTime.now;

  final ShippingRpc rpc;
  final Future<ShippingRoute> Function(LatLng from, LatLng to) route;
  final Future<List<ShippingPlace>> Function(String query, String country, LatLng near) search;
  final Future<String?> Function(LatLng point, String country) reverse;
  final Stream<List<Map<String, dynamic>>> Function(String tripId) messages;
  final Future<void> Function(String tripId, String body) sendMessage;
  final String Function() userId;
  final String Function() email;
  final Future<String?> Function(String path) proofUrl;
  final Future<bool> Function(Uri uri) open;
  final DateTime Function() now;

  /// Falso en pruebas y capturas: el mapa se dibuja sin fondo (no hay red).
  final bool tiles;

  static Future<dynamic> _rpc(String fn, Map<String, dynamic> params) =>
      supabase.rpc(fn, params: params);

  static Future<ShippingRoute> _route(LatLng from, LatLng to) async {
    if (!ExpressMapProvider.canUseMapboxDirections) {
      try {
        await ExpressMapProvider.initializeQuotaGuard();
      } catch (_) {}
    }
    final r = await ExpressMapProvider.drivingRoute(from: from, to: to);
    return (points: r.points, meters: r.distanceMeters, seconds: r.durationSeconds);
  }

  static Future<List<ShippingPlace>> _search(String query, String country, LatLng near) =>
      ExpressMapProvider.searchAddress(query: query, countryCode: country, proximity: near);

  static Future<String?> _reverse(LatLng point, String country) =>
      ExpressMapProvider.reverseGeocode(point: point, countryCode: country);

  static Stream<List<Map<String, dynamic>>> _messages(String tripId) => supabase
      .from('service_messages')
      .stream(primaryKey: ['id'])
      .eq('trip_id', tripId)
      .order('created_at', ascending: true)
      .map(uniqueLiveRows);

  static Future<void> _send(String tripId, String body) =>
      ExpressService().sendMessage(tripId: tripId, body: body);

  static Future<String?> _proofUrl(String path) async {
    try {
      return await supabase.storage.from('parcel-evidence').createSignedUrl(path, 3600);
    } catch (_) {
      return null;
    }
  }

  static Future<bool> _open(Uri uri) async {
    try {
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }
}

/// Mensaje claro cuando falla una acción (sin detalles técnicos).
String shippingError(Object e) => friendlyActionError('No se pudo completar la acción', e);

Map<String, dynamic> shipMap(Object? raw) =>
    raw is Map ? Map<String, dynamic>.from(raw) : <String, dynamic>{};

List<Map<String, dynamic>> shipList(Object? raw) => raw is List
    ? [for (final e in raw) if (e is Map) Map<String, dynamic>.from(e)]
    : <Map<String, dynamic>>[];

double? shipNum(Object? v) => v == null ? null : double.tryParse('$v');

String shipText(Object? v) => v?.toString().trim() ?? '';

LatLng? shipPoint(Object? lat, Object? lng) {
  final a = shipNum(lat), b = shipNum(lng);
  if (a == null || b == null || (a == 0 && b == 0)) return null;
  return LatLng(a, b);
}

/// Todas las llamadas del módulo, con el comercio y el canal ya puestos.
class ShippingRepo {
  ShippingRepo(this.deps, this.merchantId);
  final ShippingDeps deps;
  final String merchantId;

  Future<dynamic> call(String fn, [Map<String, dynamic> params = const {}]) => deps.rpc(fn, {
        'p_merchant_id': merchantId,
        'p_channel': ExpressRuntimeChannel.name,
        ...params,
      });

  Future<({List<Map<String, dynamic>> items, bool hasMore})> shipments({
    String? status,
    String? search,
    String? from,
    String? to,
    int limit = 100,
    String? before,
  }) async {
    final r = shipMap(await call('merchant_shipments_v1', {
      'p_status': status,
      'p_search': search,
      'p_from': from,
      'p_to': to,
      'p_limit': limit,
      'p_before': before,
    }));
    return (items: shipList(r['items']), hasMore: r['has_more'] == true);
  }

  Future<Map<String, dynamic>> detail(Object id) async =>
      shipMap(await call('merchant_shipment_detail_v1', {'p_id': id}));

  Future<Map<String, dynamic>> quote({
    Object? originId,
    Map<String, dynamic>? origin,
    required LatLng dest,
    required double km,
    required double minutes,
  }) async =>
      shipMap(await call('merchant_shipment_quote_v1', {
        'p_origin_id': originId,
        'p_origin': origin,
        'p_dest_lat': dest.latitude,
        'p_dest_lng': dest.longitude,
        'p_distance_km': km,
        'p_duration_min': minutes,
      }));

  Future<Map<String, dynamic>> create(Map<String, dynamic> payload) async =>
      shipMap(await call('merchant_shipment_create_v1', {'p': payload}));

  Future<List<Map<String, dynamic>>> addresses() async =>
      shipList(shipMap(await call('merchant_shipment_addresses_v1'))['items']);

  Future<List<Map<String, dynamic>>> saveAddress(Map<String, dynamic> address) async => shipList(
      shipMap(await call('merchant_shipment_address_save_v1', {'p': address}))['items']);

  Future<List<Map<String, dynamic>>> deleteAddress(Object id) async => shipList(
      shipMap(await call('merchant_shipment_address_delete_v1', {'p_id': id}))['items']);

  Future<Map<String, dynamic>> report(String from, String to) async => shipMap(
      await call('merchant_shipment_report_v1', {'p_from': from, 'p_to': to}));

  Future<void> cancel(Object id) =>
      call('marketplace_merchant_cancel_courier', {'p_request_id': id});

  Future<String> share(Object id) async {
    final r = shipMap(await call('marketplace_merchant_share_courier', {'p_request_id': id}));
    final token = shipText(r['token']);
    if (token.isEmpty) throw StateError('No se pudo crear el enlace.');
    return token;
  }

  Future<bool> liveEnabled() async {
    try {
      return await call('marketplace_courier_live_enabled_v1') == true;
    } catch (_) {
      return false;
    }
  }

  Future<Map<String, dynamic>> live(Object rideRequestId) async => shipMap(
      await call('marketplace_courier_live_v1', {'p_ride_request_id': rideRequestId}));
}

// ---- Textos, dinero y horas ----

/// Miles con punto, como en la maqueta.
String _grouped(String digits) {
  final out = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) out.write('.');
    out.write(digits[i]);
  }
  return out.toString();
}

/// Código telefónico del país del comercio, para dejarlo escrito en el campo.
String shipDialCode(String? countryCode) => switch (countryCode?.toLowerCase()) {
  'cl' => '+56',
  'pa' => '+507',
  _ => '+591',
};

/// «Bs 1.684» en Bolivia; «$ 2.500», sin decimales, en Chile.
String shipMoney(Object? value, String currency) {
  final n = shipNum(value) ?? 0;
  final clp = currency.toUpperCase() == 'CLP';
  final cents = clp ? n.abs().round() * 100 : (n.abs() * 100).round();
  final whole = _grouped('${cents ~/ 100}');
  final rest = cents % 100;
  final amount = rest == 0 ? whole : '$whole,${rest.toString().padLeft(2, '0')}';
  final sign = n < 0 ? '-' : '';
  final symbol = switch (currency.toUpperCase()) {
    'BOB' => 'Bs',
    'CLP' => r'$',
    final other => other,
  };
  return '$symbol $sign$amount';
}

/// Cómo se escribe la moneda dentro de una etiqueta: «Bs» o «$».
String shipSymbol(String currency) => shipMoney(0, currency).split(' ').first;

/// Lee un monto escrito por una persona: «1.500», «180», «12,5».
double? shipParseAmount(String text) {
  var t = text.replaceAll(RegExp(r'[^0-9.,]'), '');
  if (t.isEmpty) return null;
  // Un punto seguido de tres cifras separa miles.
  t = t.replaceAll(RegExp(r'\.(?=\d{3}(\D|$))'), '').replaceAll(',', '.');
  return double.tryParse(t);
}

enum ShipmentStage { searching, accepted, waiting, onWay, completed, cancelled, expired }

ShipmentStage shipmentStage(Map<String, dynamic> r) => switch (shipText(r['stage'])) {
      'accepted' => ShipmentStage.accepted,
      'driver_waiting' => ShipmentStage.waiting,
      'in_progress' => ShipmentStage.onWay,
      'completed' => ShipmentStage.completed,
      'cancelled' => ShipmentStage.cancelled,
      'expired' => ShipmentStage.expired,
      _ => ShipmentStage.searching,
    };

extension ShipmentStageText on ShipmentStage {
  String get label => switch (this) {
        ShipmentStage.searching => 'Buscando repartidor',
        ShipmentStage.accepted => 'Va a recoger',
        ShipmentStage.waiting => 'Llegó a recoger',
        ShipmentStage.onWay => 'En camino',
        ShipmentStage.completed => 'Entregado',
        ShipmentStage.cancelled => 'Cancelado',
        ShipmentStage.expired => 'Sin repartidor',
      };

  /// Paso de la barra de avance; -1 si el envío ya no avanza.
  int get step => switch (this) {
        ShipmentStage.searching => 0,
        ShipmentStage.accepted => 1,
        ShipmentStage.waiting => 2,
        ShipmentStage.onWay => 3,
        ShipmentStage.completed => 4,
        _ => -1,
      };

  bool get finished =>
      this == ShipmentStage.completed ||
      this == ShipmentStage.cancelled ||
      this == ShipmentStage.expired;
}

const shipmentSteps = ['Buscando', 'Va a recoger', 'En la recogida', 'En camino', 'Entregado'];

enum ShipmentFilter {
  all('Todos'),
  active('En proceso'),
  done('Entregados'),
  cancelled('Cancelados'),
  noDriver('Sin repartidor');

  const ShipmentFilter(this.label);
  final String label;
}

ShipmentFilter shipmentBucket(Map<String, dynamic> r) => switch (shipmentStage(r)) {
      ShipmentStage.completed => ShipmentFilter.done,
      ShipmentStage.cancelled => ShipmentFilter.cancelled,
      ShipmentStage.expired => ShipmentFilter.noDriver,
      _ => ShipmentFilter.active,
    };

bool shipmentMatches(Map<String, dynamic> r, ShipmentFilter filter, String search) {
  if (filter != ShipmentFilter.all && shipmentBucket(r) != filter) return false;
  final q = search.trim().toLowerCase();
  if (q.isEmpty) return true;
  return '${r['code']} ${r['recipient_name']} ${r['recipient_phone']}'.toLowerCase().contains(q);
}

/// Quién paga el envío.
String shipmentPayerLabel(Object? payer) =>
    payer == 'recipient' ? 'Lo paga el destinatario' : 'Lo paga la empresa';

/// Lo que el repartidor cobra y en qué momento. La ganancia del repartidor es siempre
/// [fee]; el valor del paquete solo pasa por sus manos.
List<(String, double)> shipmentCollections({
  required double fee,
  required bool companyPays,
  double? packageValue,
}) {
  final v = packageValue ?? 0;
  return [
    if (companyPays) ('En la recogida: el envío', fee),
    if (v > 0) ('En la recogida: te paga el paquete', v),
    if (!companyPays || v > 0) ('En la entrega: cobra', v + (companyPays ? 0 : fee)),
  ];
}

/// Claves de `size` en el servidor, en el orden de la maqueta.
const shipmentSizes = [
  ('small', 'Sobre', 'Documentos y papeles. Cabe en una moto.'),
  ('medium', 'Pequeño', 'Como una caja de zapatos. Cabe en una moto.'),
  ('large', 'Mediano', 'Hasta lo que entra en la caja de la moto.'),
];

String shipmentSizeLabel(Object? key) {
  for (final s in shipmentSizes) {
    if (s.$1 == key) return s.$2;
  }
  return shipText(key);
}

DateTime? shipTime(Object? iso) => DateTime.tryParse('${iso ?? ''}')?.toLocal();

String _two(int n) => n.toString().padLeft(2, '0');

String shipClock(Object? iso) {
  final t = shipTime(iso);
  return t == null ? '' : '${_two(t.hour)}:${_two(t.minute)}';
}

String shipIsoDay(DateTime d) => '${d.year}-${_two(d.month)}-${_two(d.day)}';

bool shipSameDay(Object? iso, DateTime now) {
  final t = shipTime(iso);
  return t != null && t.year == now.year && t.month == now.month && t.day == now.day;
}

/// «hace 3 min», «hace 2 h», «ayer», «hace 4 d».
String shipAgo(Object? iso, DateTime now) {
  final t = shipTime(iso);
  if (t == null) return '';
  final days = DateTime(now.year, now.month, now.day)
      .difference(DateTime(t.year, t.month, t.day))
      .inHours;
  final d = (days / 24).round();
  if (d == 1) return 'ayer';
  if (d > 1) return 'hace $d d';
  final m = now.difference(t).inMinutes;
  if (m < 1) return 'recién';
  return m < 60 ? 'hace $m min' : 'hace ${m ~/ 60} h';
}

/// Cuenta regresiva «m:ss», nunca negativa.
String shipCountdown(Duration left) {
  final s = left.isNegative ? 0 : left.inSeconds;
  return '${s ~/ 60}:${_two(s % 60)}';
}

String shipFirstName(Object? name) {
  final t = shipText(name);
  return t.isEmpty ? 'El repartidor' : t.split(RegExp(r'\s+')).first;
}

/// Kilómetros y minutos en línea recta hasta un punto (~22 km/h).
({double km, int minutes}) shipEta(LatLng from, LatLng to) {
  final meters = const Distance().as(LengthUnit.Meter, from, to).toDouble();
  return (km: meters / 1000, minutes: max(1, (meters / (22000 / 3600) / 60).ceil()));
}

/// Un identificador por envío: repetir la llamada no crea otro.
String shipClientId([Random? random]) {
  final r = random ?? Random.secure();
  final b = List<int>.generate(16, (_) => r.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  final h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-'
      '${h.substring(16, 20)}-${h.substring(20)}';
}

/// Mensaje que recibe el destinatario.
String shipmentShareText(Object? recipient, String token) {
  final name = shipText(recipient);
  final url = Uri.https('expressviajes.online', '/', {'trip_share': token});
  return '${name.isEmpty ? 'Hola' : 'Hola, $name'}. Sigue tu envío en vivo: $url\n\n'
      '${expressDownloadInvite('Tus envíos, más rápidos en Express.')}';
}
