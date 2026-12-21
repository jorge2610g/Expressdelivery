part of 'express_account_pages.dart';

// Historial único del pasajero (docs/maquetas/flujo-pasajero/ESPECIFICACION.md,
// sección 4.14): viajes, envíos, restaurante y súper en una sola lista que se
// recarga de 10 en 10. Las fuentes son las que ya existen (viajes, solicitudes,
// envíos y pedidos); se combinan aquí en la app porque no hay una función
// única en el servidor.

/// Tamaño de cada tanda del historial.
const int kPassengerHistoryBatch = 10;

/// Una fila ya clasificada del historial.
class PassengerHistoryRow {
  /// 'ride' (Viajes), 'delivery' (Envíos), 'restaurants' o 'markets'.
  final String service;
  final DateTime sortDate;

  /// En curso o programado: va en el grupo de arriba.
  final bool pending;
  final Object payload;
  const PassengerHistoryRow({
    required this.service,
    required this.sortDate,
    required this.payload,
    this.pending = false,
  });
}

/// Una página pedida a una fuente: las filas que sirven y cuántas filas crudas
/// llegaron (para saber si ya no hay más) con la fecha de la más antigua.
class PassengerHistoryPage {
  final List<PassengerHistoryRow> rows;
  final int rawCount;
  final DateTime? oldest;
  const PassengerHistoryPage({
    required this.rows,
    required this.rawCount,
    required this.oldest,
  });
}

/// Fuente que sabe pedir «lo siguiente más antiguo que [before]».
class PassengerHistorySource {
  final Future<PassengerHistoryPage> Function(DateTime? before) fetch;
  final int pageSize;
  final List<PassengerHistoryRow> buffer = [];
  DateTime? cursor;
  bool exhausted = false;
  PassengerHistorySource(this.fetch, {this.pageSize = kPassengerHistoryBatch});
}

/// Mezcla varias fuentes ordenadas por fecha descendente y entrega tandas de
/// [n] filas en orden, continuando desde la fecha de la última fila recibida de
/// cada fuente (no por número de página, para no repetir ni saltar filas).
class PassengerHistoryMerger {
  final List<PassengerHistorySource> sources;
  PassengerHistoryMerger(this.sources);

  bool get done => sources.every((s) => s.exhausted && s.buffer.isEmpty);

  Future<List<PassengerHistoryRow>> next(int n) async {
    final out = <PassengerHistoryRow>[];
    while (out.length < n) {
      final empty = sources
          .where((s) => s.buffer.isEmpty && !s.exhausted)
          .toList();
      if (empty.isNotEmpty) {
        await Future.wait(empty.map(_refill));
        continue;
      }
      PassengerHistorySource? best;
      for (final s in sources) {
        if (s.buffer.isEmpty) continue;
        if (best == null ||
            s.buffer.first.sortDate.isAfter(best.buffer.first.sortDate)) {
          best = s;
        }
      }
      if (best == null) break;
      out.add(best.buffer.removeAt(0));
    }
    return out;
  }

  Future<void> _refill(PassengerHistorySource s) async {
    final page = await s.fetch(s.cursor);
    s.buffer.addAll(page.rows);
    s.buffer.sort((a, b) => b.sortDate.compareTo(a.sortDate));
    final stuck = page.oldest != null && page.oldest == s.cursor;
    if (page.rawCount < s.pageSize || page.oldest == null || stuck) {
      s.exhausted = true;
    } else {
      s.cursor = page.oldest;
    }
  }
}

/// Encabezado de grupo por fecha: «Hoy», «Este mes» o el nombre del mes.
String passengerHistoryGroupTitle(DateTime date, DateTime now) {
  const months = [
    'Enero', 'Febrero', 'Marzo', 'Abril', 'Mayo', 'Junio', 'Julio',
    'Agosto', 'Septiembre', 'Octubre', 'Noviembre', 'Diciembre',
  ];
  if (date.year == now.year && date.month == now.month) {
    return date.day == now.day ? 'Hoy' : 'Este mes';
  }
  final name = months[date.month - 1];
  return date.year == now.year ? name : '$name ${date.year}';
}

/// «Hoy 20:05», «Mañana 07:00» o «19/12 18:10».
String passengerHistoryWhen(DateTime date, DateTime now) {
  String two(int v) => v.toString().padLeft(2, '0');
  final hour = '${two(date.hour)}:${two(date.minute)}';
  final day = DateTime(date.year, date.month, date.day);
  final today = DateTime(now.year, now.month, now.day);
  final diff = day.difference(today).inDays;
  if (diff == 0) return 'Hoy $hour';
  if (diff == 1) return 'Mañana $hour';
  final base = '${two(date.day)}/${two(date.month)}';
  return date.year == now.year
      ? '$base $hour'
      : '$base/${date.year} $hour';
}

