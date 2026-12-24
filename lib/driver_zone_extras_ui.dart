import 'dart:async';

import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import 'design/passenger_palette.dart';
import 'driver_home_pieces.dart';
import 'driver_notice_sheet.dart';
import 'driver_page_kit.dart';
import 'driver_zone_extras.dart';
import 'services/express_service.dart';

// Adicionales por zona del conductor: estado, selector «Calor / Adicionales»,
// tarjeta de horas, hoja de ayuda y textos (maqueta, pantalla 12).

/// Adicional de un viaje (`my_driver_zone_extra_trip_v1`).
class ZoneExtraTrip {
  final double amount;
  final String status;
  final String zoneName;
  final String currency;
  const ZoneExtraTrip({
    required this.amount,
    required this.status,
    required this.zoneName,
    required this.currency,
  });

  bool get paid => status == 'paid';

  /// Reservado o pagado: es lo único que se anuncia.
  bool get counts => status == 'reserved' || paid;

  static ZoneExtraTrip? parse(Object? raw) {
    if (raw is! Map) return null;
    final amount = double.tryParse('${raw['amount']}') ?? 0;
    if (amount <= 0) return null;
    return ZoneExtraTrip(
      amount: amount,
      status: '${raw['status']}',
      zoneName: '${raw['zone_name'] ?? ''}',
      currency: '${raw['currency'] ?? 'BOB'}',
    );
  }
}

/// Solo los viajes a precio fijo pueden tener adicional; los ofertados, nunca.
bool zoneExtraEligible(Map<String, dynamic> ride) =>
    ride['pricing_mode'] == 'fixed' && ride['_express_delivery'] != true;

String zoneExtraRequestNote(num amount, num fare, String currency) =>
    'Adicional de la zona: ${zoneExtraLabel(amount, currency)} a tu '
    'billetera. Ganas ${driverMoney(fare + amount, currency)} en total.';

/// Título y detalle de la tarjeta de horas.
(String, String) zoneExtraCardText(
  ZoneExtras extras,
  ZoneExtraSlot slot, {
  String? selectedZoneId,
  LatLng? driver,
}) {
  final now = slot.id == extras.currentSlotId;
  final detail = '${now ? 'Ahora' : 'Hoy'}, ${slot.long} · Solo precio fijo';
  if (extras.driverDone) {
    return ('Ya completaste tus adicionales de hoy', detail);
  }
  if (extras.capped) return ('Hoy ya no quedan adicionales', detail);
  String money(num amount) => zoneExtraLabel(amount, extras.currency);
  for (final zone in slot.zones) {
    if (zone.id == selectedZoneId) {
      return ('${zone.name}: ${money(zone.amount)} por viaje', detail);
    }
  }
  final here = driver == null ? null : extras.grid.cellAt(driver);
  double? amount;
  for (final zone in slot.zones) {
    if (here != null && zone.contains(here)) amount = zone.amount;
  }
  if (now) {
    return (
      amount == null
          ? 'Aquí no hay adicional ahora'
          : 'Estás en ${money(amount)} por viaje',
      detail,
    );
  }
  return (
    'Aquí pagará '
        '${amount == null ? 'sin adicional' : '${money(amount)} por viaje'}',
    detail,
  );
}

/// Estado de los adicionales mientras el modo conductor está abierto.
class DriverZoneExtrasController extends ChangeNotifier {
  final ExpressService service;
  final DateTime Function() clock;
  DriverZoneExtrasController(this.service, {this.clock = DateTime.now});

  /// «Calor» o «Adicionales»: se recuerda mientras la app siga abierta.
  static bool preferExtras = true;

  ZoneExtras data = ZoneExtras.off;
  String? _slotId;
  String? selectedZoneId;
  bool _loading = false;
  bool _loaded = false;
  bool _disposed = false;
  Timer? _boundary;
  final Map<String, double> _requests = {};
  final Set<String> _askedRequests = {};
  final Map<String, ZoneExtraTrip?> _trips = {};
  final Map<String, String?> _tripStatus = {};

  bool get showing => data.visible && preferExtras;

