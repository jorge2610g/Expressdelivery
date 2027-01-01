part of 'express_account_pages.dart';

// Historial, detalle, ganancias y billetera del conductor
// (docs/maquetas/flujo-conductor, pantallas 5, 6 y 7).

double _money(Object? value) => expressMoneyDouble(value) ?? 0;

/// Lo que gana el conductor por un viaje: lo que paga el pasajero más lo que
/// Express acredita por el cupón. Con cupón parcial `final_fare` ya viene sin
/// el descuento; en un viaje gratis trae la tarifa completa. Es la misma cuenta
/// que `my_driver_daily_income`.
double driverTripEarned(Map<String, dynamic> trip) {
  final route = trip['ride_requests'];
  final fare = expressMoneyDouble(trip['final_fare']) ??
      (route is Map ? _money(route['proposed_fare']) : 0);
  final credit = _money(trip['promotion_credit_amount']);
  if (credit <= 0) return fare;
  return max(
      fare,
      _money(trip['passenger_due_amount']) +
          credit +
          _money(trip['wallet_paid_amount']));
}

/// Un servicio terminado del conductor, venga de viajes o de entregas.
class DriverRecord {
  /// 'ride', 'parcel', 'restaurants' o 'markets'.
  final String service;
  final Map<String, dynamic> data;
  final Map<String, dynamic> route;

  /// Viaje (tabla de viajes) o entrega.
  final bool trip;
  final DateTime created;
  final DateTime when;
  final double amount;
  final String currency;
  String? name;

  DriverRecord({
    required this.service,
    required this.data,
    required this.route,
    required this.trip,
    required this.created,
    required this.when,
    required this.amount,
    required this.currency,
    this.name,
  });

  String get id => data['id']?.toString() ?? '';
  bool get cancelled => data['status'] == 'cancelled';
  bool get market => service == 'restaurants' || service == 'markets';
  bool get withCoupon => _money(data['promotion_credit_amount']) > 0;

  IconData get icon => switch (service) {
        'parcel' => Icons.inventory_2_rounded,
        'restaurants' => Icons.storefront_rounded,
        'markets' => Icons.shopping_basket_rounded,
        _ => route['category']?.toString().startsWith('motorcycle') == true
            ? Icons.two_wheeler_rounded
            : Icons.directions_car_rounded,
      };

  String get title {
    final kind = switch (service) {
      'parcel' => 'Envío',
      'restaurants' => 'Restaurante',
      'markets' => 'Súper',
      _ => 'Viaje',
    };
    final who = name?.trim() ?? '';
    return who.isEmpty ? kind : '$kind · $who';
  }

  /// Viaje terminado de [driverId]; null si no es suyo o sigue en curso.
  static DriverRecord? fromTrip(Map<String, dynamic> trip, String driverId) {
    if (trip['driver_id']?.toString() != driverId) return null;
    if (!_tripFinal.contains(trip['status']?.toString())) return null;
    final raw = trip['ride_requests'];
    final route =
        raw is Map ? Map<String, dynamic>.from(raw) : <String, dynamic>{};
    final parcel = route['service_mode'] == 'parcel';
    final sender = route['parcel_sender_name']?.toString().trim() ?? '';
    return DriverRecord(
      service: parcel ? 'parcel' : 'ride',
      data: Map<String, dynamic>.from(trip),
      route: route,
      trip: true,
      created: _hDate(trip['created_at']),
      when: _hDate(trip['completed_at'] ?? trip['created_at']),
      amount: driverTripEarned(trip),
      currency: expressCurrencyCode(route['currency']),
      name: parcel && sender.isNotEmpty ? sender : null,
    );
  }

  /// Entrega terminada de [driverId]: envío antiguo o pedido de un local.
  static DriverRecord? fromDelivery(
    Map<String, dynamic> delivery,
    String driverId, {
    String? category,
    String? merchant,
  }) {
    if (delivery['courier_id']?.toString() != driverId) return null;
    final status = delivery['status']?.toString();
    if (status != 'delivered' && status != 'cancelled') return null;
    final order = delivery['marketplace_order_id'] != null;
    final sender = delivery['sender_name']?.toString().trim() ?? '';
    return DriverRecord(
      service: !order
          ? 'parcel'
          : category == 'markets'
              ? 'markets'
              : 'restaurants',
      data: Map<String, dynamic>.from(delivery)
        ..['status'] = status == 'delivered' ? 'completed' : status,
      route: Map<String, dynamic>.from(delivery)
        ..['destination_address'] = delivery['dropoff_address']
        ..['destination_latitude'] = delivery['dropoff_latitude']
        ..['destination_longitude'] = delivery['dropoff_longitude'],
      trip: false,
      created: _hDate(delivery['created_at']),
      when: _hDate(delivery['completed_at'] ?? delivery['created_at']),
      amount: _money(
          delivery['proposed_fare'] ?? delivery['customer_charge_amount']),
      currency: expressCurrencyCode(delivery['currency']),
      name: order ? merchant : (sender.isEmpty ? null : sender),
    );
  }
}

/// Desde cuándo cuenta un período: 'today', 'week', 'month' o null (todo).
DateTime? driverPeriodStart(String period, DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  return switch (period) {
    'today' => today,
    'week' => DateTime(now.year, now.month, now.day - (today.weekday - 1)),
    'month' => DateTime(now.year, now.month),
    _ => null,
  };
}

/// Lee los servicios del conductor con las consultas de siempre.
class DriverRecordsLoader {
  final ExpressService service;
  final Map<String, String> _names = {};
  DriverRecordsLoader(this.service);