const List<(String, String)> _historyServices = [
  ('all', 'Todos los servicios'),
  ('ride', 'Viajes'),
  ('delivery', 'Envíos'),
  ('restaurants', 'Restaurante'),
  ('markets', 'Súper'),
];

/// Servicios que cuentan para «activos de la zona»; la clave de cada uno es la
/// de la barra de servicios (`ride`, `delivery`, `restaurants`, `markets`).
IconData _historyIcon(String service, {bool moto = false}) => switch (service) {
      'ride' => moto ? Icons.two_wheeler_rounded : Icons.directions_car_rounded,
      'delivery' => Icons.inventory_2_outlined,
      'restaurants' => Icons.restaurant_outlined,
      'markets' => Icons.shopping_cart_outlined,
      _ => Icons.apps_rounded,
    };

const Set<String> _tripFinal = {'completed', 'cancelled'};
const Set<String> _orderFinal = {
  'delivered', 'cancelled', 'canceled', 'rejected', 'refunded', 'expired',
};

DateTime _hDate(Object? raw) =>
    DateTime.tryParse(raw?.toString() ?? '')?.toLocal() ??
    DateTime.fromMillisecondsSinceEpoch(0);

/// Fuentes del historial del pasajero, leídas con los servicios de siempre.
class _PassengerHistoryData {
  final ExpressService service;
  final Set<String> services;
  _PassengerHistoryData(this.service, this.services);

  bool _wants(String svc) => services.contains(svc);

  // ---- Viajes completados o cancelados (y envíos hechos por la vía de viajes).
  Future<PassengerHistoryPage> _trips(DateTime? before) async {
    final raw = await service.myTrips(
      to: before,
      limit: kPassengerHistoryBatch * 2,
    );
    final rows = <PassengerHistoryRow>[];
    DateTime? oldest;
    for (final trip in raw) {
      final created = _hDate(trip['created_at']);
      if (oldest == null || created.isBefore(oldest)) oldest = created;
      if (trip['passenger_id']?.toString() != service.userId) continue;
      if (!_tripFinal.contains(trip['status']?.toString())) continue;
      final rr = trip['ride_requests'];
      final route =
          rr is Map ? Map<String, dynamic>.from(rr) : <String, dynamic>{};
      final svc = route['service_mode'] == 'parcel' ? 'delivery' : 'ride';
      if (!_wants(svc)) continue;
      rows.add(PassengerHistoryRow(
        service: svc,
        sortDate: created,
        payload: _HistoryEntry(
          trip: true,
          data: Map<String, dynamic>.from(trip),
          route: route,
          sortDate: created,
        ),
      ));
    }
    return PassengerHistoryPage(
      rows: rows,
      rawCount: raw.length,
      oldest: oldest,
    );
  }

  // ---- Solicitudes canceladas que nunca llegaron a ser viaje.
  Future<PassengerHistoryPage> _rides(DateTime? before) async {
    final raw = await service.myRideRequests(
      to: before,
      limit: kPassengerHistoryBatch * 2,
    );
    DateTime? oldest;
    for (final ride in raw) {
      final created = _hDate(ride['created_at']);
      if (oldest == null || created.isBefore(oldest)) oldest = created;
    }
    final candidates = raw.where((r) => r['status']?.toString() == 'cancelled');
    final linked = <String>{};
    if (candidates.isNotEmpty && oldest != null) {
      // Un viaje nace poco después de su solicitud: se busca en esa ventana
      // para no repetir como «solicitud» lo que ya sale como viaje.
      final trips = await service.myTrips(
        from: oldest,
        to: (before ?? DateTime.now()).add(const Duration(days: 1)),
      );
      for (final t in trips) {
        final id = t['ride_request_id']?.toString();
        if (id != null) linked.add(id);
      }
    }
    final rows = <PassengerHistoryRow>[];
    for (final ride in candidates) {
      if (linked.contains(ride['id']?.toString())) continue;
      final svc = ride['service_mode'] == 'parcel' ? 'delivery' : 'ride';
      if (!_wants(svc)) continue;
      final created = _hDate(ride['created_at']);
      rows.add(PassengerHistoryRow(
        service: svc,
        sortDate: created,
        payload: _HistoryEntry(
          trip: false,
          data: Map<String, dynamic>.from(ride),
          route: Map<String, dynamic>.from(ride),
          sortDate: created,
        ),
      ));
    }
    return PassengerHistoryPage(
      rows: rows,
      rawCount: raw.length,
      oldest: oldest,
    );
  }