  ZoneExtraSlot? get slot {
    for (final s in data.slots) {
      if (s.id == _slotId) return s;
    }
    return null;
  }

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  Future<void> refresh() async {
    if (_loading || _disposed) return;
    _loading = true;
    try {
      apply(ZoneExtras.parse(await service.driverZoneExtras()));
    } catch (_) {
      // Sin la función o sin red no se muestra ningún error.
    } finally {
      _loading = false;
    }
  }

  @visibleForTesting
  void apply(ZoneExtras next) {
    if (_disposed) return;
    final before = data.currentSlotId;
    data = next;
    _loaded = true;
    // Al cambiar de horario la selección vuelve sola a la hora actual.
    if (before != next.currentSlotId || slot == null) {
      _slotId = next.currentSlotId ?? _upcoming(next)?.id;
      if (slot == null && next.slots.isNotEmpty) _slotId = next.slots.first.id;
      selectedZoneId = null;
    }
    _scheduleBoundary();
    _changed();
  }

  int get _minutes => clock().hour * 60 + clock().minute;

  ZoneExtraSlot? _upcoming(ZoneExtras extras) {
    for (final s in extras.slots) {
      if (s.end > _minutes) return s;
    }
    return extras.slots.isEmpty ? null : extras.slots.last;
  }

  void _scheduleBoundary() {
    _boundary?.cancel();
    if (!data.visible) return;
    final now = _minutes;
    final next = [
      for (final s in data.slots) ...[s.start, s.end],
    ].where((m) => m > now);
    if (next.isEmpty) return;
    final wait = next.reduce((a, b) => a < b ? a : b) - now;
    _boundary = Timer(
      Duration(minutes: wait, seconds: 5 - clock().second),
      () => unawaited(refresh()),
    );
  }

  void selectSlot(String id) {
    _slotId = id;
    selectedZoneId = null;
    _changed();
  }

  void toggleZone(String id) {
    selectedZoneId = selectedZoneId == id ? null : id;
    _changed();
  }

  /// Toque en el mapa: elige la zona del cuadrito tocado.
  void tapAt(LatLng point) {
    final current = slot;
    if (!showing || current == null) return;
    final cell = data.grid.cellAt(point);
    for (final zone in current.zones) {
      if (zone.contains(cell)) return toggleZone(zone.id);
    }
  }

  void setPreference(bool extras) {
    preferExtras = extras;
    selectedZoneId = null;
    _changed();
  }

  /// Una sola consulta por lote de solicitudes nuevas, sin frenar su aviso.
  Future<void> ensureRequests(Iterable<Map<String, dynamic>> rides) async {
    if (_loaded && !data.enabled) return;
    final ids = [
      for (final ride in rides)
        if (zoneExtraEligible(ride))
          if (ride['id']?.toString() case final String id
              when !_askedRequests.contains(id))
            id,
    ].take(50).toList();
    if (ids.isEmpty) return;
    _askedRequests.addAll(ids);
    try {
      final amounts = await service.driverZoneExtrasForRequests(ids);
      for (final entry in amounts.entries) {
        final amount = double.tryParse('${entry.value}') ?? 0;
        if (amount > 0) _requests[entry.key] = amount;
      }
      _changed();
    } catch (_) {
      _askedRequests.removeAll(ids);
    }
  }

  /// Aviso de la solicitud; null si no paga adicional.
  String? requestNote(Map<String, dynamic> ride) {
    final amount = _requests[ride['id']?.toString()];
    if (amount == null || !zoneExtraEligible(ride)) return null;
    return zoneExtraRequestNote(
      amount,
      double.tryParse('${ride['proposed_fare']}') ?? 0,
      '${ride['currency'] ?? data.currency}',
    );
  }

  /// Consulta el adicional del viaje al cambiar de estado. Lo que está en curso
  /// se ve hasta terminar, aunque el interruptor se apague.
  Future<ZoneExtraTrip?> ensureTrip(String id, String? status) async {
    if (_tripStatus.containsKey(id) && _tripStatus[id] == status) {
      return _trips[id];
    }
    _tripStatus[id] = status;
    try {
      _trips[id] = ZoneExtraTrip.parse(await service.driverZoneExtraTrip(id));
      _changed();
    } catch (_) {
      _tripStatus.remove(id);
    }
    return _trips[id];
  }

  ZoneExtraTrip? _counted(String? id) {
    final extra = _trips[id];
    return extra != null && extra.counts ? extra : null;
  }

