import 'design/express_skeleton.dart';
import 'driver_work_permissions_page.dart';
import 'friendly_app_error.dart';
import 'driver_payment_qr.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import 'phone_country_location.dart';
import 'edit_profile_dialog.dart';
import 'passenger_photo.dart';
import 'passenger_support_pages.dart';
import 'edit_profile_flow.dart';
import 'profile_phone_save.dart';
import 'whatsapp_verification_gate.dart';

import 'connected_center.dart';
import 'core/runtime_channel.dart';
import 'driver_setup.dart';
import 'driver_registration_status_watcher.dart';
import 'driver_level_page.dart';
import 'driver_priority_page.dart';
import 'driver_championship_page.dart';
import 'driver_championship_visibility.dart';
import 'driver_subscription_page.dart';
import 'driver_wallet_gateway_dialog.dart';
import 'driver_withdrawal_card.dart';
import 'driver_portrait.dart';
import 'money_format.dart';
import 'trip_receipt.dart';
import 'map_provider.dart';
import 'services/express_service.dart';
import 'design/passenger_palette.dart';
import 'benefits_page.dart';
import 'social_links.dart';
import 'express_delivery_v2_page.dart' show MarketOrderDetailPage, marketOrderStatusLabel;

part 'passenger_history_part.dart';
part 'passenger_profile_part.dart';

const Color _hubBlue = Color(0xFF0B57D0);
const Color _hubDark = Color(0xFF101828);
const Color _hubMuted = Color(0xFF667085);
const Color _hubBg = Color(0xFFF6F7F9);

/// Aspecto del pasajero (paleta única). Las pantallas compartidas con el
/// conductor se envuelven en esto solo cuando `driver == false`; el conductor
/// no lo usa y se ve exactamente como hoy.
class _PassengerSkin extends InheritedWidget {
  const _PassengerSkin({required super.child});

  @override
  bool updateShouldNotify(_PassengerSkin oldWidget) => false;
}

bool _hubPax(BuildContext context) =>
    context.getInheritedWidgetOfExactType<_PassengerSkin>() != null;

/// Envuelve [build] con el aspecto del pasajero cuando [driver] es falso.
Widget _hubSkinned(
  bool driver,
  Widget Function(BuildContext context) build,
) =>
    driver
        ? Builder(builder: build)
        : _PassengerSkin(child: Builder(builder: build));

/// Importe con el formato del pasajero: «$ 4.500» en vez de «CLP 4.500».
String _hubFmt(BuildContext context, Object? value, Object? currency) {
  final text = expressMoney(value, currency);
  if (_hubPax(context) && text.startsWith('CLP ')) {
    return '\$ ${text.substring(4)}';
  }
  return text;
}