  _HistoryEntry _deliveryEntry(Map<String, dynamic> delivery) {
    final normalized = Map<String, dynamic>.from(delivery);
    if (delivery['status']?.toString() == 'delivered') {
      normalized['status'] = 'completed';
    }
    final route = Map<String, dynamic>.from(delivery)
      ..['service_mode'] = 'parcel'
      ..['destination_address'] = delivery['dropoff_address']
      ..['destination_latitude'] = delivery['dropoff_latitude']
      ..['destination_longitude'] = delivery['dropoff_longitude'];
    final created = _hDate(delivery['created_at']);
    return _HistoryEntry(
      trip: false,
      delivery: true,
      data: normalized,
      route: route,
      sortDate: created,
    );
  }

  bool _ownDelivery(Map<String, dynamic> d) =>
      d['channel']?.toString() == service.runtimeChannel &&
      d['customer_id']?.toString() == service.userId &&
      d['marketplace_order_id'] == null;

  // ---- Envíos terminados.
  Future<PassengerHistoryPage> _deliveries(DateTime? before) async {
    final raw = await service.myDeliveries(
      to: before,
      limit: kPassengerHistoryBatch * 2,
    );
    final rows = <PassengerHistoryRow>[];
    DateTime? oldest;
    for (final d in raw) {
      final created = _hDate(d['created_at']);
      if (oldest == null || created.isBefore(oldest)) oldest = created;
      if (!_ownDelivery(d)) continue;
      final st = d['status']?.toString();
      if (st != 'delivered' && st != 'cancelled') continue;
      rows.add(PassengerHistoryRow(
        service: 'delivery',
        sortDate: created,
        payload: _deliveryEntry(d),
      ));
    }
    return PassengerHistoryPage(
      rows: rows,
      rawCount: raw.length,
      oldest: oldest,
    );
  }

  // ---- Pedidos de comida y súper: la función de siempre no admite cursor, así
  // que se leen una vez (hasta 200) y se entregan por tandas.
  List<Map<String, dynamic>>? _orders;
  final Map<String, String> _merchantService = {};

  Future<List<Map<String, dynamic>>> _loadOrders() async {
    final cached = _orders;
    if (cached != null) return cached;
    final rows = await service.marketplaceMyOrdersV2(limit: 200);
    final ids = rows
        .map((o) => o['merchant_id']?.toString() ?? '')
        .where((id) => id.isNotEmpty)
        .toSet();
    // El pedido no dice si es restaurante o súper: se pregunta por local.
    await Future.wait(ids.map((id) async {
      try {
        final detail = await service.marketplaceMerchantDetailV2(id);
        final merchant = detail['merchant'] is Map
            ? Map<String, dynamic>.from(detail['merchant'] as Map)
            : detail;
        _merchantService[id] =
            merchant['category_key']?.toString() == 'markets'
                ? 'markets'
                : 'restaurants';
      } catch (_) {
        _merchantService[id] = 'restaurants';
      }
    }));
    return _orders = rows;
  }

  String orderService(Map<String, dynamic> order) =>
      _merchantService[order['merchant_id']?.toString()] ?? 'restaurants';

  Future<PassengerHistoryPage> _ordersPage(DateTime? before) async {
    final all = await _loadOrders();
    final older = all.where((o) {
      if (before != null && !_hDate(o['created_at']).isBefore(before)) {
        return false;
      }
      return _orderFinal.contains(o['status']?.toString());
    }).toList()
      ..sort((a, b) =>
          _hDate(b['created_at']).compareTo(_hDate(a['created_at'])));
    final slice = older.take(kPassengerHistoryBatch).toList();
    final rows = <PassengerHistoryRow>[
      for (final o in slice)
        if (_wants(orderService(o)))
          PassengerHistoryRow(
            service: orderService(o),
            sortDate: _hDate(o['created_at']),
            payload: o,
          ),
    ];
    return PassengerHistoryPage(
      rows: rows,
      rawCount: slice.length,
      oldest: slice.isEmpty ? null : _hDate(slice.last['created_at']),
    );
  }

