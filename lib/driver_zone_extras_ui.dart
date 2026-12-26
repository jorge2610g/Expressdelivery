import 'dart:async';

import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import 'design/passenger_palette.dart';
import 'driver_home_pieces.dart';
import 'driver_notice_sheet.dart';
import 'driver_page_kit.dart';
import 'driver_zone_extras.dart';
import 'services/express_service.dart';

// Adicionales por zona del conductor: estado, tarjeta de horas, hoja de ayuda
// y textos (maqueta, pantalla 12).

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

/// Quién paga (precio fijo u ofertado) lo decide el servidor.
bool zoneExtraEligible(Map<String, dynamic> ride) =>
    ride['_express_delivery'] != true;

String zoneExtraRequestNote(
  num amount,
  num fare,
  String currency, {
  bool fixed = true,
}) =>
    'Adicional de la zona: ${zoneExtraLabel(amount, currency)} a tu '
    'billetera. ${fixed ? 'Ganas ${driverMoney(fare + amount, currency)} en total.' : 'Se suma a lo que acuerden.'}';

/// Título y detalle de la tarjeta. [slot] null es ahora.
(String, String) zoneExtraCardText(
  ZoneExtras extras, {
  ZoneExtraSlot? slot,
  String? selectedZoneId,
  LatLng? driver,
}) {
  final kind = !extras.paysRides
      ? 'Envíos'
      : extras.fixedOnly
          ? 'Precio fijo'
          : 'Precio fijo y ofertados';
  ZoneExtraSlot? current;
  for (final s in extras.slots) {
    if (s.id == extras.currentSlotId) current = s;
  }
  final amounts = extras.amounts(slot);
  ZonePlace? selected;
  for (final p in extras.places) {
    if (p.id == selectedZoneId) selected = p;
  }
  final here = driver == null ? null : extras.placeAt(driver);
  final place = selected ?? here;
  String when() {
    if (slot != null) {
      final text = slot.long;
      return '${text[0].toUpperCase()}${text.substring(1)} · $kind';
    }
    if (place?.source == 'demand' && amounts.containsKey(place!.id)) {
      return 'Ahora · Piden mucho aquí · $kind';
    }
    return current == null
        ? 'Ahora · $kind'
        : 'Ahora, ${current.long} · $kind';
  }

  if (extras.driverDone) {
    return ('Ya completaste tus adicionales de hoy', when());
  }
  if (extras.capped) return ('Hoy ya no quedan adicionales', when());
  String money(num amount) =>
      '+ ${zoneExtraShortMoney(amount, extras.currency)}';
  final amount = amounts[place?.id];
  if (place != null && amount != null) {
    final name = selected == null ? 'Estás en ${place.name}' : place.name;
    return ('$name · ${money(amount)} por viaje', when());
  }
  final title = place == null
      ? 'Aquí no hay adicional${slot == null ? ' ahora' : ''}'
      : '${place.name} · sin adicional${slot == null ? ' ahora' : ''}';
  if (selected != null || slot != null || driver == null) {
    return (title, when());
  }
  // El barrio con adicional más cercano al conductor.
  ZonePlace? nearest;
  var best = double.infinity;
  for (final p in extras.places) {
    if (!amounts.containsKey(p.id)) continue;
    final meters = zoneRingMeters(p.ring, driver);
    if (meters < best) {
      best = meters;
      nearest = p;
    }
  }
  return (
    title,
    nearest == null
        ? when()
        : 'Más cerca: ${nearest.name} ${money(amounts[nearest.id]!)}',
  );
}

/// Estado de los adicionales mientras el modo conductor está abierto.
class DriverZoneExtrasController extends ChangeNotifier {
  final ExpressService service;
  final DateTime Function() clock;
  DriverZoneExtrasController(this.service, {this.clock = DateTime.now});

  ZoneExtras data = ZoneExtras.off;

  /// Otra hora que se está mirando; null es ahora.
  String? _slotId;
  String? selectedZoneId;
  bool _loading = false;
  bool _loaded = false;
  bool _disposed = false;
  Timer? _boundary;
  String _paying = '';
  final Map<String, double> _requests = {};
  final Set<String> _askedRequests = {};
  final Map<String, ZoneExtraTrip?> _trips = {};
  final Map<String, String?> _tripStatus = {};

  /// Ya se sabe si esta ciudad usa adicionales (o la consulta falló). Hasta
  /// entonces no se pinta el calor normal: aparecería y se borraría enseguida.
  bool answered = false;