  Future<List<DriverRecord>> deliveries(
      List<Map<String, dynamic>> raw) async {
    final mine = raw
        .where((d) =>
            d['channel']?.toString() == service.runtimeChannel &&
            d['courier_id']?.toString() == service.userId)
        .toList();
    final ids = [
      for (final d in mine)
        if (d['marketplace_order_id'] != null) d['id'].toString(),
    ];
    final categories = <String, String>{};
    final info = <String, Map<String, dynamic>>{};
    // El servidor responde hasta 60 entregas por consulta.
    for (var i = 0; i < ids.length; i += 60) {
      final part = ids.sublist(i, min(i + 60, ids.length));
      final (c, m) = await (
        service.deliveryMerchantCategories(part),
        service.restaurantOrderInfo(part),
      ).wait;
      categories.addAll(c);
      info.addAll(m);
    }
    return [
      for (final d in mine)
        if (DriverRecord.fromDelivery(
          d,
          service.userId,
          category: categories[d['id'].toString()],
          merchant: info[d['id'].toString()]?['merchant_name']?.toString(),
        )
            case final record?)
          record,
    ];
  }

  List<DriverRecord> trips(List<Map<String, dynamic>> raw) => [
        for (final t in raw)
          if (DriverRecord.fromTrip(t, service.userId) case final record?)
            record,
      ];

  static String _otherId(DriverRecord r) =>
      (r.trip ? r.data['passenger_id'] : r.data['customer_id'])?.toString() ??
      '';

  /// Completa el nombre del pasajero o remitente de lo que se va a mostrar.
  Future<void> fillNames(Iterable<DriverRecord> records) async {
    final missing = records.where((r) => r.name == null && !r.market).toList();
    final ids = {
      for (final r in missing)
        if (_otherId(r).isNotEmpty && !_names.containsKey(_otherId(r)))
          _otherId(r),
    };
    if (ids.isNotEmpty) _names.addAll(await service.userNames(ids.toList()));
    for (final r in missing) {
      r.name = _names[_otherId(r)];
    }
  }
}

/// Filtro del historial del conductor.
class DriverHistoryFilter {
  final String service;

  /// 'all', 'completed' o 'cancelled'.
  final String status;

  /// 'all', 'today', 'week' o 'month'.
  final String period;
  const DriverHistoryFilter({
    this.service = 'all',
    this.status = 'all',
    this.period = 'all',
  });

  bool get isActive =>
      service != 'all' || status != 'all' || period != 'all';

  DriverHistoryFilter copy({String? service, String? status, String? period}) =>
      DriverHistoryFilter(
        service: service ?? this.service,
        status: status ?? this.status,
        period: period ?? this.period,
      );

  bool matches(DriverRecord r, DateTime now) {
    if (service != 'all' && r.service != service) return false;
    if (!historyFilterMatches(status, r.data, r.route)) return false;
    final from = driverPeriodStart(period, now);
    return from == null || !r.when.isBefore(from);
  }
}

const List<(String, String, IconData)> _driverServices = [
  ('ride', 'Viajes', Icons.two_wheeler_rounded),
  ('parcel', 'Envíos', Icons.inventory_2_rounded),
  ('restaurants', 'Restaurante', Icons.storefront_rounded),
  ('markets', 'Súper', Icons.shopping_basket_rounded),
];

/// ¿Está activo en la ciudad? [active] null = no se pudo consultar: no se
/// esconde ningún trabajo ya hecho.
bool driverServiceShown(String service, Set<String>? active) =>
    service == 'ride' ||
    active == null ||
    active.contains(service == 'parcel' ? 'parcel' : 'market');

String driverHistoryGroup(DateTime date, DateTime now) {
  final day = DateTime(date.year, date.month, date.day);
  if (day == DateTime(now.year, now.month, now.day - 1)) return 'Ayer';
  return passengerHistoryGroupTitle(date, now);
}

String driverHistoryWhen(DateTime date, DateTime now) {
  final text = passengerHistoryWhen(date, now);
  return driverHistoryGroup(date, now) == 'Ayer'
      ? 'Ayer ${text.split(' ').last}'
      : text;
}

class _DriverHistoryPage extends StatefulWidget {
  final ExpressService service;
  final DriverHistoryFilter? filter;
  const _DriverHistoryPage({required this.service, this.filter});

  @override
  State<_DriverHistoryPage> createState() => _DriverHistoryPageState();
}