  /// Fuentes para el servicio elegido.
  List<PassengerHistorySource> sourcesFor() => [
        if (_wants('ride') || _wants('delivery'))
          PassengerHistorySource(_trips, pageSize: kPassengerHistoryBatch * 2),
        if (_wants('ride') || _wants('delivery'))
          PassengerHistorySource(_rides, pageSize: kPassengerHistoryBatch * 2),
        if (_wants('delivery'))
          PassengerHistorySource(_deliveries,
              pageSize: kPassengerHistoryBatch * 2),
        if (_wants('restaurants') || _wants('markets'))
          PassengerHistorySource(_ordersPage),
      ];

  /// Lo que está en curso o programado, que se pide aparte y va siempre arriba.
  Future<List<PassengerHistoryRow>> pending() async {
    final now = DateTime.now();
    final rows = <PassengerHistoryRow>[];
    final results = await Future.wait<Object?>([
      if (_wants('ride') || _wants('delivery'))
        service.myTrips(from: now.subtract(const Duration(days: 3)), limit: 40)
      else
        Future<Object?>.value(null),
      if (_wants('ride') || _wants('delivery'))
        service.myRideRequests(limit: 100)
      else
        Future<Object?>.value(null),
      if (_wants('delivery'))
        service.myDeliveries(
            from: now.subtract(const Duration(days: 14)), limit: 40)
      else
        Future<Object?>.value(null),
      if (_wants('restaurants') || _wants('markets'))
        _loadOrders()
      else
        Future<Object?>.value(null),
    ]);
    final linked = <String>{};
    final trips = results[0] as List<Map<String, dynamic>>?;
    for (final trip in trips ?? const <Map<String, dynamic>>[]) {
      final id = trip['ride_request_id']?.toString();
      if (id != null) linked.add(id);
      if (trip['passenger_id']?.toString() != service.userId) continue;
      if (_tripFinal.contains(trip['status']?.toString())) continue;
      final rr = trip['ride_requests'];
      final route =
          rr is Map ? Map<String, dynamic>.from(rr) : <String, dynamic>{};
      final svc = route['service_mode'] == 'parcel' ? 'delivery' : 'ride';
      if (!_wants(svc)) continue;
      final scheduled = route['scheduled_for'];
      rows.add(PassengerHistoryRow(
        service: svc,
        pending: true,
        sortDate: scheduled != null
            ? _hDate(scheduled)
            : _hDate(trip['created_at']),
        payload: _HistoryEntry(
          trip: true,
          data: Map<String, dynamic>.from(trip),
          route: route,
          sortDate: _hDate(trip['created_at']),
        ),
      ));
    }
    final rides = results[1] as List<Map<String, dynamic>>?;
    for (final ride in rides ?? const <Map<String, dynamic>>[]) {
      if (ride['scheduled_for'] == null) continue;
      final st = ride['status']?.toString();
      if (st == 'cancelled' || st == 'completed' || st == 'expired') continue;
      if (linked.contains(ride['id']?.toString())) continue;
      final svc = ride['service_mode'] == 'parcel' ? 'delivery' : 'ride';
      if (!_wants(svc)) continue;
      rows.add(PassengerHistoryRow(
        service: svc,
        pending: true,
        sortDate: _hDate(ride['scheduled_for']),
        payload: _HistoryEntry(
          trip: false,
          data: Map<String, dynamic>.from(ride),
          route: Map<String, dynamic>.from(ride),
          sortDate: _hDate(ride['created_at']),
        ),
      ));
    }
    final deliveries = results[2] as List<Map<String, dynamic>>?;
    for (final d in deliveries ?? const <Map<String, dynamic>>[]) {
      if (!_ownDelivery(d)) continue;
      final st = d['status']?.toString();
      if (st == 'delivered' || st == 'cancelled') continue;
      rows.add(PassengerHistoryRow(
        service: 'delivery',
        pending: true,
        sortDate: _hDate(d['created_at']),
        payload: _deliveryEntry(d),
      ));
    }
    final orders = results[3] as List<Map<String, dynamic>>?;
    for (final o in orders ?? const <Map<String, dynamic>>[]) {
      if (_orderFinal.contains(o['status']?.toString())) continue;
      if (!_wants(orderService(o))) continue;
      rows.add(PassengerHistoryRow(
        service: orderService(o),
        pending: true,
        sortDate: _hDate(o['created_at']),
        payload: o,
      ));
    }
    // En curso primero (lo más reciente arriba); después los programados, del
    // más próximo al más lejano.
    bool isScheduled(PassengerHistoryRow r) {
      final p = r.payload;
      return p is _HistoryEntry && p.route['scheduled_for'] != null;
    }

    rows.sort((a, b) {
      final sa = isScheduled(a), sb = isScheduled(b);
      if (sa != sb) return sa ? 1 : -1;
      return sa
          ? a.sortDate.compareTo(b.sortDate)
          : b.sortDate.compareTo(a.sortDate);
    });
    return rows;
  }
}