  /// Aviso del viaje en curso.
  String? tripNote(Map<String, dynamic>? trip) {
    final extra = _counted(trip?['id']?.toString());
    return extra == null
        ? null
        : 'Adicional de la zona: '
            '${zoneExtraLabel(extra.amount, extra.currency)} a tu billetera '
            'al terminar.';
  }

  /// Texto del cobro en efectivo; null si no hay adicional.
  String? cashDetail(Map<String, dynamic> trip, String fare) {
    final extra = _counted(trip['id']?.toString());
    return extra == null
        ? null
        : 'Al pasajero cóbrale solo $fare. Express te suma '
            '${driverMoney(extra.amount, extra.currency)} de adicional en tu '
            'billetera.';
  }

  @override
  void dispose() {
    _disposed = true;
    _boundary?.cancel();
    super.dispose();
  }
}

/// Totales ganados para la Billetera. Null si no hay nada que mostrar.
Future<({double today, double week, String currency})?> loadZoneExtrasEarned(
  ExpressService service, {
  DateTime? now,
}) async {
  try {
    final at = now ?? DateTime.now();
    final today = DateTime(at.year, at.month, at.day);
    final end = DateTime(at.year, at.month, at.day + 1);
    final monday = DateTime(at.year, at.month, at.day - (at.weekday - 1));
    final (enabled, day, week) = await (
      service
          .driverZoneExtras()
          .then((v) => v['enabled'] == true, onError: (Object _) => false),
      service.driverZoneExtrasEarned(today, end),
      service.driverZoneExtrasEarned(monday, end),
    ).wait;
    double total(Map<String, dynamic> m) =>
        double.tryParse('${m['total']}') ?? 0;
    // El dinero ya ganado se ve aunque la función se apague.
    if (!enabled && total(week) <= 0) return null;
    return (
      today: total(day),
      week: total(week),
      currency: '${week['currency'] ?? day['currency'] ?? 'BOB'}',
    );
  } catch (_) {
    return null;
  }
}