class _DriverHistoryPageState extends State<_DriverHistoryPage> {
  final _scroll = ScrollController();
  late final DriverRecordsLoader _loader = DriverRecordsLoader(widget.service);
  late DriverHistoryFilter _filter =
      widget.filter ?? const DriverHistoryFilter();
  late PassengerHistoryMerger _merger;
  Set<String>? _active = const {};
  final Set<String> _seen = {};
  final List<DriverRecord> _rows = [];
  int _gen = 0;
  bool _loading = true;
  bool _loadingMore = false;
  bool _moreFailed = false;
  bool _ended = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    _start();
  }

  @override
  void didUpdateWidget(_DriverHistoryPage old) {
    super.didUpdateWidget(old);
    // «Por servicio» de Ganancias abre el historial ya filtrado.
    if (widget.filter != null && !identical(old.filter, widget.filter)) {
      _filter = widget.filter!;
      _start();
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// Los viajes programados se crean antes de hacerse: se pide una semana más
  /// atrás y el período se comprueba con la fecha en que terminó.
  DateTime? get _from => driverPeriodStart(_filter.period, DateTime.now())
      ?.subtract(const Duration(days: 7));

  PassengerHistoryPage _page(
    List<Map<String, dynamic>> raw,
    List<DriverRecord> records,
  ) {
    final now = DateTime.now();
    DateTime? oldest;
    for (final row in raw) {
      final created = _hDate(row['created_at']);
      if (oldest == null || created.isBefore(oldest)) oldest = created;
    }
    _seen.addAll(records.map((r) => r.service));
    return PassengerHistoryPage(
      rawCount: raw.length,
      oldest: oldest,
      rows: [
        for (final r in records)
          if (driverServiceShown(r.service, _active) && _filter.matches(r, now))
            PassengerHistoryRow(
                service: r.service, sortDate: r.created, payload: r),
      ],
    );
  }

  List<PassengerHistorySource> _sources() {
    const size = kPassengerHistoryBatch * 2;
    final market =
        _filter.service == 'restaurants' || _filter.service == 'markets';
    return [
      if (!market)
        PassengerHistorySource((before) async {
          final raw = await widget.service
              .myTrips(from: _from, to: before, limit: size);
          return _page(raw, _loader.trips(raw));
        }, pageSize: size),
      if (_filter.service != 'ride')
        PassengerHistorySource((before) async {
          final List<Map<String, dynamic>> raw;
          try {
            raw = await widget.service
                .myDeliveries(from: _from, to: before, limit: size);
          } catch (_) {
            // Un fallo en las entregas no esconde los viajes del conductor.
            if (market) rethrow;
            return const PassengerHistoryPage(
                rows: [], rawCount: 0, oldest: null);
          }
          return _page(raw, await _loader.deliveries(raw));
        }, pageSize: size),
    ];
  }

  Future<List<DriverRecord>> _next() async {
    final rows = await _merger.next(kPassengerHistoryBatch);
    final records = [for (final r in rows) r.payload as DriverRecord];
    await _loader.fillNames(records);
    return records;
  }

  Future<void> _start() async {
    final gen = ++_gen;
    setState(() {
      _loading = true;
      _failed = _loadingMore = _moreFailed = _ended = false;
    });
    try {
      final active = await widget.service.driverActiveServices();
      if (!mounted || gen != _gen) return;
      _active = active;
      _merger = PassengerHistoryMerger(_sources());
      final rows = await _next();
      if (!mounted || gen != _gen) return;
      setState(() {
        _rows
          ..clear()
          ..addAll(rows);
        _sort();
        _ended = _merger.done;
        _loading = false;
      });
    } catch (_) {
      if (!mounted || gen != _gen) return;
      setState(() {
        _failed = true;
        _loading = false;
      });
    }
  }

  void _sort() => _rows.sort((a, b) => b.when.compareTo(a.when));

  void _onScroll() {
    if (!_scroll.hasClients) return;
    final p = _scroll.position;
    if (p.pixels > p.maxScrollExtent - 260) _more();
  }

  Future<void> _more() async {
    if (_loading || _failed || _loadingMore || _moreFailed || _ended) return;
    final gen = _gen;
    setState(() => _loadingMore = true);
    try {
      final rows = await _next();
      if (!mounted || gen != _gen) return;
      setState(() {
        _rows.addAll(rows);
        _sort();
        _ended = _merger.done;
        _loadingMore = false;
      });
    } catch (_) {
      if (!mounted || gen != _gen) return;
      setState(() {
        _loadingMore = false;
        _moreFailed = true;
      });
    }
  }

  List<(String, String, IconData)> get _options => [
        for (final o in _driverServices)
          if (driverServiceShown(o.$1, _active) &&
              // Restaurante y Súper comparten permiso: se nombran al tenerlos.
              (o.$1 == 'ride' ||
                  _seen.contains(o.$1) ||
                  (o.$1 == 'parcel' && _active != null)))
            o,
      ];

  Future<void> _openFilter() async {
    final options = _options;
    final next = await showDriverSheet<DriverHistoryFilter>(
      context,
      builder: (_) => [
        _DriverFilterForm(filter: _filter, services: options),
      ],
    );
    if (next == null || !mounted) return;
    _filter = next;
    _start();
  }

  void _clear() {
    _filter = const DriverHistoryFilter();
    _start();
  }

  void _open(DriverRecord record) => Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) =>
              DriverRecordDetailPage(service: widget.service, record: record),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final groups = <String, List<DriverRecord>>{};
    for (final r in _rows) {
      groups.putIfAbsent(driverHistoryGroup(r.when, now), () => []).add(r);
    }
    return DriverPage(
      title: 'Historial',
      controller: _scroll,
      onRefresh: _start,
      actions: [
        DriverPageAction(Icons.tune_rounded, 'Filtrar', _openFilter,
            active: _filter.isActive),
        DriverPageAction(Icons.refresh_rounded, 'Actualizar', _start),
      ],
      body: _loading
          ? const ExpressSkeleton(ExpressSkeletonKind.list,
              padding: EdgeInsets.fromLTRB(14, 14, 14, passengerBarClearance))
          : null,
      children: [
        if (_failed)
          DriverBanner(
            tone: DriverTone.bad,
            icon: Icons.cloud_off_rounded,
            title: 'No se pudo cargar tu historial',
            text: 'Revisa tu conexión e inténtalo de nuevo.',
            action: 'Reintentar',
            onAction: _start,
          )
        else ...[
          if (_filter.isActive)
            DriverSheetCard(children: [
              DriverRow(
                icon: Icons.filter_list_rounded,
                plain: true,
                title: !_ended
                    ? 'Servicios con tu filtro'
                    : _rows.length == 1
                        ? '1 servicio con tu filtro'
                        : '${_rows.length} servicios con tu filtro',
                chip: 'Quitar filtro',
                chipTone: DriverTone.blue,
                onTap: _clear,
              ),
            ]),
          if (_rows.isEmpty)
            const DriverBadgeMessage(
              icon: Icons.history_rounded,
              title: 'Todavía no hay servicios aquí',
              text: 'Tus servicios completados o cancelados aparecerán en '
                  'esta lista.',
            ),
          for (final group in groups.entries) ...[
            DriverHeading(group.key),
            DriverSheetCard(children: [
              for (final r in group.value)
                DriverRecordRow(record: r, now: now, onTap: () => _open(r)),
            ]),
          ],
          if (_loadingMore) const _HistoryLoadingMore(),
          if (_moreFailed)
            _HistoryMoreError(onRetry: () {
              setState(() => _moreFailed = false);
              _more();
            }),
          if (_ended && _rows.isNotEmpty)
            const DriverText('No hay más servicios.'),
        ],
      ],
    );
  }
}