bool _hubDarkMode(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark;

Color _hubBackground(BuildContext context) => _hubPax(context)
    ? PassengerPalette.soft(context)
    : _hubDarkMode(context) ? const Color(0xFF0F1115) : _hubBg;

Color _hubSurface(BuildContext context) => _hubPax(context)
    ? PassengerPalette.surface(context)
    : _hubDarkMode(context) ? const Color(0xFF17191D) : Colors.white;

Color _hubSoftSurface(BuildContext context) => _hubPax(context)
    ? PassengerPalette.soft(context)
    : _hubDarkMode(context)
        ? const Color(0xFF22252B)
        : const Color(0xFFF5F7FA);

Color _hubText(BuildContext context) => _hubPax(context)
    ? PassengerPalette.text(context)
    : _hubDarkMode(context) ? const Color(0xFFF5F7FA) : _hubDark;

Color _hubMutedText(BuildContext context) => _hubPax(context)
    ? PassengerPalette.muted(context)
    : _hubDarkMode(context) ? const Color(0xFFB3BBC8) : _hubMuted;

Color _hubBorder(BuildContext context) => _hubPax(context)
    ? PassengerPalette.border(context)
    : _hubDarkMode(context)
        ? const Color(0xFF343840)
        : const Color(0xFFE8EBF0);

double? _hubDouble(Object? value) {
  if (value is num) return value.toDouble();
  return double.tryParse(value?.toString() ?? '');
}

bool _hubIsGenericAddress(Object? value) =>
    isExpressPlaceholderAddress(value);

String _hubRouteAddress(
  Map<String, dynamic> route, {
  required String addressKey,
  required String fallback,
}) {
  final text = route[addressKey]?.toString().trim() ?? '';
  return _hubIsGenericAddress(text) ? fallback : text;
}

Future<bool> _hubResolveRouteAddresses(Map<String, dynamic> route) =>
    resolveExpressRouteAddressLabels(route);

String _hubMoney(Object? value, {Object? currency = 'BOB'}) =>
    expressMoney(value, currency);


String _hubDate(Object? raw) {
  final date = DateTime.tryParse(raw?.toString() ?? '')?.toLocal();
  if (date == null) return '—';
  final day = date.day.toString().padLeft(2, '0');
  final month = date.month.toString().padLeft(2, '0');
  final hour = date.hour.toString().padLeft(2, '0');
  final minute = date.minute.toString().padLeft(2, '0');
  return day + '/' + month + '/' + date.year.toString() + ' · ' + hour + ':' + minute;
}

String _hubPaymentLabel(Object? value) {
  switch (value?.toString()) {
    case 'wallet':
      return 'Billetera Express';
    case 'card':
      return 'Tarjeta';
    case 'driver_qr':
      return 'QR del conductor';
    case 'pagorut':
      return 'QR Bolivia';
    case 'mercado_pago':
      return 'Mercado Pago';
    case 'santander':
      return 'Banco Santander';
    case 'mach':
      return 'MACH';
    case 'tenpo':
      return 'Tenpo';
    default:
      return 'Efectivo';
  }
}

String _hubServiceLabel(Object? value) {
  switch (value?.toString()) {
    case 'comfort':
      return 'Comfort';
    case 'xl':
      return 'XL';
    case 'motorcycle':
      return 'Moto Express';
    case 'motorcycle_comfort':
      return 'Moto Plus';
    default:
      return 'Viaje Express';
  }
}

String _hubStatusLabel(Object? value) {
  switch (value?.toString()) {
    case 'completed':
      return 'Completado';
    case 'cancelled':
      return 'Cancelado';
    case 'driver_assigned':
      return 'Conductor asignado';
    case 'driver_arriving':
      return 'Conductor en camino';
    case 'driver_waiting':
      return 'Conductor esperando';
    case 'in_progress':
      return 'En curso';
    case 'searching':
      return 'Buscando conductor';
    case 'offers_received':
      return 'Ofertas recibidas';
    default:
      return value?.toString() ?? 'Sin estado';
  }
}

Color _hubStatusColor(Object? value, {bool pax = false}) {
  if (pax) {
    switch (value?.toString()) {
      case 'completed':
        return PassengerPalette.green;
      case 'cancelled':
        return PassengerPalette.red;
      default:
        return PassengerPalette.blue;
    }
  }
  switch (value?.toString()) {
    case 'completed':
      return const Color(0xFF16A34A);
    case 'cancelled':
      return const Color(0xFFDC2626);
    case 'in_progress':
      return _hubBlue;
    default:
      return const Color(0xFF667085);
  }
}

class _HistoryEntry {
  final bool trip;
  final bool delivery;
  final Map<String, dynamic> data;
  final Map<String, dynamic> route;
  final DateTime sortDate;

  const _HistoryEntry({
    required this.trip,
    this.delivery = false,
    required this.data,
    required this.route,
    required this.sortDate,
  });
}

/// Filtros del historial: 'all', 'completed', 'cancelled' y 'scheduled'.
/// `scheduled` coincide con cualquier registro que tenga `scheduled_for`.
bool historyFilterMatches(
  String filter,
  Map<String, dynamic> data,
  Map<String, dynamic> route,
) {
  if (filter == 'all') return true;
  final status = data['status']?.toString();
  if (filter == 'completed') return status == 'completed';
  if (filter == 'cancelled') return status == 'cancelled';
  if (filter == 'scheduled') return route['scheduled_for'] != null;
  return true;
}

/// Ruta precargada para «Repetir viaje» (igual) o «Ruta de regreso»
/// (origen y destino invertidos) a partir de un viaje del historial.
Map<String, dynamic> tripRouteForReplay(
  Map<String, dynamic> route, {
  required bool reverse,
}) {
  final replay = Map<String, dynamic>.from(route);
  if (!reverse) return replay;
  replay['pickup_latitude'] = route['destination_latitude'];
  replay['pickup_longitude'] = route['destination_longitude'];
  replay['pickup_address'] = route['destination_address'];
  replay['destination_latitude'] = route['pickup_latitude'];
  replay['destination_longitude'] = route['pickup_longitude'];
  replay['destination_address'] = route['pickup_address'];
  return replay;
}

/// Historial. El pasajero ve el historial único (viajes, envíos, restaurante y
/// súper, de 10 en 10); el conductor conserva el de siempre.
///
/// [activeServices] son las claves de servicio activas de la zona (`ride`,
/// `delivery`, `restaurants`, `markets`). Lo que no está activo no se muestra ni
/// en el filtro ni en la lista.
class ExpressHistoryPage extends StatelessWidget {
  final ExpressService service;
  final bool driver;
  final String initialFilter;
  final Set<String> activeServices;
  final void Function(Map<String, dynamic> route, bool reverse)? onStartTripFromHistory;

  const ExpressHistoryPage({
    super.key,
    required this.service,
    required this.driver,
    this.initialFilter = 'all',
    this.activeServices = const {'ride'},
    this.onStartTripFromHistory,
  });

  @override
  Widget build(BuildContext context) => driver
      ? _DriverHistoryPage(
          service: service,
          driver: driver,
          initialFilter: initialFilter,
          onStartTripFromHistory: onStartTripFromHistory,
        )
      : _PassengerHistoryView(
          service: service,
          initialFilter: initialFilter,
          activeServices: activeServices,
          onStartTripFromHistory: onStartTripFromHistory,
        );
}

/// Historial del conductor (sin cambios).
class _DriverHistoryPage extends StatefulWidget {
  final ExpressService service;
  final bool driver;
  final String initialFilter;
  final void Function(Map<String, dynamic> route, bool reverse)? onStartTripFromHistory;

  const _DriverHistoryPage({
    required this.service,
    required this.driver,
    this.initialFilter = 'all',
    this.onStartTripFromHistory,
  });

  @override
  State<_DriverHistoryPage> createState() => _ExpressHistoryPageState();
}

class _ExpressHistoryPageState extends State<_DriverHistoryPage> {
  int refresh = 0;

  /// Envíos activos en la ciudad del conductor; sin activar no se nombran.
  bool _parcels = false;
  late String filter;
  String period = 'today';
  late Future<List<_HistoryEntry>> historyFuture;

  @override
  void initState() {
    super.initState();
    filter = !widget.driver && widget.initialFilter == 'scheduled'
        ? 'scheduled'
        : 'all';
    historyFuture = _load();
  }

  ({DateTime from, DateTime to}) _periodRange() {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final from = switch (period) {
      'week' => today.subtract(Duration(days: today.weekday - DateTime.monday)),
      'month' => DateTime(now.year, now.month),
      _ => today,
    };
    return (from: from, to: now.add(const Duration(seconds: 1)));
  }

  void _reload({String? nextPeriod}) {
    setState(() {
      if (nextPeriod != null) period = nextPeriod;
      refresh++;
      historyFuture = _load();
    });
  }

  /// Cambia el filtro y recarga: la vista 'scheduled' no depende del periodo.
  void _setFilter(String next) {
    setState(() {
      filter = next;
      refresh++;
      historyFuture = _load();
    });
  }

  Future<List<_HistoryEntry>> _load() async {
    var hideParcels = false;
    final scheduledView = filter == 'scheduled';
    final range = scheduledView ? null : _periodRange();
    final trips = await widget.service.myTrips(
      from: range?.from,
      to: range?.to,
      limit: 250,
    );
    final entries = <_HistoryEntry>[];
    if (widget.driver) {
      final active = await widget.service.driverActiveServices();
      if (mounted && active != null && active.contains('parcel') != _parcels) {
        setState(() => _parcels = active.contains('parcel'));
      }
      // Sin respuesta no se esconde ningún trabajo ya hecho.
      hideParcels = active != null && !active.contains('parcel');
    }

    for (final trip in trips) {
      final belongs = widget.driver
          ? trip['driver_id']?.toString() == widget.service.userId
          : trip['passenger_id']?.toString() == widget.service.userId;
      if (!belongs) continue;
      final status = trip['status']?.toString();
      if (status != 'completed' && status != 'cancelled') continue;
      final rawRoute = trip['ride_requests'];
      final route = rawRoute is Map
          ? Map<String, dynamic>.from(rawRoute)
          : <String, dynamic>{};
      if (hideParcels && route['service_mode'] == 'parcel') continue;
      final date = DateTime.tryParse(
            (trip['completed_at'] ?? trip['created_at'])?.toString() ?? '',
          ) ??
          DateTime.fromMillisecondsSinceEpoch(0);
      entries.add(
        _HistoryEntry(
          trip: true,
          data: Map<String, dynamic>.from(trip),
          route: route,
          sortDate: date,
        ),
      );
    }

    if (widget.driver) {
      // Older parcels live in delivery_requests rather than the ride/trips flow.
      // Never include restaurant deliveries in the primary driver's history.
      List<Map<String, dynamic>> deliveries;
      try {
        deliveries = await widget.service.myDeliveries(
          from: range?.from,
          to: range?.to,
          limit: 250,
        );
      } catch (_) {
        // A legacy Envíos lookup must never hide the driver's Taxi trips.
        deliveries = <Map<String, dynamic>>[];
      }
      if (hideParcels) deliveries = <Map<String, dynamic>>[];
      for (final delivery in deliveries) {
        if (delivery['channel']?.toString() != widget.service.runtimeChannel ||
            delivery['courier_id']?.toString() != widget.service.userId ||
            delivery['marketplace_order_id'] != null) continue;
        final originalStatus = delivery['status']?.toString();
        if (originalStatus != 'delivered' && originalStatus != 'cancelled') {
          continue;
        }
        final normalized = Map<String, dynamic>.from(delivery);
        if (originalStatus == 'delivered') normalized['status'] = 'completed';
        final route = Map<String, dynamic>.from(delivery)
          ..['service_mode'] = 'parcel'
          ..['destination_address'] = delivery['dropoff_address']
          ..['destination_latitude'] = delivery['dropoff_latitude']
          ..['destination_longitude'] = delivery['dropoff_longitude'];
        final date = DateTime.tryParse(
              (delivery['completed_at'] ?? delivery['created_at'])?.toString() ?? '',
            ) ?? DateTime.fromMillisecondsSinceEpoch(0);
        entries.add(_HistoryEntry(
          trip: false,
          delivery: true,
          data: normalized,
          route: route,
          sortDate: date,
        ));
      }
    }

    if (!widget.driver) {
      final rides = await widget.service.myRideRequests(
        from: range?.from,
        to: range?.to,
        limit: 250,
      );
      final linkedRideIds = trips
          .map((row) => row['ride_request_id']?.toString())
          .whereType<String>()
          .toSet();
      for (final ride in rides) {
        final isScheduled = ride['scheduled_for'] != null;
        if (ride['status']?.toString() != 'cancelled' && !isScheduled) continue;
        if (linkedRideIds.contains(ride['id']?.toString())) continue;
        final date = DateTime.tryParse(ride['created_at']?.toString() ?? '') ??
            DateTime.fromMillisecondsSinceEpoch(0);
        entries.add(
          _HistoryEntry(
            trip: false,
            data: Map<String, dynamic>.from(ride),
            route: Map<String, dynamic>.from(ride),
            sortDate: date,
          ),
        );
      }
    }

    entries.sort((a, b) => b.sortDate.compareTo(a.sortDate));
    return entries;
  }

  bool _visible(_HistoryEntry entry) =>
      historyFilterMatches(filter, entry.data, entry.route);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _hubBackground(context),
      appBar: AppBar(
        backgroundColor: _hubSurface(context),
        foregroundColor: _hubText(context),
        surfaceTintColor: _hubSurface(context),
        title: Text(
          widget.driver
              ? (_parcels ? 'Historial de viajes y envíos' : 'Historial de viajes')
              : 'Actividad',
          style: const TextStyle(fontWeight: FontWeight.w900),
        ),
        actions: [
          IconButton(
            tooltip: 'Actualizar',
            onPressed: _reload,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: FutureBuilder<List<_HistoryEntry>>(
        key: ValueKey(refresh),
        future: historyFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData) {
            return const ExpressSkeleton(ExpressSkeletonKind.list);
          }
          if (snapshot.hasError) {
            return _HubError(
              text: snapshot.error.toString(),
              onRetry: _reload,
            );
          }
          final all = snapshot.data ?? const <_HistoryEntry>[];
          final rows = all.where(_visible).toList();
          final completed = all.where((e) => e.data['status'] == 'completed').length;
          final cancelled = all.where((e) => e.data['status'] == 'cancelled').length;

          return RefreshIndicator(
            onRefresh: () async => _reload(),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 28),
              children: [
                if (filter != 'scheduled') ...[
                  Row(
                    children: [
                      Expanded(
                        child: _HistoryFilter(
                          label: 'Hoy',
                          selected: period == 'today',
                          onTap: () => _reload(nextPeriod: 'today'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _HistoryFilter(
                          label: 'Semana',
                          selected: period == 'week',
                          onTap: () => _reload(nextPeriod: 'week'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _HistoryFilter(
                          label: 'Mes',
                          selected: period == 'month',
                          onTap: () => _reload(nextPeriod: 'month'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                ],
                Row(
                  children: [
                    Expanded(
                      child: _HistoryFilter(
                        label: 'Todos (' + all.length.toString() + ')',
                        selected: filter == 'all',
                        onTap: () => _setFilter('all'),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: _HistoryFilter(
                        label: 'Completados (' + completed.toString() + ')',
                        selected: filter == 'completed',
                        onTap: () => _setFilter('completed'),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: _HistoryFilter(
                        label: 'Cancelados (' + cancelled.toString() + ')',
                        selected: filter == 'cancelled',
                        onTap: () => _setFilter('cancelled'),
                      ),
                    ),
                    if (!widget.driver) ...[
                      const SizedBox(width: 6),
                      Expanded(
                        child: _HistoryFilter(
                          // El contador solo es fiable en la vista Programados,
                          // que carga sin periodo; en otras vistas se oculta.
                          label: filter == 'scheduled'
                              ? 'Programados (' +
                                  all
                                      .where((e) => e.route['scheduled_for'] != null)
                                      .length
                                      .toString() +
                                  ')'
                              : 'Programados',
                          selected: filter == 'scheduled',
                          onTap: () => _setFilter('scheduled'),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 16),
                if (rows.isEmpty)
                  _HubInfo(
                    icon: filter == 'scheduled'
                        ? Icons.event_outlined
                        : Icons.history_rounded,
                    title: filter == 'scheduled'
                        ? 'No tienes viajes programados.'
                        : (_parcels
                            ? 'Todavía no hay viajes ni envíos aquí'
                            : 'Todavía no hay viajes aquí'),
                    text: filter == 'scheduled'
                        ? 'Los viajes que programes aparecerán en esta lista.'
                        : (_parcels
                            ? 'Los viajes y envíos completados o cancelados aparecerán aquí.'
                            : 'Los viajes completados o cancelados aparecerán aquí.'),
                  )
                else
                  ...rows.map(
                    (entry) => Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: _HistoryCard(
                        entry: entry,
                        driver: widget.driver,
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => ExpressTripDetailPage(
                              service: widget.service,
                              entry: entry,
                              driver: widget.driver,
                              onStartTripFromHistory: widget.onStartTripFromHistory,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _HistoryFilter extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _HistoryFilter({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 2),
        decoration: BoxDecoration(
          color: selected ? _hubSurface(context) : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          border: Border(
            bottom: BorderSide(
              color: selected ? _hubBlue : Colors.transparent,
              width: 3,
            ),
          ),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            label,
            maxLines: 1,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: selected ? _hubText(context) : _hubMutedText(context),
              fontWeight: FontWeight.w800,
              fontSize: 11,
            ),
          ),
        ),
      ),
    );
  }
}

class _HistoryCard extends StatefulWidget {
  final _HistoryEntry entry;
  final bool driver;
  final VoidCallback onTap;

  const _HistoryCard({
    required this.entry,
    required this.driver,
    required this.onTap,
  });

  @override
  State<_HistoryCard> createState() => _HistoryCardState();
}

class _HistoryCardState extends State<_HistoryCard> {
  @override
  void initState() {
    super.initState();
    _resolveAddresses();
  }

  Future<void> _resolveAddresses() async {
    final changed = await _hubResolveRouteAddresses(widget.entry.route);
    if (changed && mounted) setState(() {});
  }

  @override
  void didUpdateWidget(covariant _HistoryCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.entry.route, widget.entry.route)) {
      _resolveAddresses();
    }
  }

  @override
  Widget build(BuildContext context) {
    final entry = widget.entry;
    final driver = widget.driver;
    final onTap = widget.onTap;
    final status = entry.data['status'];
    final route = entry.route;
    final isParcel = entry.delivery || route['service_mode'] == 'parcel';
    final fare = entry.trip
        ? entry.data['final_fare'] ?? route['proposed_fare']
        : entry.delivery
            ? route['customer_charge_amount'] ?? route['proposed_fare']
            : route['proposed_fare'];
    final distance = _hubDouble(route['route_distance_km']);
    final duration = route['route_duration_minutes'];
    final payment = route['payment_method'];
    final currency = expressCurrencyCode(route['currency']);
    final statusColor = _hubStatusColor(status);

    return Material(
      color: _hubSurface(context),
      borderRadius: BorderRadius.circular(24),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(24),
        child: Container(
          padding: const EdgeInsets.all(17),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: _hubBorder(context)),
          ),
          child: Column(
            children: [
              Row(
                children: [
                  CircleAvatar(
                    radius: 24,
                    backgroundColor: _hubSoftSurface(context),
                    child: Icon(
                      driver ? Icons.person_rounded : Icons.local_taxi_rounded,
                      color: _hubText(context),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isParcel ? 'Envío' : (driver ? 'Viaje con pasajero' : _hubServiceLabel(route['category'])),
                          style: TextStyle(
                            color: _hubText(context),
                            fontSize: 17,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _hubDate(entry.data['completed_at'] ?? entry.data['created_at']),
                          style: TextStyle(
                            color: _hubMutedText(context),
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: statusColor.withValues(alpha: .10),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      _hubStatusLabel(status),
                      style: TextStyle(
                        color: statusColor,
                        fontWeight: FontWeight.w900,
                        fontSize: 11,
                      ),
                    ),
                  ),
                  const SizedBox(width: 7),
                  Icon(
                    Icons.chevron_right_rounded,
                    color: _hubMutedText(context),
                  ),
                ],
              ),
              const SizedBox(height: 15),
              _RouteLine(
                icon: Icons.my_location_rounded,
                color: const Color(0xFF22A559),
                text: _hubRouteAddress(
                  route,
                  addressKey: 'pickup_address',
                  fallback: 'Resolviendo ubicación…',
                ),
              ),
              const SizedBox(height: 9),
              _RouteLine(
                icon: Icons.location_on_rounded,
                color: const Color(0xFFEF4444),
                text: _hubRouteAddress(
                  route,
                  addressKey: 'destination_address',
                  fallback: 'Resolviendo ubicación…',
                ),
              ),
              if ((entry.trip || entry.delivery) && entry.data['status'] == 'completed') ...[
                const Divider(height: 24),
                Row(
                  children: [
                    Expanded(
                      child: _MiniHistoryMetric(
                        icon: Icons.payments_outlined,
                        text: _hubMoney(fare, currency: currency),
                      ),
                    ),
                    if (distance != null)
                      Expanded(
                        child: _MiniHistoryMetric(
                          icon: Icons.straighten_rounded,
                          text: distance.toStringAsFixed(1) + ' km',
                        ),
                      ),
                    if (duration != null)
                      Expanded(
                        child: _MiniHistoryMetric(
                          icon: Icons.timer_outlined,
                          text: duration.toString() + ' min',
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    _hubPaymentLabel(payment),
                    style: TextStyle(
                      color: _hubMutedText(context),
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _MiniHistoryMetric extends StatelessWidget {
  final IconData icon;
  final String text;

  const _MiniHistoryMetric({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 17, color: _hubMutedText(context)),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              text,
              style: TextStyle(
                color: _hubText(context),
                fontWeight: FontWeight.w800,
                fontSize: 12,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      );
}

class _RouteLine extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String text;

  const _RouteLine({
    required this.icon,
    required this.color,
    required this.text,
  });

  @override
  Widget build(BuildContext context) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                color: _hubText(context),
                height: 1.35,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      );
}

class ExpressTripDetailPage extends StatefulWidget {
  final ExpressService service;
  final _HistoryEntry entry;
  final bool driver;
  final void Function(Map<String, dynamic> route, bool reverse)? onStartTripFromHistory;

  const ExpressTripDetailPage({
    super.key,
    required this.service,
    required this.entry,
    required this.driver,
    this.onStartTripFromHistory,
  });

  @override
  State<ExpressTripDetailPage> createState() => _ExpressTripDetailPageState();
}

class _ExpressTripDetailPageState extends State<ExpressTripDetailPage> {
  Map<String, dynamic>? counterpart;
  Map<String, dynamic>? payment;
  List<LatLng> roadRoute = const <LatLng>[];

  @override
  void initState() {
    super.initState();
    _loadExtra();
    _loadRoadRoute();
    _resolveRouteAddresses();
  }

  Future<void> _resolveRouteAddresses() async {
    final changed = await _hubResolveRouteAddresses(widget.entry.route);
    if (changed && mounted) setState(() {});
  }

  Future<void> _loadRoadRoute() async {
    final route = widget.entry.route;
    final aLat = _hubDouble(route['pickup_latitude']);
    final aLng = _hubDouble(route['pickup_longitude']);
    final bLat = _hubDouble(route['destination_latitude']);
    final bLng = _hubDouble(route['destination_longitude']);
    if (aLat == null || aLng == null || bLat == null || bLng == null) return;

    final from = LatLng(aLat, aLng);
    final to = LatLng(bLat, bLng);
    final resolved = await ExpressMapProvider.drivingRoute(from: from, to: to);
    if (!mounted) return;
    setState(() => roadRoute = resolved.points);
  }

  Future<void> _loadExtra() async {
    if (widget.entry.trip || widget.entry.delivery) {
      final otherId = widget.entry.delivery
          ? (widget.driver
              ? widget.entry.data['customer_id']?.toString()
              : widget.entry.data['courier_id']?.toString())
          : (widget.driver
              ? widget.entry.data['passenger_id']?.toString()
              : widget.entry.data['driver_id']?.toString());
      Map<String, dynamic>? nextCounterpart;
      if (otherId != null && otherId.isNotEmpty) {
        try {
          nextCounterpart = await widget.service.userById(otherId);
        } catch (_) {}
      }
      Map<String, dynamic>? nextPayment;
      try {
        final payments = widget.entry.trip
            ? await widget.service.myPayments()
            : <Map<String, dynamic>>[];
        for (final row in payments) {
          if (row['trip_id']?.toString() == widget.entry.data['id']?.toString()) {
            nextPayment = row;
            break;
          }
        }
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        counterpart = nextCounterpart;
        payment = nextPayment;
      });
    }
  }

  Future<void> _showReceipt({
    required String code,
    required String date,
    required String serviceLabel,
    required String origin,
    required String destination,
    required double? distanceKm,
    required Object? durationMinutes,
    required String fare,
    required String paymentMethod,
  }) async {
    String? passengerName;
    try {
      passengerName = (await widget.service.myUser())?['full_name']?.toString();
    } catch (_) {}
    if (!mounted) return;
    final data = buildTripReceiptData(
      code: code,
      passengerName: passengerName,
      dateText: date,
      serviceLabel: serviceLabel,
      driverName: counterpart?['full_name']?.toString(),
      origin: origin,
      destination: destination,
      distanceKm: distanceKm,
      durationMinutes: durationMinutes,
      fareText: fare,
      paymentMethod: paymentMethod,
      totalText: fare,
      accountEmail: Supabase.instance.client.auth.currentUser?.email,
    );
    await Navigator.push<void>(
      context,
      MaterialPageRoute(builder: (_) => TripReceiptPage(data: data)),
    );
  }

  void _openSupport() => Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => widget.driver
              ? ExpressCenterPage(service: widget.service)
              : PassengerSupportPage(service: widget.service),
        ),
      );

  void _startTripFromHistory(bool reverse) {
    final callback = widget.onStartTripFromHistory;
    if (callback == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No se pudo abrir la solicitud de viaje.')));
      return;
    }
    callback(widget.entry.route, reverse);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => _hubSkinned(widget.driver, _buildPage);

  Widget _buildPage(BuildContext context) {
    final pax = !widget.driver;
    final entry = widget.entry;
    final route = entry.route;
    final status = entry.data['status'];
    final scheduled = pax && route['scheduled_for'] != null &&
        status != 'completed' && status != 'cancelled';
    final statusColor = _hubStatusColor(status, pax: pax);
    final isParcel = entry.delivery || route['service_mode'] == 'parcel';
    final fare = entry.trip
        ? entry.data['final_fare'] ?? route['proposed_fare']
        : entry.delivery
            ? route['customer_charge_amount'] ?? route['proposed_fare']
            : route['proposed_fare'];
    final id = entry.data['id']?.toString() ?? '';
    final compactId = id.replaceAll('-', '');
    final code = compactId.isEmpty
        ? (isParcel ? 'ENVÍO' : 'VIAJE')
        : compactId
            .substring(0, compactId.length < 8 ? compactId.length : 8)
            .toUpperCase();

    final pickupLat = _hubDouble(route['pickup_latitude']);
    final pickupLng = _hubDouble(route['pickup_longitude']);
    final destinationLat = _hubDouble(route['destination_latitude']);
    final destinationLng = _hubDouble(route['destination_longitude']);
    final pickupPoint = pickupLat != null && pickupLng != null
        ? LatLng(pickupLat, pickupLng)
        : null;
    final destinationPoint = destinationLat != null && destinationLng != null
        ? LatLng(destinationLat, destinationLng)
        : null;

    final distance = _hubDouble(route['route_distance_km']);
    final duration = route['route_duration_minutes'];
    final cancellationReason = entry.data['cancellation_reason'] ??
        route['cancellation_reason'];
    final paymentMethod = payment?['method'] ?? route['payment_method'];
    final currency = expressCurrencyCode(
      payment?['currency'] ?? route['currency'],
    );
    final commission = payment?['commission_amount'];
    final net = payment?['driver_net_amount'];
    // Cupón: Express acredita el descuento en la billetera del conductor.
    final couponCredit = _hubDouble(route['benefit_discount_amount']) ?? 0;
    final originalFare = _hubDouble(route['benefit_original_fare']);

    return Scaffold(
      backgroundColor: _hubBackground(context),
      appBar: AppBar(
        backgroundColor: _hubSurface(context),
        foregroundColor: _hubText(context),
        surfaceTintColor: _hubSurface(context),
        title: Text(code, style: const TextStyle(fontWeight: FontWeight.w900)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 32),
        children: [
          Container(
            padding: const EdgeInsets.all(17),
            decoration: BoxDecoration(
              color: statusColor.withValues(alpha: .09),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              children: [
                CircleAvatar(
                  backgroundColor: statusColor.withValues(alpha: .14),
                  child: Icon(
                    status == 'cancelled'
                        ? Icons.close_rounded
                        // Pasajero: en curso o programado llevan reloj.
                        : scheduled || (pax && status != 'completed')
                            ? Icons.schedule_rounded
                            : Icons.check_rounded,
                    color: statusColor,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        scheduled ? 'Programado' : _hubStatusLabel(status),
                        style: TextStyle(
                          color: statusColor,
                          fontWeight: FontWeight.w900,
                          fontSize: 17,
                        ),
                      ),
                      Text(
                        _hubDate(scheduled ? route['scheduled_for'] : (entry.data['completed_at'] ?? entry.data['created_at'])),
                        style: TextStyle(
                          color: _hubMutedText(context),
                        ),
                      ),
                    ],
                  ),
                ),
                Text(
                  pax ? _hubFmt(context, fare, currency) : _hubMoney(fare, currency: currency),
                  style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900),
                ),
              ],
            ),
          ),
          if (pickupPoint != null && destinationPoint != null) ...[
            const SizedBox(height: 18),
            Text(
              isParcel ? 'Mapa del envío' : 'Mapa del viaje',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(22),
              child: SizedBox(
                height: 230,
                child: FlutterMap(
                  options: MapOptions(
                    initialCenter: LatLng(
                      (pickupPoint.latitude + destinationPoint.latitude) / 2,
                      (pickupPoint.longitude + destinationPoint.longitude) / 2,
                    ),
                    initialZoom: 13.5,
                    interactionOptions: const InteractionOptions(
                      flags: InteractiveFlag.pinchZoom | InteractiveFlag.drag,
                    ),
                  ),
                  children: [
                    const ExpressBaseTileLayer(),
                    const ExpressMapAttribution(),
                    PolylineLayer(
                      polylines: [
                        Polyline(
                          points: roadRoute.length >= 2
                              ? roadRoute
                              : <LatLng>[pickupPoint, destinationPoint],
                          strokeWidth: 5,
                          color: pax ? PassengerPalette.blue : _hubBlue,
                        ),
                      ],
                    ),
                    MarkerLayer(
                      markers: [
                        Marker(
                          point: pickupPoint,
                          width: 44,
                          height: 44,
                          child: _DetailMapPin(
                            icon: Icons.my_location_rounded,
                            color: pax ? PassengerPalette.green : const Color(0xFF22A559),
                          ),
                        ),
                        Marker(
                          point: destinationPoint,
                          width: 44,
                          height: 44,
                          child: _DetailMapPin(
                            icon: Icons.location_on_rounded,
                            color: pax ? PassengerPalette.red : const Color(0xFFEF4444),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 22),
          const Text(
            'Ruta',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 10),
          _HubCard(
            child: Column(
              children: [
                _DetailValue(
                  icon: Icons.my_location_rounded,
                  iconColor: pax ? PassengerPalette.green : const Color(0xFF22A559),
                  label: 'Origen',
                  value: _hubRouteAddress(
                    route,
                    addressKey: 'pickup_address',
                    fallback: 'Resolviendo ubicación…',
                  ),
                ),
                const SizedBox(height: 15),
                _DetailValue(
                  icon: Icons.location_on_rounded,
                  iconColor: pax ? PassengerPalette.red : const Color(0xFFEF4444),
                  label: 'Destino',
                  value: _hubRouteAddress(
                    route,
                    addressKey: 'destination_address',
                    fallback: 'Resolviendo ubicación…',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          Text(
            isParcel ? 'Detalles del envío' : 'Detalles del viaje',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 10),
          _HubCard(
            child: Column(
              children: [
                _DetailTableRow(label: isParcel ? 'Código de envío' : 'Código de viaje', value: code),
                if (distance != null)
                  _DetailTableRow(
                    label: 'Distancia',
                    value: distance.toStringAsFixed(1) + ' km',
                  ),
                if (duration != null)
                  _DetailTableRow(
                    label: 'Duración estimada',
                    value: duration.toString() + ' min',
                  ),
                _DetailTableRow(
                  label: couponCredit > 0 ? 'Tarifa del viaje' : 'Tarifa',
                  value: pax
                      ? _hubFmt(context, couponCredit > 0 && originalFare != null ? originalFare : fare, currency)
                      : _hubMoney(
                          couponCredit > 0 && originalFare != null ? originalFare : fare,
                          currency: currency,
                        ),
                ),
                _DetailTableRow(
                  label: 'Método de pago',
                  value: _hubPaymentLabel(paymentMethod),
                ),
                if (counterpart != null)
                  _DetailTableRow(
                    label: widget.driver ? (isParcel ? 'Remitente' : 'Pasajero') : 'Conductor',
                    value: counterpart!['full_name']?.toString() ?? 'Usuario Express',
                  ),
                if (widget.driver && commission != null)
                  _DetailTableRow(
                    label: 'Comisión Express',
                    value: _hubMoney(commission, currency: currency),
                  ),
                if (widget.driver && net != null)
                  _DetailTableRow(
                    label: couponCredit > 0 ? 'Cobrado al pasajero' : 'Ganancia neta',
                    value: _hubMoney(net, currency: currency),
                  ),
                if (widget.driver && couponCredit > 0)
                  _DetailTableRow(
                    label: 'Cupón acreditado en tu billetera',
                    value: _hubMoney(couponCredit, currency: currency),
                  ),
                if (widget.driver && net != null && couponCredit > 0)
                  _DetailTableRow(
                    label: 'Ganancia total',
                    value: _hubMoney((_hubDouble(net) ?? 0) + couponCredit, currency: currency),
                  ),
                if (status == 'cancelled')
                  _DetailTableRow(
                    label: 'Motivo de cancelación',
                    value: cancellationReason?.toString().trim().isNotEmpty == true
                        ? cancellationReason.toString()
                        : 'Sin motivo registrado',
                    danger: true,
                  ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          if (!widget.driver && entry.trip && status == 'completed') ...[
            _TripDetailActions(
              onReceipt: () => _showReceipt(
                code: code,
                date: _hubDate(entry.data['completed_at'] ?? entry.data['created_at']),
                serviceLabel: _hubServiceLabel(route['category']),
                distanceKm: distance,
                durationMinutes: duration,
                origin: _hubRouteAddress(route, addressKey: 'pickup_address', fallback: 'Origen'),
                destination: _hubRouteAddress(route, addressKey: 'destination_address', fallback: 'Destino'),
                fare: pax ? _hubFmt(context, fare, currency) : _hubMoney(fare, currency: currency),
                paymentMethod: _hubPaymentLabel(paymentMethod),
              ),
              onSupport: _openSupport,
              onRepeat: () => _startTripFromHistory(false),
              onReturn: () => _startTripFromHistory(true),
            ),
          ] else
            OutlinedButton.icon(
              onPressed: _openSupport,
              icon: const Icon(Icons.support_agent_rounded),
              label: const Text('Soporte'),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                foregroundColor: pax ? PassengerPalette.accent(context) : null,
                side: pax
                    ? const BorderSide(color: PassengerPalette.fieldLine)
                    : null,
              ),
            ),
        ],
      ),
    );
  }
}

class _TripDetailActions extends StatelessWidget {
  final VoidCallback onReceipt;
  final VoidCallback onSupport;
  final VoidCallback onRepeat;
  final VoidCallback onReturn;
  const _TripDetailActions({required this.onReceipt, required this.onSupport, required this.onRepeat, required this.onReturn});

  @override
  Widget build(BuildContext context) => _HubCard(
        child: Row(children: [
          _TripAction(icon: Icons.receipt_long_outlined, label: 'Recibo', onTap: onReceipt),
          _TripAction(icon: Icons.support_agent_rounded, label: 'Soporte', onTap: onSupport),
          _TripAction(icon: Icons.refresh_rounded, label: 'Repetir viaje', onTap: onRepeat),
          _TripAction(icon: Icons.swap_horiz_rounded, label: 'Ruta de regreso', onTap: onReturn),
        ]),
      );
}

class _TripAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const _TripAction({required this.icon, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) => Expanded(
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 2),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              CircleAvatar(radius: 25, backgroundColor: _hubSoftSurface(context), child: Icon(icon, color: _hubText(context))),
              const SizedBox(height: 7),
              Text(label, textAlign: TextAlign.center, maxLines: 2, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
            ]),
          ),
        ),
      );
}

class _DetailMapPin extends StatelessWidget {
  final IconData icon;
  final Color color;

  const _DetailMapPin({required this.icon, required this.color});

  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 3),
          boxShadow: const [
            BoxShadow(color: Color(0x33000000), blurRadius: 8),
          ],
        ),
        child: Icon(icon, color: Colors.white, size: 20),
      );
}

class _DetailValue extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String label;
  final String value;

  const _DetailValue({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: iconColor),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    color: _hubMutedText(context),
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  value,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
              ],
            ),
          ),
        ],
      );
}

class _DetailTableRow extends StatelessWidget {
  final String label;
  final String value;
  final bool danger;

  const _DetailTableRow({
    required this.label,
    required this.value,
    this.danger = false,
  });

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(vertical: 11),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(color: _hubBorder(context)),
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(
                label,
                style: TextStyle(color: _hubMutedText(context)),
              ),
            ),
            const SizedBox(width: 14),
            Flexible(
              child: Text(
                value,
                textAlign: TextAlign.right,
                style: TextStyle(
                  color: danger
                      ? (_hubPax(context)
                          ? PassengerPalette.red
                          : const Color(0xFFDC2626))
                      : _hubText(context),
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
      );
}

class _WalletBundle {
  final Map<String, dynamic> wallet;
  final List<Map<String, dynamic>> movements;
  final List<Map<String, dynamic>> payments;
  final List<Map<String, dynamic>> topups;
  final Map<String, dynamic> settings;
  final Map<String, dynamic> subscriptionCatalog;
  final Map<String, dynamic> subscriptionState;
  final Map<String, dynamic> cancellationDebts;
  final Map<String, dynamic> adminAdjustmentDebts;

  const _WalletBundle({
    required this.wallet,
    required this.movements,
    required this.payments,
    required this.topups,
    required this.settings,
    required this.subscriptionCatalog,
    required this.subscriptionState,
    required this.cancellationDebts,
    required this.adminAdjustmentDebts,
  });
}

class ExpressWalletPage extends StatefulWidget {
  final ExpressService service;
  final bool driver;

  const ExpressWalletPage({
    super.key,
    required this.service,
    required this.driver,
  });

  @override
  State<ExpressWalletPage> createState() => _ExpressWalletPageState();
}

class _ExpressWalletPageState extends State<ExpressWalletPage> {
  int refresh = 0;
  int? payingPlanId;
  Future<Map<String, dynamic>?>? pendingGateway;

  @override
  void initState() {
    super.initState();
    _refreshPending();
  }

  void _refreshPending() {
    if (widget.service.runtimeChannel != 'production') {
      pendingGateway = Future.value(null);
      return;
    }
    pendingGateway = widget.service.pendingDriverWalletGateway()
        .catchError((_) => null);
  }


  Future<_WalletBundle> _load() async {
    final walletFuture = widget.service.myWallet();
    final movementFuture = widget.service.walletTransactions();
    final paymentFuture = widget.service.myPayments();
    final topupFuture = widget.service.walletTopupRequests();
    final settingsFuture = widget.service.appSettings();
    final catalogFuture = widget.driver
        ? widget.service.driverSubscriptionCatalog()
        : Future.value(<String, dynamic>{});
    final debtsFuture = widget.service.myCancellationFeeDebts();
    final adminDebtsFuture = widget.service.myAdminWalletAdjustmentDebts();
    final stateFuture = widget.driver
        ? widget.service.driverSubscriptionState()
        : Future.value(<String, dynamic>{});
    return _WalletBundle(
      wallet: await walletFuture,
      movements: await movementFuture,
      payments: await paymentFuture,
      topups: await topupFuture,
      settings: await settingsFuture,
      subscriptionCatalog: await catalogFuture,
      subscriptionState: await stateFuture,
      cancellationDebts: await debtsFuture,
      adminAdjustmentDebts: await adminDebtsFuture,
    );
  }

  Future<void> _payCancellationDebt() async {
    try {
      final pending = await widget.service.pendingDriverWalletGateway();
      if (pending != null &&
          pending['purpose']?.toString() != 'cancellation_debt') {
        throw StateError(
          'Tienes una recarga pendiente. Revísala primero en Pagos y billetera.',
        );
      }
      final checkout =
          pending ?? await widget.service.createCancellationDebtGateway();
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => DriverWalletGatewayDialog(
          service: widget.service,
          checkout: checkout,
          onApproved: () async {
            if (mounted) setState(() => refresh++);
          },
        ),
      );
      if (mounted) {
        setState(() {
          refresh++;
          _refreshPending();
        });
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(friendlyActionError('No se pudo iniciar el pago', e))),
      );
    }
  }

  Future<void> _payAdminAdjustmentDebt(num total) async {
    try {
      if (widget.service.runtimeChannel != 'production') {
        await widget.service.simulatePreviewAdminAdjustmentPayment();
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Ajuste pagado en Prueba; no hubo cobro real.'),
          ),
        );
        setState(() => refresh++);
        return;
      }
      final pending = await widget.service.pendingDriverWalletGateway();
      if (pending != null && pending['purpose'] != 'wallet_topup') {
        throw StateError(
          'Tienes un pago pendiente. Revísalo primero en Pagos y billetera.',
        );
      }
      final amount = total > 5000 ? 5000 : (total < 1 ? 1 : total);
      final checkout = pending ??
          await widget.service.createDriverWalletGateway(amount);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => DriverWalletGatewayDialog(
          service: widget.service,
          checkout: checkout,
          onApproved: () async {
            if (mounted) setState(() => refresh++);
          },
        ),
      );
      if (mounted) {
        setState(() {
          refresh++;
          _refreshPending();
        });
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(friendlyActionError('No se pudo iniciar el pago', e))),
      );
    }
  }

  Future<void> _simulatePreviewCancellationDebtPayment() async {
    try {
      await widget.service.simulatePreviewCancellationDebtPayment();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Pago simulado en Prueba; no hubo cobro real.')),
      );
      setState(() => refresh++);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(friendlyActionError('No se pudo simular el pago', e))),
      );
    }
  }

  Future<void> _requestTopup() async {
    final controller = TextEditingController();
    final amount = await showDialog<num>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Recargar billetera'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Ingresa el monto que deseas agregar a tu billetera.',
            ),
            const SizedBox(height: 14),
            TextField(
              controller: controller,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'Monto',
                hintText: '100.00',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () {
              final value = num.tryParse(
                controller.text.trim().replaceAll(',', '.'),
              );
              if (value != null && value >= 1 && value <= 5000) {
                Navigator.pop(dialogContext, value);
              }
            },
            child: const Text('Continuar al pago'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (amount == null || !mounted) return;

    try {
      if (widget.service.runtimeChannel != 'production') {
        throw StateError(
          'Las recargas reales están desactivadas para cuentas Preview.');
      }
      final checkout = await widget.service.createDriverWalletGateway(amount);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => DriverWalletGatewayDialog(
          service: widget.service,
          checkout: checkout,
          onApproved: () async {
            if (mounted) setState(() => refresh++);
          },
        ),
      );
      if (mounted) setState(() {
        refresh++;
        _refreshPending();
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(friendlyActionError('No se pudo iniciar el pago', e))),
      );
    }
  }


  Widget _subscriptionWalletCard(_WalletBundle data) {
    final catalog = data.subscriptionCatalog;
    final state = data.subscriptionState;
    final featureEnabled =
        catalog['enabled'] == true || state['feature_enabled'] == true;
    final zoneRaw = catalog['zone'];
    final zone = zoneRaw is Map
        ? Map<String, dynamic>.from(zoneRaw)
        : <String, dynamic>{};
    final zoneName = zone['name']?.toString() ??
        state['zone_name']?.toString() ??
        'tu zona';
    final providerKey =
        catalog['payment_provider_key']?.toString() ?? '';
    final providerLabel =
        catalog['payment_provider_label']?.toString() ??
        (providerKey == 'mercado_pago'
            ? 'Mercado Pago'
            : providerKey == 'veripagos_qr'
                ? 'QR Bolivia · VeriPagos'
                : 'el método configurado');
    final planPayment =
        (zone['currency_code']?.toString().toUpperCase() ?? '') == 'BOB';
    final purchaseLabel = planPayment ? 'plan' : 'suscripción';
    final purchaseTitle = planPayment ? 'Plan' : 'Suscripción';
    final active = state['usable'] == true;
    final currentPlan = state['plan_name']?.toString();
    final expiresAt = state['expires_at'];

    return Container(
      margin: const EdgeInsets.only(top: 18),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _hubSurface(context),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _hubBorder(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.workspace_premium_rounded, color: _hubBlue),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  purchaseTitle + ' · ' + zoneName,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              if (active)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE8F8EF),
                    borderRadius: BorderRadius.circular(30),
                  ),
                  child: Text(
                    planPayment ? 'ACTIVO' : 'ACTIVA',
                    style: TextStyle(
                      color: Color(0xFF14804A),
                      fontSize: 10,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          if (!featureEnabled)
            Text(
              ExpressRuntimeChannel.technicalOr(
                production:
                    planPayment ? 'Los planes no están disponibles por ahora.' : 'Las suscripciones no están disponibles por ahora.',
                preview:
                    planPayment ? 'Los planes están desactivados en $zoneName.' : 'Las suscripciones están desactivadas en $zoneName.',
              ),
              style: TextStyle(color: _hubMutedText(context)),
            )
          else ...[
            if (active)
              Container(
                width: double.infinity,
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: _hubSoftSurface(context),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  (currentPlan ?? 'Plan activo') +
                      ' · vence ' +
                      _hubDate(expiresAt),
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: _hubSoftSurface(context),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(
                ExpressRuntimeChannel.technicalOr(
                  production:
                      'Para comprar un $purchaseLabel usa Mi perfil → $purchaseTitle.',
                  preview:
                      '${planPayment ? 'Los planes' : 'Las suscripciones'} de $zoneName se pagan con $providerLabel. Puedes usar el saldo interno de tu billetera para pagar el $purchaseLabel. Ve a Mi perfil → $purchaseTitle.',
                ),
                style: TextStyle(
                  color: _hubMutedText(context),
                  fontWeight: FontWeight.w700,
                  height: 1.35,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => _hubSkinned(widget.driver, _buildPage);

  Widget _buildPage(BuildContext context) {
    final pax = !widget.driver;
    return Scaffold(
      backgroundColor: _hubBackground(context),
      appBar: AppBar(
        backgroundColor: _hubSurface(context),
        foregroundColor: _hubText(context),
        surfaceTintColor: _hubSurface(context),
        title: Text(
          widget.driver ? 'Mi billetera' : 'Pagos y billetera',
          style: const TextStyle(fontWeight: FontWeight.w900),
        ),
      ),
      body: FutureBuilder<_WalletBundle>(
        key: ValueKey(refresh),
        future: _load(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData) {
            return const ExpressSkeleton(ExpressSkeletonKind.wallet);
          }
          if (snapshot.hasError) {
            return _HubError(
              text: snapshot.error.toString(),
              onRetry: () => setState(() => refresh++),
            );
          }
          final data = snapshot.data!;
          final balance = _hubDouble(data.wallet['balance']) ?? 0;
          final currency =
              data.wallet['currency']?.toString().toUpperCase() ?? 'BOB';
          final zoneRaw = data.subscriptionCatalog['zone'];
          final zone = zoneRaw is Map
              ? Map<String, dynamic>.from(zoneRaw)
              : <String, dynamic>{};
          final zoneCurrency =
              zone['currency_code']?.toString().toUpperCase() ?? currency;
          final zoneName = zone['name']?.toString() ?? 'tu zona';
          final walletCurrencyMismatch =
              widget.driver && zoneCurrency != currency;
          num earnings = 0;
          num commissions = 0;
          for (final row in data.movements) {
            final amount = _hubDouble(row['amount']) ?? 0;
            if (row['type'] == 'earning') earnings += amount;
            if (row['type'] == 'commission') commissions += amount.abs();
          }
          final walletEnabled = data.settings['allow_wallet'] == true;
          final cardEnabled = data.settings['allow_card'] == true;
          final pendingTopups = data.topups
              .where((row) => row['status']?.toString() == 'pending')
              .toList();

          return RefreshIndicator(
            onRefresh: () async => setState(() => refresh++),
            child: ListView(
              padding: EdgeInsets.fromLTRB(
                18,
                18,
                18,
                pax ? passengerBarClearance : 30,
              ),
              children: [
                Container(
                  padding: const EdgeInsets.all(22),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: pax
                          ? const [PassengerPalette.blueDark, PassengerPalette.blue]
                          : const [Color(0xFF0B1739), _hubBlue],
                    ),
                    borderRadius: BorderRadius.circular(26),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.account_balance_wallet_rounded, color: Colors.white),
                          const SizedBox(width: 8),
                          Text(
                            widget.driver ? 'Billetera del conductor' : 'Billetera Express',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),
                      Text(
                        _hubFmt(context, balance, currency),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 36,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      Text(
                        balance < 0 ? 'Saldo por regularizar' : 'Saldo disponible',
                        style: TextStyle(
                          color: pax
                              ? PassengerPalette.blueLight
                              : const Color(0xFFDCEAFF),
                        ),
                      ),
                      if (widget.driver) ...[
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'La comisión se calcula según la zona y el servicio. Revisa el detalle de cada viaje en Movimientos.',
                                style: const TextStyle(
                                  color: Color(0xFFDCEAFF),
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            FilledButton.icon(
                              onPressed:
                                  walletCurrencyMismatch ? null : _requestTopup,
                              icon: const Icon(Icons.add_rounded, size: 18),
                              label: const Text('Recargar'),
                              style: FilledButton.styleFrom(
                                backgroundColor: Colors.white,
                                foregroundColor: _hubBlue,
                                visualDensity: VisualDensity.compact,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                if (walletCurrencyMismatch) ...[
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: _hubDarkMode(context)
                          ? const Color(0xFF2A2418)
                          : const Color(0xFFFFF8E8),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: _hubDarkMode(context)
                            ? const Color(0xFF6B5420)
                            : const Color(0xFFFEDC89),
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(
                          Icons.currency_exchange_rounded,
                          color: Color(0xFFB54708),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Tu saldo actual está en ' +
                                currency +
                                ', pero ' +
                                zoneName +
                                ' opera en ' +
                                zoneCurrency +
                                '. El saldo se conserva y no se convierte ni se mezcla automáticamente. Las recargas quedan bloqueadas hasta usar una billetera de la moneda de la zona.',
                            style: const TextStyle(
                              color: Color(0xFFB54708),
                              fontWeight: FontWeight.w700,
                              height: 1.35,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                ],
                if (widget.service.runtimeChannel == 'production')
                  FutureBuilder<Map<String, dynamic>?>(
                    future: pendingGateway,
                    builder: (context, snapshot) {
                      final pending = snapshot.data;
                      if (pending == null) return const SizedBox.shrink();
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 14),
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            await showDialog<void>(
                              context: context,
                              barrierDismissible: false,
                              builder: (_) => DriverWalletGatewayDialog(
                                service: widget.service,
                                checkout: pending,
                                onApproved: () async {
                                  if (mounted) setState(() => refresh++);
                                },
                              ),
                            );
                            if (mounted) setState(() {
                              refresh++;
                              _refreshPending();
                            });
                          },
                          icon: const Icon(Icons.pending_actions_rounded),
                          label: Text(pending['purpose'] == 'cancellation_debt'
                              ? 'Revisar pago de deuda pendiente'
                              : 'Revisar recarga digital pendiente'),
                        ),
                      );
                    },
                  ),
                if ((num.tryParse(
                          data.cancellationDebts['total']?.toString() ?? '',
                        ) ??
                        0) >
                    0) ...[
                  Card(
                    color: _hubDarkMode(context)
                        ? const Color(0xFF3A2520)
                        : pax
                            ? PassengerPalette.redLight
                            : const Color(0xFFFFF4ED),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Deuda por cancelación pendiente',
                            style: TextStyle(fontWeight: FontWeight.w900),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Total: ${_hubFmt(context, num.tryParse(data.cancellationDebts['total']?.toString() ?? '') ?? 0, zoneCurrency)}. Págala con ${zoneCurrency == 'CLP' ? 'Mercado Pago' : zoneCurrency == 'BOB' ? 'VeriPagos' : 'el medio de pago de tu zona'} para volver a usar Taxi en Express.',
                          ),
                          const SizedBox(height: 10),
                          FilledButton.icon(
                            onPressed:
                                widget.service.runtimeChannel == 'production'
                                ? _payCancellationDebt
                                : _simulatePreviewCancellationDebtPayment,
                            icon: const Icon(Icons.qr_code_2_rounded),
                            label: Text(
                              widget.service.runtimeChannel == 'production'
                                  ? zoneCurrency == 'CLP'
                                      ? 'Pagar deuda con Mercado Pago'
                                      : zoneCurrency == 'BOB'
                                          ? 'Pagar deuda con VeriPagos'
                                          : 'Pagar deuda'
                                  : 'Simular pago',
                            ),
                          ),
                          if (widget.service.runtimeChannel != 'production')
                            const Text(
                              'Las deudas de Prueba no generan pagos reales.',
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                ],
                if ((num.tryParse(
                          data.adminAdjustmentDebts['total']?.toString() ?? '',
                        ) ??
                        0) >
                    0) ...[
                  Card(
                    color: _hubDarkMode(context)
                        ? const Color(0xFF3A2520)
                        : pax
                            ? PassengerPalette.redLight
                            : const Color(0xFFFFF4ED),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Ajuste pendiente',
                            style: TextStyle(fontWeight: FontWeight.w900),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Tienes ${_hubFmt(context, num.tryParse(data.adminAdjustmentDebts['total']?.toString() ?? '') ?? 0, zoneCurrency)} por regularizar. ${widget.driver ? 'No podrás conectarte ni aceptar trabajos' : 'No podrás solicitar viajes'} hasta completar el pago.',
                          ),
                          for (final debt
                              in (data.adminAdjustmentDebts['debts'] is List
                                  ? (data.adminAdjustmentDebts['debts'] as List)
                                        .whereType<Map>()
                                        .take(3)
                                  : const <Map>[]))
                            Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Text(
                                'Motivo: ${debt['reason'] ?? 'Ajuste administrativo'}',
                              ),
                            ),
                          const SizedBox(height: 10),
                          FilledButton.icon(
                            onPressed: () => _payAdminAdjustmentDebt(
                              num.tryParse(
                                    data.adminAdjustmentDebts['total']
                                            ?.toString() ??
                                        '',
                                  ) ??
                                  0,
                            ),
                            icon: const Icon(Icons.qr_code_2_rounded),
                            label: Text(
                              widget.service.runtimeChannel == 'production'
                                  ? 'Pagar ajuste pendiente'
                                  : 'Simular pago',
                            ),
                          ),
                          if (widget.service.runtimeChannel != 'production')
                            const Text(
                              'Las deudas de Prueba no generan pagos reales.',
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                ],
                if (widget.driver && pendingTopups.isNotEmpty) ...[
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: _hubDarkMode(context)
                          ? const Color(0xFF2A2418)
                          : const Color(0xFFFFF8E8),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: _hubDarkMode(context)
                            ? const Color(0xFF6B5420)
                            : const Color(0xFFFEDC89),
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.schedule_rounded,
                          color: Color(0xFFB54708),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Recarga pendiente: ' +
                                _hubMoney(
                                  pendingTopups.first['amount'],
                                  currency: pendingTopups.first['currency'] ?? currency,
                                ) +
                                '. Te avisaremos cuando sea aprobada.',
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                ],
                if (widget.driver)
                  Row(
                    children: [
                      Expanded(
                        child: _WalletMetric(
                          label: 'Ingresos',
                          value: _hubMoney(earnings, currency: currency),
                          icon: Icons.south_west_rounded,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _WalletMetric(
                          label: 'Comisiones',
                          value: _hubMoney(commissions, currency: currency),
                          icon: Icons.percent_rounded,
                        ),
                      ),
                    ],
                  ),
                if (!widget.driver) ...[
                  _PaymentMethodSummary(
                    cash: data.settings['allow_cash'] != false,
                    card: cardEnabled,
                    wallet: walletEnabled,
                    onOpen: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => ExpressPaymentMethodsPage(
                          service: widget.service,
                        ),
                      ),
                    ),
                  ),
                ],
                if (widget.driver)
                  DriverWithdrawalCard(
                    service: widget.service,
                    onChanged: () => setState(() => refresh++),
                  ),
                if (widget.driver) _subscriptionWalletCard(data),
                const SizedBox(height: 22),
                const Text(
                  'Movimientos',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 10),
                if (data.movements.isEmpty)
                  const _HubInfo(
                    icon: Icons.receipt_long_outlined,
                    title: 'Sin movimientos todavía',
                    text: 'Aquí aparecerán ingresos, pagos, comisiones y ajustes de tu billetera.',
                  )
                else
                  ...data.movements.map((row) => _WalletMovement(row: row, currency: currency)),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _WalletMetric extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;

  const _WalletMetric({
    required this.label,
    required this.value,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) => _HubCard(
        child: Row(
          children: [
            CircleAvatar(
              backgroundColor: _hubDarkMode(context)
                  ? const Color(0xFF17315E)
                  : const Color(0xFFEAF2FF),
              child: Icon(icon, color: _hubBlue),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      color: _hubMutedText(context),
                      fontSize: 11,
                    ),
                  ),
                  Text(value, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17)),
                ],
              ),
            ),
          ],
        ),
      );
}

class _WalletMovement extends StatelessWidget {
  final Map<String, dynamic> row;
  final String currency;

  const _WalletMovement({required this.row, required this.currency});

  @override
  Widget build(BuildContext context) {
    final amount = _hubDouble(row['amount']) ?? 0;
    final positive = amount >= 0;
    final type = row['type']?.toString();
    String label;
    switch (type) {
      case 'earning':
        label = 'Ingreso por viaje';
        break;
      case 'commission':
        label = 'Comisión Express';
        break;
      case 'payment':
        label = 'Pago de servicio';
        break;
      case 'refund':
        label = 'Devolución';
        break;
      case 'topup':
        label = 'Recarga';
        break;
      default:
        label = 'Ajuste de billetera';
    }
    final reference = row['reference']?.toString() ?? '';
    final couponCredit = reference.startsWith('benefit:coupon:');
    final challengeBonus = reference.startsWith('benefit:challenge:');
    if (couponCredit) label = 'Cupón Express acreditado';
    if (challengeBonus) label = 'Bono de reto';
    final subtitle =
        (couponCredit || challengeBonus) ? _hubDate(row['created_at']) : (reference.isNotEmpty ? reference : _hubDate(row['created_at']));
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: _HubCard(
        child: Row(
          children: [
            CircleAvatar(
              backgroundColor: (positive ? (_hubPax(context) ? PassengerPalette.green : const Color(0xFF16A34A)) : (_hubPax(context) ? PassengerPalette.red : const Color(0xFFDC2626)))
                  .withValues(alpha: .10),
              child: Icon(
                positive ? Icons.add_rounded : Icons.remove_rounded,
                color: positive ? (_hubPax(context) ? PassengerPalette.green : const Color(0xFF16A34A)) : (_hubPax(context) ? PassengerPalette.red : const Color(0xFFDC2626)),
              ),
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: const TextStyle(fontWeight: FontWeight.w900)),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(
                      color: _hubPax(context) ? _hubMutedText(context) : _hubMuted,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
            Text(
              (positive ? '+' : '-') + _hubFmt(context, amount.abs(), currency),
              style: TextStyle(
                color: positive ? (_hubPax(context) ? PassengerPalette.green : const Color(0xFF16A34A)) : (_hubPax(context) ? PassengerPalette.red : const Color(0xFFDC2626)),
                fontWeight: FontWeight.w900,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class ExpressPaymentMethodsPage extends StatefulWidget {
  final ExpressService service;
  final bool driver;

  const ExpressPaymentMethodsPage({
    super.key,
    required this.service,
    this.driver = false,
  });

  @override
  State<ExpressPaymentMethodsPage> createState() =>
      _ExpressPaymentMethodsPageState();
}

class _ExpressPaymentMethodsPageState
    extends State<ExpressPaymentMethodsPage> {
  int revision = 0;
  bool saving = false;
  String? passengerSelected;
  Set<String>? driverSelected;

  Future<({
    List<Map<String, dynamic>> methods,
    Map<String, dynamic>? user,
    Map<String, dynamic>? driverProfile,
    Map<String, dynamic>? wallet,
  })> _load() async {
    final methodsFuture = widget.service.myRidePaymentMethods();
    // Solo el pasajero muestra el saldo; si falla, la tarjeta sale sin saldo.
    final walletFuture = widget.driver
        ? Future<Map<String, dynamic>?>.value(null)
        : widget.service
            .myWallet()
            .then<Map<String, dynamic>?>((row) => row)
            .catchError((_) => null);
    final userFuture = widget.service.myUser(forceRefresh: true);
    final driverFuture = widget.driver
        ? widget.service.myDriverProfile(forceRefresh: true)
        : Future<Map<String, dynamic>?>.value(null);
    return (
      methods: await methodsFuture,
      user: await userFuture,
      driverProfile: await driverFuture,
      wallet: await walletFuture,
    );
  }

  Set<String> _acceptedFromProfile(Map<String, dynamic>? profile) {
    final raw = profile?['accepted_payment_methods'];
    if (raw is List) {
      return raw.map((value) => value.toString()).toSet();
    }
    return <String>{'cash', 'driver_qr'};
  }

  Future<void> _selectPassenger(
    String method,
    String current,
  ) async {
    if (saving || method == current) return;
    setState(() => saving = true);
    try {
      await widget.service.setPreferredRidePaymentMethod(method);
      if (!mounted) return;
      setState(() {
        passengerSelected = method;
        saving = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Método preferido actualizado.'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            ExpressRuntimeChannel.userSafeError(
              e,
              fallback: 'No se pudo cambiar el método de pago.',
            ),
          ),
        ),
      );
    }
  }

  Future<void> _toggleDriver(
    String method,
    Set<String> current,
  ) async {
    if (saving) return;
    final next = <String>{...current};
    if (next.contains(method)) {
      if (next.length == 1) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'El conductor debe aceptar al menos un método de cobro.',
            ),
          ),
        );
        return;
      }
      next.remove(method);
    } else {
      next.add(method);
    }

    setState(() => saving = true);
    try {
      await widget.service.setDriverPaymentMethods(next.toList()..sort());
      if (!mounted) return;
      setState(() {
        driverSelected = next;
        saving = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Métodos de cobro del conductor actualizados.'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            ExpressRuntimeChannel.userSafeError(
              e,
              fallback: 'No se pudieron guardar los métodos de cobro.',
            ),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) => _hubSkinned(widget.driver, _buildPage);

  Widget _buildPage(BuildContext context) {
    final pax = !widget.driver;
    return Scaffold(
      backgroundColor: _hubBackground(context),
      appBar: AppBar(
        backgroundColor: _hubSurface(context),
        foregroundColor: _hubText(context),
        surfaceTintColor: _hubSurface(context),
        title: Text(
          widget.driver ? 'Métodos de cobro' : 'Métodos de pago',
          style: const TextStyle(fontWeight: FontWeight.w900),
        ),
      ),
      body: FutureBuilder<
          ({
            List<Map<String, dynamic>> methods,
            Map<String, dynamic>? user,
            Map<String, dynamic>? driverProfile,
            Map<String, dynamic>? wallet,
          })>(
        key: ValueKey(revision),
        future: _load(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting &&
              !snapshot.hasData) {
            return const ExpressSkeleton(ExpressSkeletonKind.list);
          }
          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (pax) ...[
                      const Icon(Icons.error_outline_rounded, size: 44),
                      const SizedBox(height: 10),
                    ],
                    Text(
                      ExpressRuntimeChannel.userSafeError(
                        snapshot.error,
                        fallback: 'No pudimos cargar los métodos de pago.',
                      ),
                      textAlign: TextAlign.center,
                      style: pax
                          ? const TextStyle(fontWeight: FontWeight.w900)
                          : null,
                    ),
                    // Solo el pasajero (D18): botón para volver a intentar.
                    if (pax) ...[
                      const SizedBox(height: 14),
                      FilledButton.icon(
                        onPressed: () => setState(() => revision++),
                        icon: const Icon(Icons.refresh_rounded),
                        label: const Text('Reintentar'),
                      ),
                    ],
                  ],
                ),
              ),
            );
          }

          final data = snapshot.data;
          final methods =
              data?.methods ?? const <Map<String, dynamic>>[];
          final availableKeys = methods
              .map((row) => row['provider_key']?.toString() ?? '')
              .where((key) => key.isNotEmpty)
              .toSet();

          final walletBalance = data?.wallet?['balance'];
          final walletCurrency = data?.wallet?['currency'];
          final storedPassenger =
              data?.user?['preferred_payment_method']?.toString() ?? 'cash';
          final passengerMethod = passengerSelected ??
              (availableKeys.contains(storedPassenger)
                  ? storedPassenger
                  : (methods.isNotEmpty
                      ? methods.first['provider_key']?.toString() ?? 'cash'
                      : 'cash'));

          final storedDriver = _acceptedFromProfile(data?.driverProfile)
              .intersection(availableKeys);
          final accepted = driverSelected ??
              (storedDriver.isNotEmpty
                  ? storedDriver
                  : (availableKeys.isNotEmpty
                      ? <String>{availableKeys.first}
                      : <String>{}));

          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Text(
                widget.driver
                    ? 'Métodos que aceptas en viajes'
                    : 'Método preferido para viajes',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                widget.driver
                    ? 'Puedes aceptar uno o varios. Solo recibirás solicitudes compatibles con tu selección.'
                    : 'Este método quedará seleccionado por defecto al pedir un viaje. Puedes cambiarlo antes de confirmar.',
                style: TextStyle(
                  color: _hubMutedText(context),
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 14),
              if (methods.isEmpty)
                _HubInfo(
                  icon: Icons.info_outline_rounded,
                  title: ExpressRuntimeChannel.previewMode
                      ? 'Sin métodos activos'
                      : 'Sin métodos disponibles',
                  text: ExpressRuntimeChannel.previewMode
                      ? 'Todavía no hay métodos de pago disponibles para tus viajes.'
                      : 'No hay métodos de pago disponibles por ahora.',
                )
              else
                for (var i = 0; i < methods.length; i++) ...[
                  Builder(
                    builder: (context) {
                      final method = methods[i];
                      final key =
                          method['provider_key']?.toString() ?? '';
                      final label =
                          method['display_name']?.toString() ??
                              _hubPaymentLabel(key);
                      final directQr = key == 'driver_qr';
                      final cash = key == 'cash';
                      final selected = widget.driver
                          ? accepted.contains(key)
                          : passengerMethod == key;

                      return _PaymentOption(
                        icon: directQr
                            ? Icons.qr_code_2_rounded
                            : cash
                                ? Icons.payments_rounded
                                : pax
                                    ? Icons.account_balance_wallet_rounded
                                    : Icons
                                        .account_balance_wallet_outlined,
                        title: label,
                        subtitle: directQr
                            ? (widget.driver
                                ? ExpressRuntimeChannel.technicalOr(
                                    production: 'Recibe el pago directamente en tu QR.',
                                    preview: 'El pasajero paga directamente a tu QR.',
                                  )
                                : ExpressRuntimeChannel.technicalOr(
                                    production: 'Paga directamente al QR que te indique el conductor.',
                                    preview: 'Paga directamente al QR que te indique el conductor. Express no cobra este viaje.',
                                  ))
                            : cash
                                ? 'El pago se entrega directamente al conductor al finalizar el viaje.'
                                : (pax && key == 'wallet' && walletBalance != null)
                                ? 'Saldo ${_hubFmt(context, walletBalance, walletCurrency)}'
                                : ExpressRuntimeChannel.technicalOr(
                                    production: 'Método disponible para este viaje.',
                                    preview: 'Puedes usar este método para pagar tu viaje.',
                                  ),
                        color: pax
                            ? (cash
                                ? PassengerPalette.green
                                : PassengerPalette.accent(context))
                            : directQr
                            ? const Color(0xFF0E9384)
                            : cash
                                ? const Color(0xFF22C55E)
                                : const Color(0xFF2563EB),
                        enabled: true,
                        selected: selected,
                        // D18: el pasajero ya no ve «Preferido / Seleccionar».
                        selectionLabel: widget.driver
                            ? (selected ? 'Aceptado' : 'No aceptado')
                            : null,
                        onTap: saving
                            ? null
                            : () => widget.driver
                                ? _toggleDriver(key, accepted)
                                : _selectPassenger(
                                    key,
                                    passengerMethod,
                                  ),
                      );
                    },
                  ),
                  if (i != methods.length - 1)
                    const SizedBox(height: 12),
                ],
            ],
          );
        },
      ),
    );
  }
}

class _PaymentOption extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Color color;
  final bool enabled;
  final bool selected;
  final String? selectionLabel;
  final VoidCallback? onTap;

  const _PaymentOption({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.color,
    required this.enabled,
    this.selected = false,
    this.selectionLabel,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) => Opacity(
        opacity: enabled ? 1 : .62,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: enabled ? onTap : null,
            borderRadius: BorderRadius.circular(20),
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: _hubSurface(context),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: selected ? color : _hubBorder(context),
                  width: selected ? 1.8 : 1,
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 66,
                    height: 66,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: .11),
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Icon(icon, color: color, size: 31),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                title,
                                style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                            if (enabled && selectionLabel != null) ...[
                              const SizedBox(width: 8),
                              _PaymentStatusChip(
                                label: selectionLabel!,
                                active: selected,
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          subtitle,
                          style: TextStyle(
                            color: _hubMutedText(context),
                            height: 1.35,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (enabled && onTap != null)
                    Padding(
                      padding: const EdgeInsets.only(left: 8),
                      child: Icon(
                        selected
                            ? Icons.check_circle_rounded
                            : Icons.circle_outlined,
                        color: selected ? color : _hubMutedText(context),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
}

class _PaymentStatusChip extends StatelessWidget {
  final String label;
  final bool active;

  const _PaymentStatusChip({
    required this.label,
    required this.active,
  });

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(
          horizontal: 7,
          vertical: 3,
        ),
        decoration: BoxDecoration(
          color: active
              ? const Color(0xFFEAF2FF)
              : (_hubDarkMode(context)
                  ? const Color(0xFF2A2D33)
                  : const Color(0xFFF2F4F7)),
          borderRadius: BorderRadius.circular(99),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: active ? _hubBlue : _hubMutedText(context),
            fontSize: 9,
            fontWeight: FontWeight.w800,
          ),
        ),
      );
}

class _PaymentMethodSummary extends StatelessWidget {
  final bool cash;
  final bool card;
  final bool wallet;
  final VoidCallback onOpen;

  const _PaymentMethodSummary({
    required this.cash,
    required this.card,
    required this.wallet,
    required this.onOpen,
  });

  @override
  Widget build(BuildContext context) => _HubCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Métodos de pago',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 8),
            Text(
              cash && !card && !wallet
                  ? 'Efectivo'
                  : 'Métodos disponibles configurados por Express',
              style: TextStyle(
                color: _hubPax(context) ? _hubMutedText(context) : _hubMuted,
              ),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: onOpen,
              icon: const Icon(Icons.credit_card_rounded),
              label: const Text('Ver métodos'),
              style: _hubPax(context)
                  ? OutlinedButton.styleFrom(
                      foregroundColor: PassengerPalette.accent(context),
                      side: const BorderSide(color: PassengerPalette.fieldLine),
                      minimumSize: const Size(0, 40),
                      shape: const StadiumBorder(),
                    )
                  : null,
            ),
          ],
        ),
      );
}

class _ProfileBundle {
  final Map<String, dynamic>? user;
  final Map<String, dynamic>? driverProfile;
  final List<Map<String, dynamic>> trips;
  final Map<String, dynamic> settings;
  final Map<String, dynamic> manualKyc;
  final bool championshipAvailable;

  /// Solo pasajero: si puede cambiar su foto y si hay una en revisión.
  final PassengerPhotoState? photo;

  const _ProfileBundle({
    required this.user,
    required this.driverProfile,
    required this.trips,
    this.settings = const <String, dynamic>{},
    this.manualKyc = const <String, dynamic>{},
    this.championshipAvailable = false,
    this.photo,
  });
}

// Driver profile uses the same protected portrait as the passenger trip.
class _ProfileHubPortrait extends StatelessWidget {
  final String? driverPhotoPath;
  final String? fallbackUrl;
  const _ProfileHubPortrait({
    required this.driverPhotoPath, required this.fallbackUrl,
  });

  @override
  Widget build(BuildContext context) => ExpressDriverPortrait(
    approvedPath: driverPhotoPath,
    fallbackUrl: fallbackUrl,
    radius: 43,
  );
}

/// Cambios de perfil que el conductor pidió y siguen en revisión o fueron rechazados.
class _ProfileChangeRequestsCard extends StatelessWidget {
  final ExpressService service;
  const _ProfileChangeRequestsCard({super.key, required this.service});

  static String _label(String? kind) => switch (kind) {
        'photo' => 'Foto de perfil',
        'name' => 'Nombre',
        'phone' => 'Teléfono',
        _ => 'Perfil',
      };

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: service.myProfileChangeRequests(),
      builder: (context, snapshot) {
        final rows = (snapshot.data ?? const <Map<String, dynamic>>[])
            .where((row) {
              final status = row['status'];
              if (status == 'pending') return true;
              if (status != 'rejected') return false;
              final at = DateTime.tryParse(row['reviewed_at']?.toString() ?? '');
              return at != null &&
                  DateTime.now().difference(at.toLocal()).inDays < 7;
            })
            .toList();
        if (rows.isEmpty) return const SizedBox.shrink();
        return Container(
          margin: const EdgeInsets.only(top: 14),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Cambios de perfil',
                  style: TextStyle(fontWeight: FontWeight.w900)),
              const SizedBox(height: 6),
              for (final row in rows)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    row['status'] == 'pending'
                        ? '${_label(row['kind']?.toString())}: en revisión'
                        : '${_label(row['kind']?.toString())}: rechazado'
                            '${(row['reject_reason'] ?? '').toString().isEmpty ? '' : ' · ${row['reject_reason']}'}',
                    style: const TextStyle(fontSize: 13),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class ExpressProfileHubPage extends StatefulWidget {
  final ExpressService service;
  final bool driver;
  final VoidCallback onSwitchMode;
  final VoidCallback onExit;
  final VoidCallback onSavedAddresses;
  final VoidCallback onSafety;
  final void Function(Map<String, dynamic> route, bool reverse)? onStartTripFromHistory;
  /// Abre «Mis pedidos de comida y súper». Ya no se usa: el Historial único
  /// incluye esos pedidos y abre su seguimiento. Se conserva el parámetro.
  final VoidCallback? onMyMarketOrders;

  /// Pasajero: servicios activos de la zona, para el Historial.
  final Set<String> activeServices;

  /// Pasajero, grupo «Soporte y seguridad»: pantallas nuevas de Avisos,
  /// Calificaciones y Ayuda y soporte. Si vienen nulos se abre lo de hoy
  /// (Avisos y Ayuda); sin Calificaciones la fila no se muestra.
  final VoidCallback? onAvisos;
  final VoidCallback? onRatings;
  final VoidCallback? onSupport;

  /// Pasajero: pantalla nueva de Privacidad y datos; nulo = la de hoy.
  final VoidCallback? onPrivacy;

  /// Pasajero: pantalla nueva de Cupones y beneficios; nulo = la de hoy.
  final VoidCallback? onBenefits;

  const ExpressProfileHubPage({
    super.key,
    required this.service,
    required this.driver,
    required this.onSwitchMode,
    required this.onExit,
    required this.onSavedAddresses,
    required this.onSafety,
    this.onStartTripFromHistory,
    this.onMyMarketOrders,
    this.activeServices = const {'ride'},
    this.onAvisos,
    this.onRatings,
    this.onSupport,
    this.onPrivacy,
    this.onBenefits,
  });

  @override
  State<ExpressProfileHubPage> createState() => _ExpressProfileHubPageState();
}

class _ExpressProfileHubPageState extends State<ExpressProfileHubPage> {
  int refresh = 0;
  late Future<_ProfileBundle> _profileFuture;
  late final Future<PackageInfo> _packageInfoFuture;
  late final DriverRegistrationStatusWatcher _driverStatusWatcher;
  @override
  void initState() {
    super.initState();
    _packageInfoFuture = PackageInfo.fromPlatform();
    _profileFuture = _load();
    // The same account can be a passenger while its driver documents are
    // awaiting review. Listen for admin approval/rejection without reopening
    // the app or refreshing the entire navigation shell.
    _driverStatusWatcher = DriverRegistrationStatusWatcher(
      userId: widget.service.userId,
      onChanged: _refreshProfile,
    )..start();
  }

  void _refreshProfile() {
    if (!mounted) return;
    setState(() {
      refresh++;
      _profileFuture = _load();
    });
  }

  @override
  void didUpdateWidget(ExpressProfileHubPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.driver != widget.driver ||
        oldWidget.service != widget.service) {
      _profileFuture = _load();
      refresh++;
    }
  }

  @override
  void dispose() {
    _driverStatusWatcher.dispose();
    super.dispose();
  }

  Future<_ProfileBundle> _load() async {
    final userFuture = widget.service.myUser();
    final tripsFuture = widget.service.myTrips();
    final settingsFuture = widget.service.appSettings(forceRefresh: true);
    final championshipFuture = widget.driver
        ? hasActiveDriverChampionship()
        : Future<bool>.value(false);
    final photoFuture = widget.driver
        ? Future<PassengerPhotoState?>.value()
        : PassengerPhotoService(Supabase.instance.client)
            .fetchState()
            .then<PassengerPhotoState?>((state) => state)
            .catchError((Object _) => null);
    Map<String, dynamic>? driverProfile;
    try {
      // El perfil de conductor es una capacidad opcional de la misma cuenta.
      // También lo cargamos en modo Pasajero para mostrar correctamente el
      // onboarding/estado de aprobación sin crear otra identidad.
      driverProfile = await widget.service.myDriverProfile(forceRefresh: true);
    } catch (_) {}
    Map<String,dynamic> manualKyc=const <String,dynamic>{};
    if(driverProfile?['country_code']?.toString().isNotEmpty == true){
      try {
        final raw=await Supabase.instance.client.rpc(
          'driver_kyc_bolivia_review_state');
        if(raw is Map) manualKyc=Map<String,dynamic>.from(raw);
      } catch (_) {
        // Keep account menu available even when KYC service is offline.
      }
    }
    return _ProfileBundle(
      user: await userFuture,
      driverProfile: driverProfile,
      trips: await tripsFuture,
      settings: await settingsFuture,
      manualKyc:manualKyc,
      championshipAvailable: await championshipFuture,
      photo: await photoFuture,
    );
  }

  /// Foto del pasajero: cámara, comprobación y, si no se parece a la anterior,
  /// revisión.
  Future<void> _changePassengerPhoto() async {
    final done =
        await showPassengerPhotoFlow(context, PassengerPhotoKind.profile);
    if (done != true || !mounted) return;
    try {
      await widget.service.myUser(forceRefresh: true);
    } catch (_) {}
    _refreshProfile();
  }

  Future<void> _edit(Map<String, dynamic>? user) async {
    if (!widget.driver) {
      final saved = await editPassengerProfile(context, widget.service, user);
      if (saved && mounted) _refreshProfile();
      return;
    }
    final dial0 = await expressProfileInitialDial(
        Supabase.instance.client, user);
    if (!mounted) return;
    final result = await showExpressEditProfileDialog(
      context,
      initialName: user?['full_name']?.toString() ?? '',
      initialPhone: expressProfileLocalPhone(
          user?['phone']?.toString(), dial0),
      initialDial: dial0,
    );
    if (result == null || !mounted) return;
    final dial = result.dial;
    final nextName = result.name.trim();
    final nextPhone = result.phone.trim();
    final normalized = expressNormalizeWithDial(dial, nextPhone);
    final valid = RegExp(r'^\+?[0-9]{7,15}$').hasMatch(normalized);
    if(nextName.isEmpty || !valid){
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content:Text('Escribe un nombre y un teléfono válidos.')));
      return;
    }
    try {
      final applied = await saveProfileWithPhoneVerification(
        context,
        widget.service,
        fullName:nextName,
        phone:normalized,
        currentName:user?['full_name']?.toString(),
        currentPhone:user?['phone']?.toString(),
      );
      if (applied == null) return;
      _refreshProfile();
      if (!applied && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content:Text('Solicitud enviada. Se aplicará cuando la administración la apruebe.')));
      }
    } on PhoneAlreadyRegisteredException {
      if(mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content:Text(PhoneAlreadyRegisteredException.message)));
    } catch (_) {
      if(mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content:Text('No se pudo guardar tu perfil.')));
    }
  }

  Future<void> _changePhoto() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Cambiar foto de perfil'),
        content: const Text(
          'Elige una foto de tu galería. La administración la revisará y, si la aprueba, será tu nueva foto. Mientras tanto se mantiene la actual.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Elegir foto'),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    final file = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 1200,
      imageQuality: 85,
    );
    if (file == null || !mounted) return;
    final bytes = await file.readAsBytes();
    if (bytes.lengthInBytes > 5 * 1024 * 1024) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('La foto debe pesar menos de 5 MB.')),
        );
      }
      return;
    }
    final name = file.name.toLowerCase();
    final ext = name.endsWith('.png') ? 'png' : name.endsWith('.webp') ? 'webp' : 'jpg';
    final type = ext == 'png' ? 'image/png' : ext == 'webp' ? 'image/webp' : 'image/jpeg';
    try {
      await widget.service.requestDriverPhotoChange(bytes, ext, type);
      if (!mounted) return;
      setState(() => refresh++);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Foto enviada a revisión. Te avisaremos cuando la revisen.'),
      ));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No se pudo enviar la foto. Inténtalo de nuevo.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => _hubSkinned(widget.driver, _buildPage);

  Widget _buildPage(BuildContext context) {
    return SafeArea(
      child: FutureBuilder<_ProfileBundle>(
        key: ValueKey(refresh),
        future: _profileFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData) {
            return const ExpressSkeleton(ExpressSkeletonKind.profile);
          }
          final data = snapshot.data ??
              const _ProfileBundle(
                user: null,
                driverProfile: null,
                trips: <Map<String, dynamic>>[],
                settings: <String, dynamic>{},
              );
          final user = data.user;
          final driverApproval = data.driverProfile?['approval_status']
              ?.toString()
              .trim()
              .toLowerCase();
          final driverOnboardingCompleted =
              data.driverProfile?['onboarding_completed_at']
                      ?.toString()
                      .trim()
                      .isNotEmpty ==
                  true;
          final manualKycRejected =
              data.manualKyc['needs_correction']==true;
          final driverRejected =
              driverApproval == 'rejected' || manualKycRejected;
          final email = Supabase.instance.client.auth.currentUser?.email ?? '';
          final name = user?['full_name']?.toString().trim();
          final displayName = name?.isNotEmpty == true ? name! : 'Usuario Express';
          final completed = data.trips.where((row) => row['status'] == 'completed').length;
          final rating = widget.driver
              ? (data.driverProfile?['rating']?.toString() ?? '5.0')
              : '—';
          final created = DateTime.tryParse(user?['created_at']?.toString() ?? '');
          final memberYear = created?.year.toString() ?? DateTime.now().year.toString();

          if (!widget.driver) {
            return _PassengerProfileBody(
              activeServices: widget.activeServices,
              service: widget.service,
              displayName: displayName,
              email: email,
              photoPath: user?['profile_photo_path']?.toString(),
              onChangePhoto: data.photo?.enabled == true
                  ? _changePassengerPhoto
                  : null,
              avatarPath: data.driverProfile?['profile_photo_path']?.toString(),
              avatarUrl: user?['avatar_url']?.toString(),
              completedTrips: completed,
              memberYear: memberYear,
              modeTitle: (!kIsWeb || ExpressRuntimeChannel.webDriverModeAllowed)
                  ? (data.driverProfile == null
                      ? 'Conducir con Express'
                      : driverApproval == 'approved'
                          ? 'Cambiar de modo'
                          : manualKycRejected
                              ? 'Corregir documentos'
                              : driverApproval == 'rejected'
                                  ? 'Revisar registro de conductor'
                                  : driverOnboardingCompleted
                                      ? 'Solicitud de conductor en revisión'
                                      : 'Continuar registro de conductor')
                  : null,
              onMode: data.driverProfile != null &&
                      driverApproval != 'approved' &&
                      (driverOnboardingCompleted || driverRejected)
                  ? () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => DriverVehicleDocumentsPage(
                            service: widget.service,
                          ),
                        ),
                      ).then((_) {
                        _refreshProfile();
                      })
                  : widget.onSwitchMode,
              onEdit: () => _edit(user),
              onSavedAddresses: widget.onSavedAddresses,
              onSafety: widget.onSafety,
              onExit: widget.onExit,
              onAvisos: widget.onAvisos,
              onRatings: widget.onRatings,
              onSupport: widget.onSupport,
              onPrivacy: widget.onPrivacy,
              onBenefits: widget.onBenefits,
              onStartTripFromHistory: widget.onStartTripFromHistory,
              packageInfoFuture: _packageInfoFuture,
            );
          }

          return ListView(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 30),
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Perfil',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 25, fontWeight: FontWeight.w900),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Ayuda',
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => ExpressHelpPage(
                          service: widget.service,
                          driver: widget.driver,
                        ),
                      ),
                    ),
                    icon: const Icon(Icons.help_outline_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              Center(
                child: widget.driver
                    ? GestureDetector(
                        onTap: _changePhoto,
                        child: Stack(
                          alignment: Alignment.bottomRight,
                          children: [
                            _ProfileHubPortrait(
                              driverPhotoPath: data.driverProfile?['profile_photo_path']?.toString(),
                              fallbackUrl: user?['avatar_url']?.toString(),
                            ),
                            const CircleAvatar(
                              radius: 14,
                              child: Icon(Icons.photo_camera_outlined, size: 16),
                            ),
                          ],
                        ),
                      )
                    : _ProfileHubPortrait(
                        driverPhotoPath: data.driverProfile?['profile_photo_path']?.toString(),
                        fallbackUrl: user?['avatar_url']?.toString(),
                      ),
              ),
              if (widget.driver)
                _ProfileChangeRequestsCard(
                  key: ValueKey('profile-requests-$refresh'),
                  service: widget.service,
                ),
              const SizedBox(height: 10),
              Text(
                displayName,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w900),
              ),
              if (email.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    email,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: _hubMutedText(context)),
                  ),
                ),
              const WhatsAppStatusChip(),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(child: _ProfileStat(value: completed.toString(), label: 'Viajes')),
                  Expanded(child: _ProfileStat(value: rating, label: 'Calificación')),
                  Expanded(child: _ProfileStat(value: memberYear, label: 'Miembro desde')),
                ],
              ),
              const SizedBox(height: 24),
              const Text('Cuenta', style: TextStyle(fontWeight: FontWeight.w900)),
              const SizedBox(height: 8),
              _ProfileMenu(
                items: [
                  _ProfileAction(
                    icon: Icons.person_outline_rounded,
                    title: 'Editar perfil',
                    onTap: () => _edit(user),
                  ),
                  _ProfileAction(
                    icon: Icons.credit_card_outlined,
                    title: 'Métodos de pago',
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) =>
                            ExpressPaymentMethodsPage(
                              service: widget.service,
                              driver: widget.driver,
                            ),
                      ),
                    ),
                  ),
                  _ProfileAction(
                    icon: Icons.account_balance_wallet_outlined,
                    title: 'Mi billetera',
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => ExpressWalletPage(
                          service: widget.service,
                          driver: widget.driver,
                        ),
                      ),
                    ),
                  ),
                  if (widget.driver)
                    _ProfileAction(
                      icon: Icons.fact_check_outlined,
                      title: 'Mis servicios autorizados',
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const DriverWorkPermissionsPage(),
                        ),
                      ).then((_) {
                        _refreshProfile();
                      }),
                    ),
                  if (widget.driver)
                    _ProfileAction(
                      icon: Icons.workspace_premium_outlined,
                      title: data.driverProfile?['country_code']?.toString().toUpperCase() == 'BO'
                          ? 'Plan'
                          : 'Suscripción',
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const DriverSubscriptionPage(),
                        ),
                      ),
                    ),
                  if (widget.driver)
                    _ProfileAction(
                      icon: Icons.military_tech_outlined,
                      title: 'Mi nivel',
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => DriverLevelPage(
                            service: widget.service,
                          ),
                        ),
                      ),
                    ),
                  if (widget.driver && data.championshipAvailable)
                    _ProfileAction(
                      icon: Icons.emoji_events_outlined,
                      title: 'Campeonato Express',
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const DriverChampionshipPage(),
                        ),
                      ),
                    ),
                  if (!widget.driver)
                    _ProfileAction(
                      icon: Icons.location_on_outlined,
                      title: 'Lugares guardados',
                      onTap: widget.onSavedAddresses,
                    ),
                  if (!widget.driver && widget.onMyMarketOrders != null)
                    _ProfileAction(
                      icon: Icons.shopping_bag_outlined,
                      title: 'Mis pedidos de comida y súper',
                      onTap: widget.onMyMarketOrders!,
                    ),
                  _ProfileAction(
                    icon: Icons.history_rounded,
                    title: 'Historial de viajes',
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (historyContext) => ExpressHistoryPage(
                          service: widget.service,
                          driver: widget.driver,
                          onStartTripFromHistory:
                              widget.onStartTripFromHistory == null
                                  ? null
                                  : (route, reverse) {
                                      widget.onStartTripFromHistory!(route, reverse);
                                      // Cierra el historial; el detalle se cierra solo.
                                      if (historyContext.mounted) {
                                        Navigator.pop(historyContext);
                                      }
                                    },
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              const Text('Soporte y seguridad', style: TextStyle(fontWeight: FontWeight.w900)),
              const SizedBox(height: 8),
              _ProfileMenu(
                items: [
                  _ProfileAction(
                    icon: Icons.help_outline_rounded,
                    title: 'Ayuda',
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => ExpressHelpPage(
                          service: widget.service,
                          driver: widget.driver,
                        ),
                      ),
                    ),
                  ),
                  _ProfileAction(
                    icon: Icons.shield_outlined,
                    title: 'Contactos de confianza',
                    onTap: widget.onSafety,
                  ),
                  _ProfileAction(
                    icon: Icons.privacy_tip_outlined,
                    title: 'Privacidad y datos',
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => ExpressPrivacyDataPage(
                          service: widget.service,
                        ),
                      ),
                    ),
                  ),
                  // El cobro con QR de pago solo existe en Bolivia.
                  if (widget.driver &&
                      data.driverProfile?['country_code']
                              ?.toString()
                              .toUpperCase() ==
                          'BO')
                    _ProfileAction(
                      icon: Icons.qr_code_2_rounded,
                      title: 'Mi QR de pago',
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => DriverPaymentQrPage(
                            service: widget.service,
                          ),
                        ),
                      ),
                    ),
                  if (widget.driver)
                    _ProfileAction(
                      icon: Icons.directions_car_outlined,
                      title: 'Vehículo y documentos',
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => DriverVehicleDocumentsPage(
                            service: widget.service,
                          ),
                        ),
                      ).then((_) {
                        _refreshProfile();
                      }),
                    ),
                ],
              ),
              const SizedBox(height: 18),
              _ProfileMenu(
                items: [
                  if (!kIsWeb || ExpressRuntimeChannel.webDriverModeAllowed)
                    _ProfileAction(
                      icon: Icons.swap_horiz_rounded,
                      title: widget.driver
                          ? 'Cambiar de modo'
                          : data.driverProfile == null
                              ? 'Conducir con Express'
                              : driverApproval == 'approved'
                                  ? 'Cambiar de modo'
                                  : manualKycRejected
                                      ? 'Corregir documentos'
                                      : driverApproval == 'rejected'
                                          ? 'Revisar registro de conductor'
                                          : driverOnboardingCompleted
                                              ? 'Solicitud de conductor en revisión'
                                              : 'Continuar registro de conductor',
                      // La opción permanece disponible en Android; la web es
                      // exclusiva de pasajeros y el registro usa su enlace directo.
                      onTap: !widget.driver &&
                              data.driverProfile != null &&
                              driverApproval != 'approved' &&
                              (driverOnboardingCompleted || driverRejected)
                          ? () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => DriverVehicleDocumentsPage(
                                    service: widget.service,
                                  ),
                                ),
                              ).then((_) {
                                _refreshProfile();
                              })
                          : widget.onSwitchMode,
                    ),
                  _ProfileAction(
                    icon: Icons.logout_rounded,
                    title: 'Cerrar sesión',
                    danger: true,
                    onTap: widget.onExit,
                  ),
                ],
              ),
              const SizedBox(height: 18),
              FutureBuilder<PackageInfo>(
                future: _packageInfoFuture,
                builder: (context, snapshot) {
                  final info = snapshot.data;
                  // "Preview" solo en cuentas de prueba; en producción solo la versión.
                  final suffix = ExpressRuntimeChannel.previewMode ? ' · Preview' : '';
                  final label = info == null
                      ? 'Versión…$suffix'
                      : 'Versión ${info.version} (${info.buildNumber})$suffix';
                  return Center(
                    child: Text(
                      label,
                      style: TextStyle(
                        color: _hubMutedText(context),
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  );
                },
              ),
            ],
          );
        },
      ),
    );
  }
}