/// Aviso blanco bajo la cabecera: «+ Bs 2 en tu billetera». Se va solo.
void showDriverZoneExtraPaid(BuildContext context, ZoneExtraTrip extra) {
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (context) => Positioned(
      top: MediaQuery.paddingOf(context).top + 68,
      left: 12,
      right: 12,
      child: IgnorePointer(
        child: Material(
          type: MaterialType.transparency,
          child: Semantics(
            liveRegion: true,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              decoration: BoxDecoration(
                color: PassengerPalette.surface(context),
                borderRadius: BorderRadius.circular(20),
                boxShadow: driverFloatShadow,
              ),
              child: Row(
                children: [
                  Builder(builder: (context) {
                    final (back, ink) =
                        driverToneColors(context, DriverTone.ok);
                    return CircleAvatar(
                      radius: 18,
                      backgroundColor: back,
                      child: Icon(Icons.check_rounded, size: 22, color: ink),
                    );
                  }),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${zoneExtraLabel(extra.amount, extra.currency)} '
                          'en tu billetera',
                          style: TextStyle(
                            color: PassengerPalette.text(context),
                            fontSize: 16,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        Text(
                          'Adicional de la zona ${extra.zoneName}',
                          style: TextStyle(
                            color: PassengerPalette.muted(context),
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
  Overlay.of(context, rootOverlay: true).insert(entry);
  Timer(const Duration(seconds: 4), () {
    entry.remove();
    entry.dispose();
  });
}

/// Selector «Calor / Adicionales» sobre el mapa.
class DriverZoneExtrasSwitch extends StatelessWidget {
  final bool extras;
  final ValueChanged<bool> onChanged;
  const DriverZoneExtrasSwitch({
    super.key,
    required this.extras,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    Widget option(bool value, String label) {
      final on = extras == value;
      return Semantics(
        button: true,
        selected: on,
        child: Material(
          color: on ? PassengerPalette.blue : Colors.transparent,
          shape: const StadiumBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => onChanged(value),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 40),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 15),
                child: Center(
                  widthFactor: 1,
                  heightFactor: 1,
                  child: Text(
                    label,
                    style: TextStyle(
                      color:
                          on ? Colors.white : PassengerPalette.text(context),
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Semantics(
      container: true,
      label: 'Qué ver en el mapa',
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: PassengerPalette.surface(context),
            borderRadius: BorderRadius.circular(24),
            boxShadow: driverFloatShadow,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              option(false, 'Calor'),
              const SizedBox(width: 4),
              option(true, 'Adicionales'),
            ],
          ),
        ),
      ),
    );
  }
}

/// Tarjeta con lo que paga la zona, la barra de horas y la ayuda.
class DriverZoneExtrasCard extends StatelessWidget {
  final DriverZoneExtrasController controller;
  final LatLng? driver;
  const DriverZoneExtrasCard({
    super.key,
    required this.controller,
    required this.driver,
  });

  @override
  Widget build(BuildContext context) {
    final slot = controller.slot;
    if (slot == null) return const SizedBox.shrink();
    final (title, detail) = zoneExtraCardText(
      controller.data,
      slot,
      selectedZoneId: controller.selectedZoneId,
      driver: driver,
    );
    final slots = controller.data.slots;
    Widget hour(ZoneExtraSlot s) {
      final on = s.id == slot.id;
      return Semantics(
        button: true,
        selected: on,
        child: Material(
          color: on ? PassengerPalette.blue : Colors.transparent,
          borderRadius: BorderRadius.circular(20),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => controller.selectSlot(s.id),
            child: SizedBox(
              height: 44,
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    s.short,
                    maxLines: 1,
                    style: TextStyle(
                      color:
                          on ? Colors.white : PassengerPalette.text(context),
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      decoration: BoxDecoration(
        color: PassengerPalette.surface(context),
        borderRadius: BorderRadius.circular(24),
        boxShadow: driverFloatShadow,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        color: PassengerPalette.text(context),
                        fontSize: 17,
                        height: 1.2,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      detail,
                      style: TextStyle(
                        color: PassengerPalette.muted(context),
                        fontSize: 13,
                        height: 1.3,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                tooltip: 'Cómo funcionan los adicionales',
                constraints:
                    const BoxConstraints.tightFor(width: 44, height: 44),
                padding: EdgeInsets.zero,
                onPressed: () => showDriverZoneExtrasHelp(context),
                icon: Icon(Icons.help_outline_rounded,
                    size: 24, color: PassengerPalette.muted(context)),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: PassengerPalette.soft(context),
              borderRadius: BorderRadius.circular(22),
            ),
            // Hasta 5 horarios se reparten el ancho; con más, se deslizan.
            child: slots.length <= 5
                ? Row(
                    children: [
                      for (final s in slots) Expanded(child: hour(s)),
                    ],
                  )
                : SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final s in slots)
                          SizedBox(width: 64, child: hour(s)),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

/// Hoja «Cómo funcionan los adicionales».
Future<void> showDriverZoneExtrasHelp(BuildContext context) =>
    showDriverSheet<void>(context, plain: true, builder: (context) {
      Widget step(IconData icon, String title, String text) => Padding(
            padding: const EdgeInsets.only(bottom: 18),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: PassengerPalette.accentSoft(context),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon,
                      size: 23, color: PassengerPalette.accent(context)),
                ),
                const SizedBox(width: 13),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          color: PassengerPalette.text(context),
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        text,
                        style: TextStyle(
                          color: PassengerPalette.muted(context),
                          fontSize: 14,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
      return [
        Text(
          'Cómo funcionan los adicionales',
          style: TextStyle(
            color: PassengerPalette.text(context),
            fontSize: 22,
            fontWeight: FontWeight.w900,
          ),
        ),
        const SizedBox(height: 18),
        step(Icons.sell_rounded, 'Solo viajes a precio fijo',
            'Los viajes con oferta no suman adicional.'),
        step(
            Icons.place_rounded,
            'Cuenta dónde recoges',
            'Ganas el adicional de la zona donde sube el pasajero, no el de '
                'la zona donde lo dejas.'),
        step(Icons.schedule_rounded, 'Cambian con la hora',
            'Toca otra hora para ver qué zonas van a pagar más y organizarte.'),
        step(
            Icons.account_balance_wallet_rounded,
            'Van a tu billetera',
            'Se suman al completar el viaje. No se pueden retirar: los usas en '
                'tu suscripción, comisiones y compras en Express.'),
        DriverSheetButton(
          label: 'Entendido',
          onPressed: () => Navigator.pop(context),
        ),
      ];
    });