class DriverRecordRow extends StatefulWidget {
  final DriverRecord record;
  final DateTime now;
  final VoidCallback onTap;
  final bool chips;
  const DriverRecordRow({
    super.key,
    required this.record,
    required this.now,
    required this.onTap,
    this.chips = true,
  });

  @override
  State<DriverRecordRow> createState() => _DriverRecordRowState();
}

class _DriverRecordRowState extends State<DriverRecordRow> {
  @override
  void initState() {
    super.initState();
    _resolve();
  }

  @override
  void didUpdateWidget(DriverRecordRow old) {
    super.didUpdateWidget(old);
    if (!identical(old.record, widget.record)) _resolve();
  }

  Future<void> _resolve() async {
    final changed = await _hubResolveRouteAddresses(widget.record.route);
    if (changed && mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.record;
    final to = _hubRouteAddress(r.route,
        addressKey: 'destination_address', fallback: 'Resolviendo ubicación…');
    return DriverRow(
      icon: r.icon,
      tone: r.cancelled ? DriverTone.off : DriverTone.blue,
      title: r.title,
      subtitle: rideIsAgreed(r.route) ? to : 'A $to',
      subtitle2: driverHistoryWhen(r.when, widget.now),
      value: r.cancelled || rideIsAgreed(r.route)
          ? null
          : driverMoney(r.amount, r.currency),
      chip: !widget.chips
          ? null
          : r.cancelled
              ? 'Cancelado'
              : r.withCoupon
                  ? 'Con cupón'
                  : null,
      chipTone: r.cancelled ? DriverTone.bad : DriverTone.ok,
      onTap: widget.onTap,
    );
  }
}

class _DriverFilterForm extends StatefulWidget {
  final DriverHistoryFilter filter;
  final List<(String, String, IconData)> services;
  const _DriverFilterForm({required this.filter, required this.services});

  @override
  State<_DriverFilterForm> createState() => _DriverFilterFormState();
}

class _DriverFilterFormState extends State<_DriverFilterForm> {
  late DriverHistoryFilter f = widget.filter;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const DriverSheetTitle('Filtrar'),
          // Con un solo servicio activo no se nombra ninguno.
          if (widget.services.length > 1) ...[
            const SizedBox(height: 10),
            const DriverHeading('Servicio'),
            const SizedBox(height: 10),
            DriverSheetCard(children: [
              for (final (key, label, icon) in [
                ('all', 'Todos', Icons.apps_rounded),
                ...widget.services,
              ])
                DriverRow(
                  icon: icon,
                  plain: true,
                  title: label,
                  selected: f.service == key,
                  chip: f.service == key ? 'Elegido' : null,
                  chipTone: DriverTone.blue,
                  onTap: () => setState(() => f = f.copy(service: key)),
                ),
            ]),
          ],
          const SizedBox(height: 12),
          const DriverHeading('Estado'),
          const SizedBox(height: 10),
          DriverSegments<String>(
            options: const [
              ('all', 'Todos'),
              ('completed', 'Completados'),
              ('cancelled', 'Cancelados'),
            ],
            value: f.status,
            onChanged: (v) => setState(() => f = f.copy(status: v)),
          ),
          const SizedBox(height: 12),
          const DriverHeading('Período'),
          const SizedBox(height: 10),
          DriverSegments<String>(
            options: const [
              ('all', 'Todo'),
              ('today', 'Hoy'),
              ('week', 'Semana'),
              ('month', 'Mes'),
            ],
            value: f.period,
            onChanged: (v) => setState(() => f = f.copy(period: v)),
          ),
          const SizedBox(height: 16),
          DriverSheetButton(
            label: 'Ver servicios',
            onPressed: () => Navigator.pop(context, f),
          ),
        ],
      );
}

/// Al terminar un viaje con comisión muestra el desglose (13i).
/// false si no corresponde: todo sigue como antes.
Future<bool> openDriverTripSummary(
    BuildContext context, ExpressService service, String tripId) async {
  try {
    final payments = await service.myPayments();
    if (!payments.any((p) =>
        p['trip_id']?.toString() == tripId &&
        _money(p['commission_amount']) > 0)) {
      return false;
    }
    final rows = await service.myTrips(limit: 10);
    final found = DriverRecordsLoader(service)
        .trips(rows)
        .where((r) => r.id == tripId && !r.cancelled);
    if (found.isEmpty || !context.mounted) return false;
    final record = found.first;
    await Navigator.push<void>(
      context,
      MaterialPageRoute<void>(
        builder: (_) => DriverRecordDetailPage(
            service: service, record: record, finished: true),
      ),
    );
    return true;
  } catch (_) {
    return false;
  }
}

/// Detalle de un servicio del conductor.
class DriverRecordDetailPage extends StatefulWidget {
  final ExpressService service;
  final DriverRecord record;

  /// Recién terminado: «Viaje terminado» con «Ver mi billetera».
  final bool finished;
  const DriverRecordDetailPage({
    super.key,
    required this.service,
    required this.record,
    this.finished = false,
  });

  @override
  State<DriverRecordDetailPage> createState() => _DriverRecordDetailPageState();
}

class _DriverRecordDetailPageState extends State<DriverRecordDetailPage> {
  Map<String, dynamic>? payment;
  List<LatLng> road = const [];
  ZoneExtraTrip? extra;

  /// Viaje que pagó comisión.
  bool get _charged =>
      r.trip &&
      !r.cancelled &&
      !r.market &&
      _money(payment?['commission_amount']) > 0;

  DriverRecord get r => widget.record;