/// Historial único del pasajero.
class _PassengerHistoryView extends StatefulWidget {
  final ExpressService service;
  final String initialFilter;
  final Set<String>? activeServices;
  final void Function(Map<String, dynamic> route, bool reverse)?
      onStartTripFromHistory;

  const _PassengerHistoryView({
    required this.service,
    required this.initialFilter,
    required this.activeServices,
    required this.onStartTripFromHistory,
  });

  @override
  State<_PassengerHistoryView> createState() => _PassengerHistoryViewState();
}

class _PassengerHistoryViewState extends State<_PassengerHistoryView> {
  String _svc = 'all';
  int _gen = 0;
  bool _loadingFirst = true;
  Object? _firstError;
  bool _loadingMore = false;
  bool _moreFailed = false;
  bool _ended = false;
  List<PassengerHistoryRow> _pending = [];
  final List<PassengerHistoryRow> _past = [];
  PassengerHistoryMerger? _merger;
  late _PassengerHistoryData _data;
  final ScrollController _scroll = ScrollController();

  static const _allKeys = ['ride', 'delivery', 'restaurants', 'markets'];

  Set<String> get _active => widget.activeServices ?? _allKeys.toSet();

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    _start();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// Vuelve a pedir desde cero. Con un servicio elegido solo se piden los 10
  /// últimos de ese servicio (no se filtra en el teléfono).
  Future<void> _start() async {
    final gen = ++_gen;
    setState(() {
      _loadingFirst = true;
      _firstError = null;
      _loadingMore = false;
      _moreFailed = false;
      _ended = false;
      _pending = [];
      _past.clear();
    });
    final wanted = _svc == 'all' ? _active : {_svc}.intersection(_active);
    _data = _PassengerHistoryData(widget.service, wanted);
    final merger = PassengerHistoryMerger(_data.sourcesFor());
    _merger = merger;
    try {
      final results = await Future.wait<Object>([
        _data.pending(),
        merger.next(kPassengerHistoryBatch),
      ]);
      if (!mounted || gen != _gen) return;
      setState(() {
        _pending = results[0] as List<PassengerHistoryRow>;
        _past.addAll(results[1] as List<PassengerHistoryRow>);
        _ended = merger.done;
        _loadingFirst = false;
      });
    } catch (e) {
      if (!mounted || gen != _gen) return;
      setState(() {
        _firstError = e;
        _loadingFirst = false;
      });
    }
  }

  void _onScroll() {
    if (!_scroll.hasClients) return;
    final p = _scroll.position;
    if (p.pixels > p.maxScrollExtent - 260) _loadMore();
  }

  /// Pide los 10 siguientes. Nunca hay dos pedidos a la vez.
  Future<void> _loadMore() async {
    final merger = _merger;
    if (merger == null ||
        _loadingFirst ||
        _firstError != null ||
        _loadingMore ||
        _moreFailed ||
        _ended) {
      return;
    }
    final gen = _gen;
    setState(() => _loadingMore = true);
    try {
      final rows = await merger.next(kPassengerHistoryBatch);
      if (!mounted || gen != _gen) return;
      setState(() {
        _past.addAll(rows);
        _ended = merger.done;
        _loadingMore = false;
      });
    } catch (_) {
      if (!mounted || gen != _gen) return;
      // Se conserva lo ya cargado.
      setState(() {
        _loadingMore = false;
        _moreFailed = true;
      });
    }
  }

  void _retryMore() {
    setState(() => _moreFailed = false);
    _loadMore();
  }