  bool get showing => data.visible;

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
      apply(ZoneExtras.parse(
          await service.driverZoneExtras().timeout(const Duration(seconds: 10))));
    } catch (_) {
      // Sin la función o sin red no se muestra ningún error.
      if (!answered) {
        answered = true;
        _changed();
      }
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
    answered = true;
    // Al cambiar de horario la vista vuelve sola a la hora actual.
    if (before != next.currentSlotId || slot == null) _slotId = null;
    if (!next.places.any((p) => p.id == selectedZoneId)) selectedZoneId = null;
    // Si cambia lo que paga, las solicitudes se vuelven a consultar.
    final paying = '${next.enabled}${next.amounts()}';
    if (paying != _paying) {
      _paying = paying;
      _askedRequests.clear();
    }
    _scheduleBoundary();
    _changed();
  }

  int get _minutes => clock().hour * 60 + clock().minute;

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

  /// Elegir la hora actual es volver a «Ahora».
  void selectSlot(String? id) {
    _slotId = id == data.currentSlotId ? null : id;
    selectedZoneId = null;
    _changed();
  }

  void toggleZone(String id) {
    selectedZoneId = selectedZoneId == id ? null : id;
    _changed();
  }

  /// Toque en el mapa: elige el barrio tocado.
  void tapAt(LatLng point) {
    if (!showing) return;
    final place = data.placeAt(point);
    if (place != null) toggleZone(place.id);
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
      ids.forEach(_requests.remove);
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
    // Con los dos modos, un ofertado no paga adicional.
    if (data.fixedOnly &&
        ride['pricing_mode'] != 'fixed' &&
        ride['service_mode'] != 'parcel') {
      return null;
    }
    return zoneExtraRequestNote(
      amount,
      double.tryParse('${ride['proposed_fare']}') ?? 0,
      '${ride['currency'] ?? data.currency}',
      fixed: ride['pricing_mode'] == 'fixed',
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

const _darkCard = Color(0xF5131A2A);
const _darkSoft = Color(0xFF1F2940);
const _darkText = Color(0xFFFFFFFF);
const _darkMuted = Color(0xFFA9B6CF);
// Con texto blanco encima, 4,5:1 como mínimo.
const _darkBlue = Color(0xFF1F66DD);
const _darkChipText = Color(0xFFD5DEEF);

/// Tarjeta con lo que paga el barrio, la barra de horas y la ayuda.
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
    final data = controller.data;
    if (!data.visible) return const SizedBox.shrink();
    final slot = controller.slot;
    // La tarjeta sigue el tema de la app.
    final dark = PassengerPalette.isDark(context);
    final text = dark ? _darkText : PassengerPalette.ink;
    final muted = dark ? _darkMuted : PassengerPalette.inkSoft;
    final chipOn = dark ? _darkBlue : PassengerPalette.blue;
    final (title, detail) = zoneExtraCardText(
      data,
      slot: slot,
      selectedZoneId: controller.selectedZoneId,
      driver: driver,
    );
    final slots = data.slots;
    final hasCurrent = slots.any((s) => s.id == data.currentSlotId);
    final chips = <(String?, String)>[
      // Entre horarios, «Ahora» es la vuelta.
      if (slots.isNotEmpty && !hasCurrent) (null, 'Ahora'),
      for (final s in slots) (s.id, s.short),
    ];
    Widget hour((String?, String) chip) {
      final (id, label) = chip;
      final on = slot == null
          ? id == (hasCurrent ? data.currentSlotId : null)
          : id == slot.id;
      return Semantics(
        button: true,
        selected: on,
        child: Material(
          color: on ? chipOn : Colors.transparent,
          borderRadius: BorderRadius.circular(20),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => controller.selectSlot(id),
            child: SizedBox(
              height: 44,
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    maxLines: 1,
                    style: TextStyle(
                      color: on
                          ? _darkText
                          : (dark ? _darkChipText : PassengerPalette.ink),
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
        color: dark ? _darkCard : PassengerPalette.surface(context),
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
                        color: text,
                        fontSize: 16.5,
                        height: 1.2,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      detail,
                      style: TextStyle(
                        color: muted,
                        fontSize: 12.5,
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
                onPressed: () =>
                    showDriverZoneExtrasHelp(context, fixedOnly: data.fixedOnly),
                icon: Icon(
                  Icons.help_outline_rounded,
                  size: 24,
                  color: muted,
                ),
              ),
            ],
          ),
          if (chips.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: dark ? _darkSoft : PassengerPalette.gray,
                borderRadius: BorderRadius.circular(22),
              ),
              // Hasta 5 horarios se reparten el ancho; con más, se deslizan.
              child: chips.length <= 5
                  ? Row(
                      children: [
                        for (final c in chips) Expanded(child: hour(c)),
                      ],
                    )
                  : SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (final c in chips)
                            SizedBox(width: 64, child: hour(c)),
                        ],
                      ),
                    ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Hoja «Cómo funcionan los adicionales».
Future<void> showDriverZoneExtrasHelp(BuildContext context,
        {bool fixedOnly = false}) =>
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
        step(
            Icons.local_fire_department_rounded,
            'El azul muestra dónde piden',
            'Si en un barrio faltan conductores, el adicional se enciende '
                'solo; cuando llegan, se apaga. También puede haber horarios '
                'fijos.'),
        step(
            Icons.sell_rounded,
            fixedOnly ? 'Precio fijo' : 'Precio fijo y ofertados',
            '${fixedOnly ? 'No cuenta en ofertados.' : 'Cuenta en los dos.'} '
                'Si en un barrio coinciden horario y demanda, se paga el '
                'mayor, no la suma.'),
        step(
            Icons.place_rounded,
            'Cuenta dónde recoges',
            'Ganas el adicional del barrio donde sube el pasajero, no el de '
                'donde lo dejas.'),
        step(
            Icons.account_balance_wallet_rounded,
            'Van a tu billetera',
            'Se pagan al terminar el viaje. No se pueden retirar: los usas en '
                'tu suscripción, comisiones y compras en Express.'),
        step(
            Icons.speed_rounded,
            'Tienen un tope',
            'Hay un máximo por día. Al llegar, el mapa deja de ofrecerlos '
                'hasta mañana.'),
        DriverSheetButton(
          label: 'Entendido',
          onPressed: () => Navigator.pop(context),
        ),
      ];
    });