  LatLng? _point(String kind) {
    final lat = _hubDouble(r.route['${kind}_latitude']);
    final lng = _hubDouble(r.route['${kind}_longitude']);
    return lat == null || lng == null ? null : LatLng(lat, lng);
  }

  @override
  void initState() {
    super.initState();
    _loadRoad();
    _loadPayment();
    _hubResolveRouteAddresses(r.route).then((changed) {
      if (changed && mounted) setState(() {});
    });
  }

  Future<void> _loadRoad() async {
    final from = _point('pickup');
    final to = _point('destination');
    if (from == null || to == null) return;
    final resolved = await ExpressMapProvider.drivingRoute(from: from, to: to);
    if (mounted) setState(() => road = resolved.points);
  }

  Future<void> _loadPayment() async {
    try {
      final rows = await widget.service.myPayments();
      final key = r.trip ? 'trip_id' : 'delivery_id';
      for (final row in rows) {
        if (row[key]?.toString() == r.id) {
          if (mounted) setState(() => payment = row);
          if (mounted && _charged) await _loadExtra();
          return;
        }
      }
    } catch (_) {
      // Sin el pago se muestra la tarifa del servicio, como siempre.
    }
  }

  Future<void> _loadExtra() async {
    try {
      final found =
          ZoneExtraTrip.parse(await widget.service.driverZoneExtraTrip(r.id));
      if (mounted && found != null && found.counts) {
        setState(() => extra = found);
      }
    } catch (_) {
      // Sin el adicional se muestra el resto del desglose.
    }
  }

  /// « · Precio fijo» u « · Ofertado», solo si el viaje lo dice.
  String get _modeSuffix => switch (r.route['pricing_mode']) {
        'fixed' => ' · Precio fijo',
        'offer' || 'driver_offer' => ' · Ofertado',
        _ => '',
      };

  /// Los montos salen del pago y del viaje: aquí solo se ordenan.
  List<(String, String, DriverValue)> _chargedRows() {
    String m(Object? v) => driverMoney(v, payment?['currency'] ?? r.currency);
    var coupon = _money(r.data['promotion_credit_amount']);
    if (coupon <= 0) coupon = _money(r.route['benefit_discount_amount']);
    final finalFare =
        expressMoneyDouble(r.data['final_fare']) ?? r.amount;
    final value = r.route['benefit_original_fare'] != null
        ? finalFare + coupon
        : finalFare;
    final commission = _money(payment?['commission_amount']);
    final percent = _money(payment?['commission_percent']);
    final net = expressMoneyDouble(payment?['driver_net_amount']) ??
        value - coupon - commission;
    final bonus = extra?.amount ?? 0;
    final zone = extra?.zoneName ?? '';
    return [
      ('Valor del viaje', m(value), DriverValue.normal),
      ('El pasajero te paga', m(value - coupon), DriverValue.normal),
      if (coupon > 0) ('Express te pone', m(coupon), DriverValue.normal),
      if (bonus > 0)
        (
          zone.isEmpty ? 'Adicional' : 'Adicional $zone',
          '+ ${m(bonus)}',
          DriverValue.normal
        ),
      (
        percent > 0
            ? 'Comisión Express ${driverPercent(percent)} %'
            : 'Comisión Express',
        m(-commission),
        DriverValue.normal
      ),
      ('Te queda', m(net + coupon + bonus), DriverValue.total),
    ];
  }