  Future<void> _chooseService() async {
    final options = _historyServices
        .where((o) => o.$1 == 'all' || _active.contains(o.$1))
        .toList();
    final picked = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      barrierColor: const Color(0xFF111827).withValues(alpha: .45),
      isScrollControlled: true,
      builder: (sheetContext) => _HistoryServiceSheet(
        options: options,
        selected: _svc,
      ),
    );
    if (picked == null || picked == _svc || !mounted) return;
    _svc = picked;
    _start();
  }

  void _open(PassengerHistoryRow row) {
    final p = row.payload;
    if (p is _HistoryEntry) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ExpressTripDetailPage(
            service: widget.service,
            entry: p,
            driver: false,
            onStartTripFromHistory: widget.onStartTripFromHistory,
          ),
        ),
      );
    } else if (p is Map<String, dynamic>) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => MarketOrderDetailPage(
            service: widget.service,
            order: p,
          ),
        ),
      ).then((_) {
        // Al volver, el estado del pedido pudo cambiar.
        if (mounted) _start();
      });
    }
  }

  @override
  Widget build(BuildContext context) => _PassengerSkin(
        child: Builder(builder: _buildPage),
      );

  Widget _buildPage(BuildContext context) {
    final now = DateTime.now();
    final filtered = _svc != 'all';
    return Scaffold(
      backgroundColor: _hubBackground(context),
      appBar: AppBar(
        backgroundColor: _hubSurface(context),
        foregroundColor: _hubText(context),
        surfaceTintColor: _hubSurface(context),
        titleSpacing: 18,
        toolbarHeight: 56,
        title: Text(
          'Historial',
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w900,
            color: _hubText(context),
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Elegir servicio',
            onPressed: _chooseService,
            style: IconButton.styleFrom(
              backgroundColor: filtered
                  ? PassengerPalette.accentSoft(context)
                  : Colors.transparent,
              foregroundColor: filtered
                  ? PassengerPalette.accent(context)
                  : _hubText(context),
              fixedSize: const Size(44, 44),
            ),
            icon: const Icon(Icons.tune_rounded),
          ),
          IconButton(
            tooltip: 'Actualizar',
            onPressed: _start,
            style: IconButton.styleFrom(fixedSize: const Size(44, 44)),
            icon: const Icon(Icons.refresh_rounded),
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: _body(context, now, filtered),
    );
  }

  Widget _body(BuildContext context, DateTime now, bool filtered) {
    if (_loadingFirst) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_firstError != null) {
      return _HistoryFullError(onRetry: _start);
    }
    final children = <Widget>[];
    if (filtered) {
      children.add(Align(
        alignment: Alignment.centerLeft,
        child: Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Material(
            color: PassengerPalette.accentSoft(context),
            borderRadius: BorderRadius.circular(19),
            child: InkWell(
              borderRadius: BorderRadius.circular(19),
              onTap: () {
                _svc = 'all';
                _start();
              },
              child: Semantics(
                label: 'Quitar filtro',
                button: true,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 10, 0),
                  child: SizedBox(
                    height: 38,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _historyServices.firstWhere((o) => o.$1 == _svc).$2,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w900,
                            color: PassengerPalette.accent(context),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Icon(Icons.close_rounded,
                            size: 18, color: PassengerPalette.accent(context)),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ));
    }
    if (_pending.isEmpty && _past.isEmpty) {
      children.add(const _HubInfo(
        icon: Icons.history_rounded,
        title: 'Todavía no hay nada aquí',
        text: 'Tus viajes, envíos y pedidos aparecerán aquí.',
      ));
    }
    if (_pending.isNotEmpty) {
      children.addAll(_group('En curso y programados', _pending, now));
    }
    String? lastTitle;
    var block = <PassengerHistoryRow>[];
    void flush() {
      if (lastTitle != null && block.isNotEmpty) {
        children.addAll(_group(lastTitle!, block, now));
      }
      block = <PassengerHistoryRow>[];
    }

    for (final row in _past) {
      final title = passengerHistoryGroupTitle(row.sortDate, now);
      if (title != lastTitle) {
        flush();
        lastTitle = title;
      }
      block.add(row);
    }
    flush();
    if (_loadingMore) children.add(const _HistoryLoadingMore());
    if (_moreFailed) {
      children.add(_HistoryMoreError(onRetry: _retryMore));
    }
    if (_ended && !_loadingMore && !_moreFailed && _past.isNotEmpty) {
      children.add(const _HistoryEnd());
    }
    return RefreshIndicator(
      onRefresh: _start,
      child: ListView(
        controller: _scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, passengerBarClearance),
        children: children,
      ),
    );
  }

  List<Widget> _group(
    String title,
    List<PassengerHistoryRow> rows,
    DateTime now,
  ) =>
      [
        Padding(
          padding: const EdgeInsets.fromLTRB(2, 2, 2, 8),
          child: Text(
            title,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w900,
              color: _hubText(context),
            ),
          ),
        ),
        Container(
          margin: const EdgeInsets.only(bottom: 14),
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: _hubSurface(context),
            border: Border.all(color: _hubBorder(context)),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            children: [
              for (var i = 0; i < rows.length; i++) ...[
                if (i > 0) Divider(height: 1, color: _hubBorder(context)),
                _HistoryRowTile(
                  row: rows[i],
                  now: now,
                  onTap: () => _open(rows[i]),
                ),
              ],
            ],
          ),
        ),
      ];
}

