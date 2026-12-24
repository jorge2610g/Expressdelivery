import 'dart:async';

import 'package:flutter/foundation.dart';

import 'shipping_data.dart';

/// Estado que comparten las pantallas de envíos: la lista (que se actualiza sola), las
/// direcciones de recogida, el envío abierto y lo que se quiere repetir.
class ShippingController extends ChangeNotifier {
  ShippingController({required this.repo, required this.profile, this.role = 'staff'}) {
    refresh();
    loadAddresses();
    repo.liveEnabled().then((on) {
      if (_disposed || !on) return;
      liveOn = true;
      _refreshEtas();
    });
    _timer = Timer.periodic(const Duration(seconds: 10), (_) => refresh(quiet: true));
  }

  final ShippingRepo repo;
  Map<String, dynamic> profile;
  String role;

  ShippingDeps get deps => repo.deps;
  String get currency => profile['currency']?.toString() ?? 'BOB';
  String get country => (profile['country_code']?.toString() ?? 'BO').toLowerCase();
  String get dialCode => country == 'cl' ? '+56 ' : '+591 ';
  bool get canEdit => role == 'owner' || role == 'manager';

  List<Map<String, dynamic>>? rows;
  bool hasMore = false;
  String? error;
  List<Map<String, dynamic>>? addresses;
  String? addressError;
  bool liveOn = false;

  /// Distancia y minutos del repartidor de cada envío en curso (mapa en vivo encendido).
  final Map<String, ({double km, int minutes})> etas = {};

  ShipmentFilter filter = ShipmentFilter.active;
  String search = '';
  String? openId;

  /// Datos del envío que se quiere repetir; el formulario los toma al abrirse.
  Map<String, dynamic>? repeatDraft;

  Timer? _timer;
  bool _disposed = false;
  int _generation = 0;
  int _limit = 100;

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    super.dispose();
  }

  Future<void> refresh({bool quiet = false}) async {
    final generation = ++_generation;
    if (!quiet && error != null) {
      error = null;
      _changed();
    }
    try {
      final r = await repo.shipments(limit: _limit);
      if (_disposed || generation != _generation) return;
      var items = r.items;
      // Con más envíos que los cargados, la búsqueda también la hace el servidor.
      if (r.hasMore && search.trim().isNotEmpty) {
        final found = await repo.shipments(search: search.trim(), limit: _limit);
        if (_disposed || generation != _generation) return;
        final known = {for (final x in items) '${x['id']}'};
        items = [...items, ...found.items.where((x) => !known.contains('${x['id']}'))];
      }
      rows = items;
      hasMore = r.hasMore;
      error = null;
      _changed();
      _refreshEtas();
    } catch (e) {
      if (_disposed || generation != _generation) return;
      if (rows == null) {
        error = shippingError(e);
        _changed();
      }
    }
  }

  void loadMore() {
    _limit += 100;
    refresh(quiet: true);
  }

  Future<void> _refreshEtas() async {
    if (!liveOn) return;
    final moving = [
      for (final r in rows ?? const <Map<String, dynamic>>[])
        if ((shipmentStage(r) == ShipmentStage.accepted ||
                shipmentStage(r) == ShipmentStage.onWay) &&
            r['ride_request_id'] != null)
          r,
    ].take(8);
    for (final r in moving) {
      try {
        final d = await repo.live(r['ride_request_id'] as Object);
        if (_disposed) return;
        final driver = shipPoint(d['driver_latitude'], d['driver_longitude']);
        final target = shipmentStage(r) == ShipmentStage.onWay
            ? shipPoint(d['destination_latitude'], d['destination_longitude'])
            : shipPoint(d['store_latitude'], d['store_longitude']);
        if (d['active'] == true && driver != null && target != null) {
          etas['${r['id']}'] = shipEta(driver, target);
        } else {
          etas.remove('${r['id']}');
        }
        _changed();
      } catch (_) {}
    }
  }

  Future<void> loadAddresses() async {
    try {
      final list = await repo.addresses();
      if (_disposed) return;
      addresses = list;
      addressError = null;
    } catch (e) {
      if (_disposed) return;
      addressError = shippingError(e);
    }
    _changed();
  }

  void setAddresses(List<Map<String, dynamic>> list) {
    addresses = list;
    _changed();
  }

  Map<String, dynamic>? get mainAddress {
    final list = addresses ?? const <Map<String, dynamic>>[];
    for (final a in list) {
      if (a['is_default'] == true) return a;
    }
    return list.isEmpty ? null : list.first;
  }

  Map<String, dynamic>? row(String? id) {
    for (final r in rows ?? const <Map<String, dynamic>>[]) {
      if ('${r['id']}' == id) return r;
    }
    return null;
  }

  List<Map<String, dynamic>> get shown => [
        for (final r in rows ?? const <Map<String, dynamic>>[])
          if (shipmentMatches(r, filter, search)) r,
      ];

  /// Abre el seguimiento de un envío; si el filtro lo esconde, cambia al suyo.
  void open(String id) {
    openId = id;
    search = '';
    final r = row(id);
    if (r != null && !shipmentMatches(r, filter, '')) filter = shipmentBucket(r);
    _changed();
  }

  void close() {
    openId = null;
    _changed();
  }

  void setFilter(ShipmentFilter f) {
    filter = f;
    _changed();
  }

  void setSearch(String text) {
    search = text;
    _changed();
    if (hasMore) refresh(quiet: true);
  }
}