  List<(String, String, DriverValue)> _moneyRows() {
    String m(Object? v) => driverMoney(v, payment?['currency'] ?? r.currency);
    final label = r.market
        ? 'Pago por el envío'
        : r.withCoupon
            ? 'Tarifa del viaje'
            : 'Tarifa';
    if (r.cancelled) {
      final reason = (r.data['cancellation_reason'] ??
              r.route['cancellation_reason'])
          ?.toString()
          .trim();
      return [
        (label, m(r.amount), DriverValue.normal),
        (
          'Motivo de cancelación',
          reason == null || reason.isEmpty ? 'Sin motivo registrado' : reason,
          DriverValue.danger
        ),
      ];
    }
    final commission = payment?['commission_amount'];
    final net = expressMoneyDouble(payment?['driver_net_amount']);
    final credit = _money(r.data['promotion_credit_amount']);
    return [
      (label, m(r.amount), DriverValue.normal),
      if (commission != null)
        (
          'Comisión Express',
          m(_money(commission) == 0 ? 0 : -_money(commission)),
          DriverValue.normal
        ),
      if (credit > 0) ...[
        if (net != null) ('Cobrado al pasajero', m(net), DriverValue.normal),
        (
          'Cupón acreditado en tu billetera',
          '+ ${m(credit)}',
          DriverValue.normal
        ),
      ],
      if (net != null)
        (
          credit > 0 ? 'Ganancia total' : 'Ganancia neta',
          m(net + credit),
          DriverValue.total
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final compact = r.id.replaceAll('-', '');
    final code = compact.isEmpty
        ? '—'
        : compact.substring(0, min(8, compact.length)).toUpperCase();
    final a = _point('pickup');
    final b = _point('destination');
    final distance = _hubDouble(r.route['route_distance_km']);
    final duration = r.route['route_duration_minutes'];
    final parcel = r.service == 'parcel';
    String address(String key) => _hubRouteAddress(r.route,
        addressKey: key, fallback: 'Resolviendo ubicación…');
    return DriverPage(
      title: widget.finished
          ? 'Viaje terminado'
          : parcel
              ? 'Detalle del envío'
              : r.market
                  ? 'Detalle del pedido'
                  : 'Detalle del viaje',
      tabBar: false,
      children: [
        DriverBanner(
          tone: r.cancelled ? DriverTone.bad : DriverTone.ok,
          icon:
              r.cancelled ? Icons.cancel_rounded : Icons.check_circle_rounded,
          title: r.cancelled ? 'Cancelado' : 'Completado',
          text: '${driverHistoryWhen(r.when, DateTime.now())}'
              '${_charged ? _modeSuffix : ''}',
        ),
        if (a != null && b != null) _DriverRecordMap(a: a, b: b, road: road),
        DriverSheetCard(children: [
          DriverRow(
            icon: Icons.my_location_rounded,
            plain: true,
            title: address('pickup_address'),
            subtitle: 'Origen',
          ),
          if (!rideIsAgreed(r.route))
            DriverRow(
              icon: Icons.location_on_rounded,
              plain: true,
              title: address('destination_address'),
              subtitle: 'Destino',
            ),
        ]),
        // «Pedir sin destino»: no hay montos que mostrar.
        if (!rideIsAgreed(r.route))
          DriverValues(_charged ? _chargedRows() : _moneyRows()),
        if (widget.finished)
          DriverSheetButton(
            label: 'Ver mi billetera',
            onPressed: () => Navigator.pushReplacement(
              context,
              MaterialPageRoute(
                builder: (_) =>
                    ExpressWalletPage(service: widget.service, driver: true),
              ),
            ),
          )
        else ...[
          DriverValues([
            (
              parcel
                  ? 'Código de envío'
                  : r.market
                      ? 'Código de pedido'
                      : 'Código de viaje',
              code,
              DriverValue.normal
            ),
            if ((r.name ?? '').isNotEmpty)
              (
                parcel ? 'Remitente' : (r.market ? 'Local' : 'Pasajero'),
                r.name!,
                DriverValue.normal
              ),
            if (distance != null)
              (
                'Distancia',
                '${distance.toStringAsFixed(1).replaceAll('.', ',')} km',
                DriverValue.normal
              ),
            if (duration != null)
              ('Duración estimada', '$duration min', DriverValue.normal),
            (
              'Método de pago',
              _hubPaymentLabel(payment?['method'] ?? r.route['payment_method']),
              DriverValue.normal
            ),
          ]),
          DriverSheetButton(
            label: 'Soporte',
            outlined: true,
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => ExpressCenterPage(service: widget.service),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _DriverRecordMap extends StatelessWidget {
  final LatLng a;
  final LatLng b;
  final List<LatLng> road;
  const _DriverRecordMap({
    required this.a,
    required this.b,
    required this.road,
  });

  @override
  Widget build(BuildContext context) {
    final points = road.length > 1 ? road : [a, b];
    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: SizedBox(
        height: 190,
        child: FlutterMap(
          // Al llegar la ruta por calles se vuelve a encuadrar.
          key: ValueKey(road.length),
          options: MapOptions(
            initialCameraFit: CameraFit.coordinates(
              coordinates: [a, b, ...points],
              padding: const EdgeInsets.fromLTRB(40, 56, 40, 28),
              maxZoom: 16.5,
            ),
            interactionOptions: const InteractionOptions(
              flags: InteractiveFlag.pinchZoom | InteractiveFlag.drag,
            ),
          ),
          children: [
            const ExpressBaseTileLayer(),
            const ExpressMapAttribution(),
            PolylineLayer(polylines: [
              Polyline(
                points: points,
                strokeWidth: 5,
                color: PassengerPalette.blue,
                borderStrokeWidth: 2,
                borderColor: Colors.white,
              ),
            ]),
            MarkerLayer(rotate: true, markers: [
              for (final (point, label, color) in [
                (a, 'A', PassengerPalette.blue),
                (b, 'B', PassengerPalette.blueDark),
              ])
                mapPointMarker(
                  point: point,
                  width: 44,
                  height: 44,
                  color: color,
                  label: label,
                  classic: _DetailMapPin(
                      icon: Icons.location_on_rounded, color: color),
                ),
            ]),
          ],
        ),
      ),
    );
  }
}

/// Una barra del gráfico de ganancias.
class DriverEarningsBar {
  /// Bajo la barra («14», «Mar», «21-27», «Dic»).
  final String label;

  /// Completo, al tocarla («14 a 16 h», «Martes 22»).
  final String name;
  final double amount;
  const DriverEarningsBar(this.label, this.name, this.amount);
}

const _monthNames = [
  'enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', //
  'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre',
];
const _dayNames = [
  'Lunes', 'Martes', 'Miércoles', 'Jueves', 'Viernes', 'Sábado', 'Domingo', //
];

/// Barras del período y cuál es la de ahora: hoy cada 2 horas, la semana por
/// día, el mes por semana y «Todo» por mes (hasta 12).
({List<DriverEarningsBar> bars, int current}) driverEarningsBars(
  String period,
  Iterable<(DateTime, double)> rows,
  DateTime now,
) {
  String cap(String s) => s[0].toUpperCase() + s.substring(1);
  double sum(bool Function(DateTime) test) => rows
      .where((r) => test(r.$1))
      .fold(0.0, (total, r) => total + r.$2);
  final bars = <DriverEarningsBar>[];
  var current = 0;
  switch (period) {
    case 'today':
      var first = min(3, now.hour ~/ 2);
      var last = max(9, now.hour ~/ 2);
      for (final (date, _) in rows) {
        first = min(first, date.hour ~/ 2);
        last = max(last, date.hour ~/ 2);
      }
      for (var i = first; i <= last; i++) {
        bars.add(DriverEarningsBar(
          '${i * 2}',
          '${i * 2} a ${i * 2 + 2} h',
          sum((d) => d.hour ~/ 2 == i),
        ));
      }
      current = now.hour ~/ 2 - first;
    case 'week':
      final monday = driverPeriodStart('week', now)!;
      for (var i = 0; i < 7; i++) {
        final day = DateTime(monday.year, monday.month, monday.day + i);
        bars.add(DriverEarningsBar(
          _dayNames[i].substring(0, 3),
          '${_dayNames[i]} ${day.day}',
          sum((d) => d.month == day.month && d.day == day.day),
        ));
      }
      current = now.weekday - 1;
    case 'month':
      final last = DateTime(now.year, now.month + 1, 0).day;
      var from = 1;
      while (from <= last) {
        final start = from;
        final end = min(
            last, start + 7 - DateTime(now.year, now.month, start).weekday);
        if (now.day >= start && now.day <= end) current = bars.length;
        bars.add(DriverEarningsBar(
          start == end ? '$start' : '$start-$end',
          '$start al $end de ${_monthNames[now.month - 1]}',
          sum((d) => d.day >= start && d.day <= end),
        ));
        from = end + 1;
      }
    default:
      var months = 6;
      for (final (date, _) in rows) {
        months = max(
            months, (now.year - date.year) * 12 + now.month - date.month + 1);
      }
      months = min(months, 12);
      for (var i = months - 1; i >= 0; i--) {
        final month = DateTime(now.year, now.month - i);
        final name = _monthNames[month.month - 1];
        bars.add(DriverEarningsBar(
          cap(name.substring(0, 3)),
          month.year == now.year ? cap(name) : '${cap(name)} ${month.year}',
          sum((d) => d.year == month.year && d.month == month.month),
        ));
      }
      current = bars.length - 1;
  }
  return (bars: bars, current: current);
}

/// Pide abrir Ganancias en un período.
class DriverEarningsRequest {
  final String period;
  // Sin const: cada toque es una petición nueva.
  // ignore: prefer_const_constructors_in_immutables
  DriverEarningsRequest(this.period);
}

class DriverEarningsPage extends StatefulWidget {
  final ExpressService service;
  final int revision;
  final DriverEarningsRequest? request;

  /// Abre el historial, ya filtrado.
  final ValueChanged<DriverHistoryFilter> onHistory;
  const DriverEarningsPage({
    super.key,
    required this.service,
    required this.revision,
    required this.onHistory,
    this.request,
  });

  @override
  State<DriverEarningsPage> createState() => _DriverEarningsPageState();
}

class _DriverEarningsPageState extends State<DriverEarningsPage> {
  late final DriverRecordsLoader _loader = DriverRecordsLoader(widget.service);
  late String _period = widget.request?.period ?? 'today';
  int? _bar;
  int _gen = 0;
  bool _failed = false;
  List<DriverRecord>? _all;
  Map<String, double> _commissions = const {};
  Set<String>? _active;
  String _currency = 'BOB';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(DriverEarningsPage old) {
    super.didUpdateWidget(old);
    if (widget.request != null && !identical(old.request, widget.request)) {
      _period = widget.request!.period;
      _bar = null;
      _names();
    }
    if (old.revision != widget.revision) _load();
  }

  Future<void> _load() async {
    final gen = ++_gen;
    if (_failed) setState(() => _failed = false);
    try {
      final (trips, deliveries, wallet, active, payments) = await (
        widget.service.myTrips(),
        widget.service.myDeliveries(),
        widget.service.myWallet(),
        widget.service.driverActiveServices(),
        widget.service.myPayments(),
      ).wait;
      final all = [
        ..._loader.trips(trips),
        ...await _loader.deliveries(deliveries),
      ].where((r) => !r.cancelled).toList()
        ..sort((a, b) => b.when.compareTo(a.when));
      if (!mounted || gen != _gen) return;
      setState(() {
        _all = all;
        _active = active;
        _currency = expressCurrencyCode(wallet['currency'], fallback: 'BOB');
        _commissions = {
          for (final p in payments)
            if ((p['trip_id'] ?? p['delivery_id']) != null)
              (p['trip_id'] ?? p['delivery_id']).toString():
                  _money(p['commission_amount']),
        };
      });
      await _names();
    } catch (_) {
      if (mounted && gen == _gen) setState(() => _failed = true);
    }
  }

  Future<void> _names() async {
    try {
      await _loader.fillNames(_rows.take(5));
      if (mounted) setState(() {});
    } catch (_) {
      // Sin nombre la fila dice solo el servicio.
    }
  }

  List<DriverRecord> get _rows {
    final from = driverPeriodStart(_period, DateTime.now());
    return [
      for (final r in _all ?? const <DriverRecord>[])
        if (from == null || !r.when.isBefore(from)) r,
    ];
  }

  void _setPeriod(String period) {
    setState(() {
      _period = period;
      _bar = null;
    });
    _names();
  }

  static String _count(int n) => n == 1 ? '1 servicio' : '$n servicios';

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final rows = _rows;
    final byCurrency = <String, List<DriverRecord>>{};
    for (final r in rows) {
      byCurrency.putIfAbsent(r.currency, () => []).add(r);
    }
    // Otra moneda se suma aparte: nunca se mezclan.
    final main = byCurrency.containsKey(_currency) || byCurrency.isEmpty
        ? _currency
        : byCurrency.keys.first;
    final mine = byCurrency[main] ?? const <DriverRecord>[];
    double sum(Iterable<DriverRecord> l) =>
        l.fold(0.0, (total, r) => total + r.amount);
    String summary(List<DriverRecord> l, String currency) =>
        '${_count(l.length)} · promedio '
        '${driverMoney(sum(l) / l.length, currency)}';
    final total = sum(mine);
    final commission =
        mine.fold(0.0, (t, r) => t + (_commissions[r.id] ?? 0));
    final chart = driverEarningsBars(
        _period, [for (final r in mine) (r.when, r.amount)], now);
    final services = [
      for (final s in _driverServices)
        if (mine.any((r) => r.service == s.$1) ||
            (s.$1 == 'ride' ||
                (s.$1 == 'parcel' && _active?.contains('parcel') == true)))
          s,
    ];

    return DriverPage(
      title: 'Ganancias',
      onRefresh: _load,
      actions: [
        DriverPageAction(Icons.refresh_rounded, 'Actualizar', _load),
      ],
      body: _all == null && !_failed
          ? const ExpressSkeleton(ExpressSkeletonKind.wallet)
          : null,
      children: [
        if (_failed)
          DriverBanner(
            tone: DriverTone.bad,
            icon: Icons.cloud_off_rounded,
            title: 'No se pudieron cargar tus ganancias',
            text: 'Revisa tu conexión e inténtalo de nuevo.',
            action: 'Reintentar',
            onAction: _load,
          ),
        if (_all != null) ...[
          DriverSegments<String>(
            options: const [
              ('today', 'Hoy'),
              ('week', 'Semana'),
              ('month', 'Mes'),
              ('all', 'Todo'),
            ],
            value: _period,
            onChanged: _setPeriod,
          ),
          DriverHero(
            label: 'Total de tus servicios',
            amount: driverMoney(total, main),
            lines: [
              mine.isEmpty ? '0 servicios' : summary(mine, main),
              for (final other in byCurrency.entries)
                if (other.key != main)
                  '${driverMoney(sum(other.value), other.key)} · '
                      '${summary(other.value, other.key)}',
            ],
          ),
          if (rows.isEmpty)
            const DriverBadgeMessage(
              icon: Icons.payments_rounded,
              title: 'Sin ganancias en este período',
              text:
                  'Los servicios completados aparecerán aquí automáticamente.',
            )
          else ...[
            DriverEarningsChart(
              bars: chart.bars,
              selected: min(_bar ?? chart.current, chart.bars.length - 1),
              currency: main,
              onSelect: (i) => setState(() => _bar = i),
            ),
            // Hoy Express no cobra comisión: aparece sola si algún día la hay.
            if (commission > 0)
              DriverValues([
                (
                  'Comisión Express',
                  driverMoney(-commission, main),
                  DriverValue.normal
                ),
                (
                  'Te queda',
                  driverMoney(total - commission, main),
                  DriverValue.total
                ),
              ]),
            if (services.length > 1) ...[
              const DriverHeading('Por servicio'),
              DriverSheetCard(children: [
                for (final (key, label, icon) in services)
                  Builder(builder: (context) {
                    final l = mine.where((r) => r.service == key).toList();
                    final open = driverServiceShown(key, _active);
                    return DriverRow(
                      icon: icon,
                      title: label,
                      subtitle: _count(l.length),
                      value: driverMoney(sum(l), main),
                      chevron: open,
                      onTap: !open
                          ? null
                          : () => widget.onHistory(DriverHistoryFilter(
                                service: key,
                                status: 'completed',
                                period: _period,
                              )),
                    );
                  }),
              ]),
            ],
            const DriverHeading('Detalle'),
            DriverSheetCard(children: [
              for (final r in rows.take(5))
                DriverRecordRow(
                  key: ValueKey(r.id),
                  record: r,
                  now: now,
                  chips: false,
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => DriverRecordDetailPage(
                          service: widget.service, record: r),
                    ),
                  ),
                ),
            ]),
            DriverSheetButton(
              label: 'Ver todo en el historial',
              outlined: true,
              onPressed: () =>
                  widget.onHistory(const DriverHistoryFilter()),
            ),
          ],
        ],
      ],
    );
  }
}

/// Barras de un solo color; la elegida, más intensa y con su monto arriba.
class DriverEarningsChart extends StatelessWidget {
  final List<DriverEarningsBar> bars;
  final int selected;
  final String currency;
  final ValueChanged<int> onSelect;
  const DriverEarningsChart({
    super.key,
    required this.bars,
    required this.selected,
    required this.currency,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    const height = 108.0;
    final top = bars.fold(0.0, (m, b) => max(m, b.amount));
    final accent = PassengerPalette.accent(context);
    final muted = PassengerPalette.muted(context);
    final soft = PassengerPalette.isDark(context)
        ? const Color(0xFF31466E)
        : PassengerPalette.blueBorder;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 14, 12, 8),
      decoration: BoxDecoration(
        color: PassengerPalette.surface(context),
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(bars[selected].name,
                      style: TextStyle(color: muted, fontSize: 14)),
                ),
                const SizedBox(width: 10),
                Text(
                  driverMoney(bars[selected].amount, currency),
                  style: TextStyle(
                    color: PassengerPalette.text(context),
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (var i = 0; i < bars.length; i++)
                Expanded(
                  child: Semantics(
                    button: true,
                    selected: i == selected,
                    label: '${bars[i].name}: '
                        '${driverMoney(bars[i].amount, currency)}',
                    excludeSemantics: true,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => onSelect(i),
                      child: Column(
                        children: [
                          Container(
                            height: height,
                            alignment: Alignment.bottomCenter,
                            padding: const EdgeInsets.symmetric(horizontal: 3),
                            decoration: BoxDecoration(
                              border: Border(
                                bottom: BorderSide(
                                    color: PassengerPalette.border(context)),
                              ),
                            ),
                            child: Container(
                              constraints: const BoxConstraints(maxWidth: 30),
                              height: bars[i].amount <= 0
                                  ? 0
                                  : max(4, bars[i].amount / top * (height - 2)),
                              decoration: BoxDecoration(
                                color: i == selected ? accent : soft,
                                borderRadius: const BorderRadius.vertical(
                                    top: Radius.circular(4)),
                              ),
                            ),
                          ),
                          Container(
                            constraints: const BoxConstraints(minHeight: 30),
                            alignment: Alignment.center,
                            padding: const EdgeInsets.symmetric(horizontal: 1),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                bars[i].label,
                                maxLines: 1,
                                style: TextStyle(
                                  color: i == selected ? accent : muted,
                                  fontSize: 12.5,
                                  fontWeight: i == selected
                                      ? FontWeight.w900
                                      : FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