/// Datos de texto de una fila, sacados de la fuente que corresponda.
class _HistoryRowText {
  final String title;
  final String sub;
  final String when;
  final String price;
  final String pill;
  final bool danger;
  final bool moto;
  const _HistoryRowText({
    required this.title,
    required this.sub,
    required this.when,
    required this.price,
    required this.pill,
    required this.danger,
    required this.moto,
  });
}

_HistoryRowText _historyRowText(
  BuildContext context,
  PassengerHistoryRow row,
  DateTime now,
) {
  final p = row.payload;
  if (p is _HistoryEntry) {
    final route = p.route;
    final status = p.data['status']?.toString();
    final cancelled = status == 'cancelled';
    final scheduled = route['scheduled_for'] != null && !cancelled &&
        status != 'completed';
    final parcel = row.service == 'delivery';
    final fare = p.trip
        ? p.data['final_fare'] ?? route['proposed_fare']
        : p.delivery
            ? route['customer_charge_amount'] ?? route['proposed_fare']
            : route['proposed_fare'];
    final currency = expressCurrencyCode(route['currency']);
    final dest = _hubRouteAddress(
      route,
      addressKey: 'destination_address',
      fallback: 'Resolviendo ubicación…',
    );
    final date = scheduled ? _hDate(route['scheduled_for']) : row.sortDate;
    final done = status == 'completed';
    return _HistoryRowText(
      title: parcel ? 'Envío' : _hubServiceLabel(route['category']),
      sub: 'A $dest',
      when: passengerHistoryWhen(date, now),
      price: cancelled ? '' : _hubFmt(context, fare, currency),
      pill: cancelled
          ? 'Cancelado'
          : scheduled
              ? 'Programado'
              : done
                  ? ''
                  : _hubStatusLabel(status),
      danger: cancelled,
      moto: route['category']?.toString().startsWith('motorcycle') == true,
    );
  }
  final order = p as Map<String, dynamic>;
  final status = order['status']?.toString() ?? 'pending';
  final cancelled = {'cancelled', 'canceled', 'rejected', 'refunded', 'expired'}
      .contains(status);
  final items = order['items'];
  var count = 0;
  if (items is List) {
    for (final it in items) {
      final q = it is Map ? it['quantity'] : null;
      count += (q is num ? q.toInt() : int.tryParse('$q')) ?? 1;
    }
  }
  final delivered = status == 'delivered';
  return _HistoryRowText(
    title: order['merchant_name']?.toString() ?? 'Express Delivery',
    sub: count == 1 ? '1 producto' : '$count productos',
    when: passengerHistoryWhen(row.sortDate, now),
    price: cancelled
        ? ''
        : _hubFmt(context, order['total_amount'], order['currency_code']),
    pill: cancelled
        ? 'Cancelado'
        : delivered
            ? ''
            : marketOrderStatusLabel(status),
    danger: cancelled,
    moto: false,
  );
}

class _HistoryRowTile extends StatelessWidget {
  final PassengerHistoryRow row;
  final DateTime now;
  final VoidCallback onTap;