class ExpressPrivacyDataPage extends StatefulWidget {
  final ExpressService service;

  const ExpressPrivacyDataPage({
    super.key,
    required this.service,
  });

  @override
  State<ExpressPrivacyDataPage> createState() => _ExpressPrivacyDataPageState();
}

class _ExpressPrivacyDataPageState extends State<ExpressPrivacyDataPage> {
  static final Uri _privacyUri = Uri.parse(
    'https://expressviajes.online/privacidad/',
  );
  static final Uri _deleteUri = Uri.parse(
    'https://expressviajes.online/eliminar-cuenta/',
  );

  bool deleting = false;

  Future<void> _open(Uri uri) async {
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No se pudo abrir el enlace.')),
      );
    }
  }

  Future<void> _deleteAccount() async {
    if (deleting) return;

    final continueDelete = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: const Icon(Icons.warning_amber_rounded, color: Colors.redAccent),
        title: const Text('Eliminar cuenta permanentemente'),
        content: const Text(
          'Esta acción elimina tu cuenta de Express y los datos personales '
          'asociados, incluyendo perfil, direcciones guardadas, tokens de '
          'notificación, soporte, calificaciones y actividad vinculada a tu '
          'cuenta. No se puede deshacer.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Colors.redAccent,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Continuar'),
          ),
        ],
      ),
    );
    if (continueDelete != true || !mounted) return;

    final controller = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Confirmación final'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Escribe ELIMINAR para confirmar que deseas borrar tu cuenta.',
            ),
            const SizedBox(height: 14),
            TextField(
              controller: controller,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(
                labelText: 'Escribe ELIMINAR',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Colors.redAccent,
              foregroundColor: Colors.white,
            ),
            onPressed: () {
              Navigator.pop(
                dialogContext,
                controller.text.trim().toUpperCase() == 'ELIMINAR',
              );
            },
            child: const Text('Eliminar definitivamente'),
          ),
        ],
      ),
    );
    controller.dispose();

    if (confirmed != true || !mounted) {
      if (confirmed == false && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('La confirmación no coincide. No se eliminó la cuenta.'),
          ),
        );
      }
      return;
    }

    setState(() => deleting = true);
    try {
      await widget.service.deleteMyAccount();
      try {
        await Supabase.instance.client.auth.signOut(
          scope: SignOutScope.local,
        );
      } catch (_) {}

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Tu cuenta y datos asociados fueron eliminados.'),
        ),
      );
      Navigator.of(context).popUntil((route) => route.isFirst);
    } on AuthException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message)),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'No se pudo eliminar la cuenta. Intenta nuevamente o contacta a soporte.',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => deleting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _hubBackground(context),
      appBar: AppBar(
        title: const Text('Privacidad y datos'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 32),
        children: [
          _HubCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Tus datos en Express',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 8),
                Text(
                  'Express utiliza datos de cuenta, ubicación y servicio para '
                  'operar viajes, seguridad, soporte, notificaciones y las '
                  'funciones que solicitas. Puedes consultar la política '
                  'completa en cualquier momento.',
                  style: TextStyle(
                    color: _hubMutedText(context),
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 14),
                OutlinedButton.icon(
                  onPressed: () => _open(_privacyUri),
                  icon: const Icon(Icons.open_in_new_rounded),
                  label: const Text('Ver política de privacidad'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          _HubCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Eliminación de cuenta',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 8),
                Text(
                  'Puedes eliminar tu cuenta directamente desde esta pantalla. '
                  'También existe una página pública con instrucciones para '
                  'solicitar la eliminación fuera de la aplicación.',
                  style: TextStyle(
                    color: _hubMutedText(context),
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 14),
                OutlinedButton.icon(
                  onPressed: () => _open(_deleteUri),
                  icon: const Icon(Icons.language_rounded),
                  label: const Text('Ver página de eliminación'),
                ),
                const SizedBox(height: 10),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.redAccent,
                    foregroundColor: Colors.white,
                    minimumSize: const Size.fromHeight(50),
                  ),
                  onPressed: deleting ? null : _deleteAccount,
                  icon: deleting
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.delete_forever_outlined),
                  label: Text(
                    deleting ? 'Eliminando…' : 'Eliminar mi cuenta',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          _HubCard(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.mail_outline_rounded, color: _hubBlue),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Consultas de privacidad: soporte@expressdelivery.pro',
                    style: TextStyle(
                      color: _hubMutedText(context),
                      height: 1.45,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ProfileStat extends StatelessWidget {
  final String value;
  final String label;

  const _ProfileStat({required this.value, required this.label});

  @override
  Widget build(BuildContext context) => Column(
        children: [
          Text(value, style: const TextStyle(fontWeight: FontWeight.w900)),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(
              color: _hubMutedText(context),
              fontSize: 10,
            ),
          ),
        ],
      );
}

class _ProfileAction {
  final IconData icon;
  final String title;
  final VoidCallback onTap;
  final bool danger;

  const _ProfileAction({
    required this.icon,
    required this.title,
    required this.onTap,
    this.danger = false,
  });
}

class _ProfileMenu extends StatelessWidget {
  final List<_ProfileAction> items;

  const _ProfileMenu({required this.items});

  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(
          color: _hubSurface(context),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: _hubBorder(context)),
        ),
        child: Column(
          children: [
            for (var i = 0; i < items.length; i++) ...[
              Material(type: MaterialType.transparency, child: ListTile(
                leading: Icon(
                  items[i].icon,
                  color: items[i].danger
                      ? (_hubPax(context)
                          ? PassengerPalette.red
                          : const Color(0xFFF87171))
                      : _hubMutedText(context),
                ),
                title: Text(
                  items[i].title,
                  style: TextStyle(
                    color: items[i].danger
                        ? (_hubPax(context)
                            ? PassengerPalette.red
                            : const Color(0xFFF87171))
                        : _hubText(context),
                    fontWeight: FontWeight.w700,
                  ),
                ),
                trailing: Icon(
                  Icons.chevron_right_rounded,
                  color: _hubMutedText(context),
                ),
                onTap: items[i].onTap,
              )),
              if (i != items.length - 1)
                Divider(
                  height: 1,
                  indent: 55,
                  color: _hubBorder(context),
                ),
            ],
          ],
        ),
      );
}

class ExpressHelpPage extends StatelessWidget {
  final ExpressService service;
  final bool driver;

  const ExpressHelpPage({
    super.key,
    required this.service,
    required this.driver,
  });

  List<Map<String, String>> get _questions {
    if (driver) {
      return const [
        {
          'q': '¿Cómo recibo solicitudes?',
          'a': 'Ponte En línea. Cuando llegue una solicitud compatible, Express abrirá el detalle automáticamente y también enviará una notificación.'
        },
        {
          'q': '¿Qué hago cuando aceptan mi oferta?',
          'a': 'Ve al punto de recogida siguiendo la ruta. Al llegar toca “Llegué”; el pasajero verá un contador de 5 minutos y podrá avisarte con “Ya voy”.'
        },
        {
          'q': '¿Cómo inicio el viaje?',
          'a': 'Cuando el pasajero aborde, solicita su PIN de 4 dígitos. El viaje solo inicia si el PIN es correcto.'
        },
        {
          'q': '¿Cómo funciona mi billetera?',
          'a': 'Los pagos electrónicos se acreditarán a tu billetera. En efectivo, la comisión configurada por Express se descuenta de la billetera.'
        },
        {
          'q': '¿Qué comisión cobra Express?',
          'a': 'La comisión vigente puede variar según tu zona o promociones. Tu billetera muestra cada descuento como un movimiento separado.'
        },
        {
          'q': '¿Puedo cancelar un viaje?',
          'a': 'Sí, antes de iniciar el viaje. Express pedirá un motivo y lo guardará en el detalle del historial.'
        },
      ];
    }
    return const [
      {
        'q': '¿Cómo pido un viaje?',
        'a': 'Selecciona origen y destino, confirma la recogida, elige la categoría y la tarifa. Express buscará conductores cercanos.'
      },
      {
        'q': '¿Cómo sé dónde está el conductor?',
        'a': 'Cuando el conductor esté asignado, el mapa muestra su ubicación y la ruta hacia la recogida. Durante el viaje muestra conductor → destino.'
      },
      {
        'q': '¿Qué pasa cuando el conductor llega?',
        'a': 'Recibirás una notificación y un contador de 5 minutos. Toca “Ya voy” para avisarle al conductor que estás bajando.'
      },
      {
        'q': '¿Para qué sirve el PIN?',
        'a': 'El PIN confirma que abordaste el vehículo correcto. Compártelo con el conductor únicamente cuando estés listo para iniciar el viaje.'
      },
      {
        'q': '¿Qué métodos de pago acepta Express?',
        'a': 'La aplicación muestra únicamente los métodos de pago disponibles para tu viaje y tu zona.'
      },
      {
        'q': '¿Dónde veo mis viajes anteriores?',
        'a': 'Abre Perfil → Historial de viajes o la pestaña Historial. Puedes abrir cada viaje para revisar ruta, tarifa, pago y estado.'
      },
    ];
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _hubBackground(context),
      appBar: AppBar(
        backgroundColor: _hubSurface(context),
        foregroundColor: _hubText(context),
        surfaceTintColor: _hubSurface(context),
        title: const Text('Ayuda', style: TextStyle(fontWeight: FontWeight.w900)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 30),
        children: [
          const Text(
            'Preguntas frecuentes',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 10),
          ..._questions.map(
            (item) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Container(
                decoration: BoxDecoration(
                  color: _hubSurface(context),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: _hubBorder(context)),
                ),
                child: ExpansionTile(
                  iconColor: _hubMutedText(context),
                  collapsedIconColor: _hubMutedText(context),
                  shape: const Border(),
                  collapsedShape: const Border(),
                  title: Text(
                    item['q']!,
                    style: TextStyle(
                      color: _hubText(context),
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  children: [
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        item['a']!,
                        style: TextStyle(
                          color: _hubMutedText(context),
                          height: 1.45,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 18),
          _HubCard(
            child: Column(
              children: [
                Icon(
                  Icons.support_agent_rounded,
                  size: 42,
                  color: _hubMutedText(context),
                ),
                const SizedBox(height: 8),
                const Text(
                  '¿Necesitas más ayuda?',
                  style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17),
                ),
                const SizedBox(height: 4),
                Text(
                  'Abre el Centro Express para revisar avisos, chat y soporte.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: _hubMutedText(context)),
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => ExpressCenterPage(service: service),
                    ),
                  ),
                  icon: const Icon(Icons.chat_bubble_outline_rounded),
                  label: const Text('Contactar soporte'),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          const Text('Legal', style: TextStyle(fontWeight: FontWeight.w900)),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Términos y condiciones'),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => _showLegal(
              context,
              'Términos y condiciones',
              'El uso de Express implica respetar las reglas de seguridad, pagos, cancelaciones y conducta de la plataforma. Para verificar tu identidad se te puede pedir tu carnet boliviano y una selfie, y comparar tu rostro con el carnet. Cuando llueve puede sumarse un adicional por lluvia que ves antes de confirmar. La versión legal publicada por Express es la que prevalece.',
            ),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Privacidad'),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => _showLegal(
              context,
              'Privacidad',
              'Express utiliza datos de cuenta, ubicación y servicio únicamente para operar viajes, seguridad, soporte y funciones de la plataforma según sus políticas aplicables. Si se activa la verificación de identidad, tratamos la foto de tu carnet y tu selfie (dato biométrico) solo para ese fin. Datos del tiempo: MET Norway (CC BY 4.0).',
            ),
          ),
        ],
      ),
    );
  }

  void _showLegal(BuildContext context, String title, String body) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cerrar'),
          ),
        ],
      ),
    );
  }
}