  const _HistoryRowTile({
    required this.row,
    required this.now,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final t = _historyRowText(context, row, now);
    final accent = PassengerPalette.accent(context);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            _HistoryTile(icon: _historyIcon(row.service, moto: t.moto)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    t.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w900,
                      color: _hubText(context),
                    ),
                  ),
                  Text(
                    t.sub,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      height: 1.4,
                      color: _hubMutedText(context),
                    ),
                  ),
                  Text(
                    t.when,
                    style: TextStyle(
                      fontSize: 12.5,
                      height: 1.4,
                      color: _hubMutedText(context),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                if (t.price.isNotEmpty)
                  Text(
                    t.price,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w900,
                      color: _hubText(context),
                    ),
                  ),
                if (t.pill.isNotEmpty) ...[
                  const SizedBox(height: 5),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: t.danger
                          ? (_hubDarkMode(context)
                              ? const Color(0x33D92D20)
                              : PassengerPalette.redLight)
                          : PassengerPalette.accentSoft(context),
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Text(
                      t.pill,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w900,
                        color: t.danger ? PassengerPalette.red : accent,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Cuadro de 48 x 44 con el ícono del servicio.
class _HistoryTile extends StatelessWidget {
  final IconData icon;
  const _HistoryTile({required this.icon});

  @override
  Widget build(BuildContext context) => Container(
        width: 48,
        height: 44,
        decoration: BoxDecoration(
          color: _hubSoftSurface(context),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(icon, size: 24, color: PassengerPalette.accent(context)),
      );
}

/// Hoja «¿Qué quieres ver?».
class _HistoryServiceSheet extends StatelessWidget {
  final List<(String, String)> options;
  final String selected;
  const _HistoryServiceSheet({required this.options, required this.selected});

  @override
  Widget build(BuildContext context) {
    final accent = PassengerPalette.accent(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 22),
      decoration: BoxDecoration(
        color: PassengerPalette.surface(context),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 42,
                height: 4,
                margin: const EdgeInsets.only(bottom: 10),
                decoration: BoxDecoration(
                  color: PassengerPalette.fieldLine,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(6, 0, 6, 8),
              child: Text(
                '¿Qué quieres ver?',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w900,
                  color: PassengerPalette.text(context),
                ),
              ),
            ),
            for (final o in options)
              Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Material(
                  color: o.$1 == selected
                      ? PassengerPalette.accentSoft(context)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(16),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () => Navigator.pop(context, o.$1),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 62),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(8, 0, 10, 0),
                        child: Row(
                          children: [
                            _HistoryTile(icon: _historyIcon(o.$1)),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Text(
                                o.$2,
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: o.$1 == selected
                                      ? FontWeight.w900
                                      : FontWeight.w700,
                                  color: o.$1 == selected
                                      ? accent
                                      : PassengerPalette.text(context),
                                ),
                              ),
                            ),
                            if (o.$1 == selected)
                              Icon(Icons.check_rounded,
                                  size: 24, color: accent),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _HistoryFullError extends StatelessWidget {
  final VoidCallback onRetry;
  const _HistoryFullError({required this.onRetry});

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.error_outline_rounded,
                  size: 44, color: _hubText(context)),
              const SizedBox(height: 10),
              const Text(
                'No pudimos cargar esta sección.',
                style: TextStyle(fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 6),
              Text(
                'Intenta nuevamente.',
                style: TextStyle(color: _hubMutedText(context)),
              ),
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Reintentar'),
                style: FilledButton.styleFrom(
                  backgroundColor: PassengerPalette.blue,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(0, 44),
                  shape: const StadiumBorder(),
                ),
              ),
            ],
          ),
        ),
      );
}

class _HistoryMoreError extends StatelessWidget {
  final VoidCallback onRetry;
  const _HistoryMoreError({required this.onRetry});

  @override
  Widget build(BuildContext context) => Column(
        children: [
          Text(
            'No pudimos cargar más.',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: _hubMutedText(context),
            ),
          ),
          const SizedBox(height: 10),
          FilledButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: const Text('Reintentar'),
            style: FilledButton.styleFrom(
              backgroundColor: PassengerPalette.blue,
              foregroundColor: Colors.white,
              minimumSize: const Size(0, 44),
              shape: const StadiumBorder(),
            ),
          ),
        ],
      );
}

/// Filas grises y «Cargando más…» mientras llega la siguiente tanda.
class _HistoryLoadingMore extends StatelessWidget {
  const _HistoryLoadingMore();

  @override
  Widget build(BuildContext context) {
    Widget bar(double w) => Container(
          height: 11,
          width: w,
          decoration: BoxDecoration(
            color: _hubBorder(context),
            borderRadius: BorderRadius.circular(6),
          ),
        );
    Widget skeleton() => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 44,
                decoration: BoxDecoration(
                  color: _hubSoftSurface(context),
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    bar(110),
                    const SizedBox(height: 8),
                    bar(150),
                    const SizedBox(height: 8),
                    bar(66),
                  ],
                ),
              ),
              bar(52),
            ],
          ),
        );
    return Column(
      children: [
        Container(
          margin: const EdgeInsets.only(bottom: 12),
          decoration: BoxDecoration(
            color: _hubSurface(context),
            border: Border.all(color: _hubBorder(context)),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            children: [
              skeleton(),
              Divider(height: 1, color: _hubBorder(context)),
              skeleton(),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              const SizedBox(width: 10),
              Flexible(
                child: Text(
                  'Cargando más…',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: _hubMutedText(context),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _HistoryEnd extends StatelessWidget {
  const _HistoryEnd();

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.check_circle_rounded,
                size: 20, color: PassengerPalette.green),
            const SizedBox(width: 10),
            Flexible(
              child: Text(
                'Ya viste todo tu historial',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: _hubMutedText(context),
                ),
              ),
            ),
          ],
        ),
      );
}