class _HubCard extends StatelessWidget {
  final Widget child;

  const _HubCard({required this.child});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: _hubSurface(context),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: _hubBorder(context)),
          boxShadow: const [
            BoxShadow(
              color: Color(0x08000000),
              blurRadius: 16,
              offset: Offset(0, 6),
            ),
          ],
        ),
        child: child,
      );
}

class _HubInfo extends StatelessWidget {
  final IconData icon;
  final String title;
  final String text;

  const _HubInfo({
    required this.icon,
    required this.title,
    required this.text,
  });

  @override
  Widget build(BuildContext context) => _HubCard(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: _hubBlue),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(fontWeight: FontWeight.w900)),
                  const SizedBox(height: 3),
                  Text(
                    text,
                    style: TextStyle(
                      color: _hubMutedText(context),
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
}

class _HubError extends StatelessWidget {
  final String text;
  final VoidCallback onRetry;

  const _HubError({required this.text, required this.onRetry});

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline_rounded, size: 44),
              const SizedBox(height: 10),
              const Text(
                'No pudimos cargar esta sección.',
                style: TextStyle(fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 6),
              Text(
                ExpressRuntimeChannel.userSafeError(
                  text,
                  fallback: 'Intenta nuevamente.',
                ),
                textAlign: TextAlign.center,
                style: TextStyle(color: _hubMutedText(context)),
              ),
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Reintentar'),
              ),
            ],
          ),
        ),
      );
}
