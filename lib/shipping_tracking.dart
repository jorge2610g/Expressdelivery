/// Piezas del seguimiento de un repartidor: ficha, mapa en vivo, mapa grande y recorrido.
/// Las usan los envíos (`shipping_detail.dart`) y «Gestionar pedido» del local.
library;

import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import 'design/express_tokens.dart';
import 'restaurant_courier_live_map.dart' show courierVehicleLabel;
import 'restaurant_ui.dart';
import 'shipping_data.dart';
import 'shipping_widgets.dart';

/// Una ruta por calles. Sin ella no hay línea (nunca una recta) y se reintenta sola, cada vez
/// más espaciado, mientras la pantalla se vea y el envío o pedido siga activo.
class ShipRoadRoute {
  ShipRoadRoute({
    required this.deps,
    required this.active,
    required this.visible,
    required this.onRoute,
  });
  final ShippingDeps deps;
  final bool Function() active;
  final bool Function() visible;
  final VoidCallback onRoute;

  static const _waits = [5, 15, 30, 60];

  /// La última ruta buena: un fallo posterior no la borra.
  List<LatLng> points = const [];

  /// Duración de esa ruta, si el proveedor la da.
  double? seconds;
  (LatLng, LatLng)? _wanted;
  (LatLng, LatLng)? _done;
  DateTime? _doneAt;
  Timer? _retry;
  int _failures = 0;

  /// Cambia al descartar lo pedido: una respuesta anterior ya no se aplica.
  int _generation = 0;
  bool _busy = false;
  bool _closed = false;

  /// Pide la ruta de [from] a [to]; con [every], no antes de ese tiempo desde la anterior.
  void request(LatLng from, LatLng to, {Duration every = Duration.zero}) {
    if (_done == (from, to)) return;
    final at = _doneAt;
    if (at != null && deps.now().difference(at) < every) return;
    _wanted = (from, to);
    // Con un reintento pendiente se espera: saldrá con los puntos más nuevos.
    if (!_busy && _retry == null) unawaited(_fetch());
  }

  Future<void> _fetch() async {
    final wanted = _wanted;
    if (_closed || wanted == null) return;
    _busy = true;
    final generation = _generation;
    var found = const <LatLng>[];
    double? duration;
    try {
      final r = await deps.route(wanted.$1, wanted.$2);
      // La recta de respaldo del proveedor viene sin distancia: no es una ruta.
      if (r.meters != null) found = r.points;
      duration = r.seconds;
    } catch (_) {}
    _busy = false;
    if (_closed) return;
    if (generation != _generation) {
      // Se descartó mientras respondía: si ya hay otro punto pedido, se atiende.
      if (_wanted != null && _retry == null) unawaited(_fetch());
      return;
    }
    if (found.length > 1) {
      points = found;
      seconds = duration;
      _done = wanted;
      _doneAt = deps.now();
      _failures = 0;
      onRoute();
    } else if (active()) {
      _wait(_waits[min(_failures++, _waits.length - 1)]);
    }
  }

  void _wait(int seconds) {
    _retry = Timer(Duration(seconds: seconds), () {
      _retry = null;
      if (!active()) return;
      if (visible()) {
        unawaited(_fetch());
      } else {
        _wait(seconds);
      }
    });
  }

  /// El primer intento falló fuera de aquí: vuelve a pedirla tras la primera espera.
  void retry(LatLng from, LatLng to) {
    stop();
    _done = null;
    _wanted = (from, to);
    _failures = 1;
    _wait(_waits.first);
  }

  /// Deja de pedirla (ya no hace falta); la ruta conseguida se conserva.
  void stop() {
    _generation++;
    _retry?.cancel();
    _retry = null;
    _wanted = null;
    _failures = 0;
  }

  void dispose() {
    _closed = true;
    stop();
  }
}

/// El repartidor entra en el encuadre; solo se vuelve a encuadrar cuando se sale de él.
LatLng? shipFramed(LatLng? framed, List<LatLng> shown, LatLng? driver) {
  if (driver == null) return framed;
  final points = [...shown, if (framed != null) framed];
  return LatLngBounds.fromPoints(points).contains(driver) ? framed : driver;
}

/// Ficha del repartidor con «Llamar» y «WhatsApp» si hay teléfono.
class ShipDriverCard extends StatelessWidget {
  const ShipDriverCard({
    super.key,
    required this.driver,
    required this.open,
    this.actions = const [],
    this.footer = const [],
  });
  final Map<String, dynamic> driver;
  final Future<bool> Function(Uri uri) open;

  /// Botones después de los de teléfono (el chat de un envío).
  final List<Widget> actions;

  /// Líneas al final de la tarjeta.
  final List<Widget> footer;

  @override
  Widget build(BuildContext context) {
    final name = shipText(driver['name']);
    final phone = shipText(driver['phone']);
    final rating = shipNum(driver['rating']);
    final sub = [
      if (rating != null && rating > 0) '★ ${rating.toStringAsFixed(1)}',
      shipText(driver['vehicle']).isNotEmpty
          ? shipText(driver['vehicle'])
          : shipText(driver['vehicle_type']).isEmpty
              ? ''
              : courierVehicleLabel(driver['vehicle_type']),
      if (shipText(driver['plate']).isNotEmpty) 'Placa ${shipText(driver['plate'])}',
    ].where((s) => s.isNotEmpty).join(' · ');
    final buttons = <Widget>[
      if (phone.isNotEmpty) ...[
        OutlinedButton.icon(
            onPressed: () => open(Uri(scheme: 'tel', path: phone)),
            icon: const Icon(Icons.call_rounded, size: 18),
            label: const Text('Llamar')),
        OutlinedButton.icon(
            onPressed: () =>
                open(Uri.https('wa.me', '/${phone.replaceAll(RegExp(r'\D'), '')}')),
            icon: const Icon(Icons.chat_rounded, size: 18),
            label: const Text('WhatsApp')),
      ],
      ...actions,
    ];
    return RCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const ShipCap('REPARTIDOR'),
        Row(children: [
          Container(
            width: 46,
            height: 46,
            alignment: Alignment.center,
            decoration: const BoxDecoration(shape: BoxShape.circle, gradient: RUi.heroGradient),
            child: Text(name.substring(0, 1).toUpperCase(),
                style: const TextStyle(
                    color: Colors.white, fontSize: 19, fontWeight: FontWeight.w900)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              Text(sub, style: shipMuted13),
            ]),
          ),
        ]),
        if (buttons.isNotEmpty) ...[
          const SizedBox(height: 12),
          if (shipWide(context))
            Row(children: [
              for (final (i, b) in buttons.indexed) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(child: b),
              ],
            ])
          else
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (final (i, b) in buttons.indexed) ...[if (i > 0) const SizedBox(height: 8), b],
            ]),
        ],
        ...footer,
      ]),
    );
  }
}

/// Mapa del recorrido: recogida, destino y repartidor. Con [big] se ve el tiempo y «En vivo».
class ShipTrackingMap extends StatelessWidget {
  const ShipTrackingMap({
    super.key,
    required this.from,
    required this.to,
    this.tiles = true,
    this.route = const [],
    this.driver,
    this.toPickup,
    this.showRoute = true,
    this.routeColor = shipLineGray,
    this.big,
    this.small,
    this.onBig,
    this.radius = 14,
    this.alsoFit = const [],
  });
  final LatLng from;
  final LatLng to;
  final bool tiles;

  /// Ruta de la recogida al destino; vacía = sin línea.
  final List<LatLng> route;
  final LatLng? driver;

  /// Tramo del repartidor a la recogida (en naranja); null = no se dibuja.
  final List<LatLng>? toPickup;
  final bool showRoute;
  final Color routeColor;
  final String? big;
  final String? small;
  final VoidCallback? onBig;
  final double radius;

  /// Más puntos que tienen que verse, además de la recogida, el destino y la ruta.
  final List<LatLng> alsoFit;

  @override
  Widget build(BuildContext context) {
    final pickup = toPickup;
    return ShipMap(
      tiles: tiles,
      radius: radius,
      fit: [from, to, ...route, ...alsoFit],
      lines: [
        if (pickup != null && pickup.length > 1)
          Polyline(points: pickup, strokeWidth: 6, color: shipOrange),
        if (showRoute && route.length > 1)
          Polyline(
              points: route,
              strokeWidth: 6,
              color: routeColor),
      ],
      markers: [
        shipPin(from, Icons.storefront_rounded, shipOrange),
        shipPin(to, Icons.home_rounded, shipGreen),
        if (driver != null) shipPin(driver!, Icons.two_wheeler_rounded, RUi.blue),
      ],
      overlays: [
        if (big != null) ...[
          Positioned(
            left: 12,
            top: 12,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 8)]),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(big!, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
                Text(small!,
                    style: const TextStyle(fontSize: 12, color: ExpressColors.textMuted)),
              ]),
            ),
          ),
          const Positioned(right: 12, top: 12, child: _LiveChip()),
        ],
        if (onBig != null)
          Positioned(right: 8, bottom: 8, child: ShipBigMapButton(onTap: onBig!)),
      ],
    );
  }
}

/// El mapa en grande; se redibuja cuando cambia [changes].
Future<void> showShipBigMap(
  BuildContext context, {
  required String title,
  required Listenable changes,
  required WidgetBuilder map,
}) {
  final wide = shipWide(context);
  return showDialog<void>(
    context: context,
    builder: (context) => Dialog(
      constraints: const BoxConstraints(),
      insetPadding: wide ? const EdgeInsets.all(28) : EdgeInsets.zero,
      shape: wide
          ? RoundedRectangleBorder(borderRadius: BorderRadius.circular(18))
          : const RoundedRectangleBorder(),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1000),
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 8, 8),
            child: Row(children: [
              Expanded(
                child: Text(title,
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
              ),
              IconButton(
                  tooltip: 'Cerrar',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close)),
            ]),
          ),
          Expanded(
            child: ListenableBuilder(listenable: changes, builder: (context, _) => map(context)),
          ),
        ]),
      ),
    ),
  );
}

class _LiveChip extends StatelessWidget {
  const _LiveChip();

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
        decoration:
            BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(99)),
        child: const Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.circle, size: 8, color: shipGreen),
          SizedBox(width: 4),
          Text('En vivo',
              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: shipGreen)),
        ]),
      );
}

/// Un paso del recorrido con su hora.
class ShipTimelineStep extends StatelessWidget {
  const ShipTimelineStep({
    super.key,
    required this.title,
    required this.time,
    this.place,
    this.last = false,
    this.now = false,
    this.bad = false,
    this.done = false,
  });
  final String title;
  final String time;
  /// Null = sin segunda línea.
  final String? place;
  final bool last;
  final bool now;
  final bool bad;
  final bool done;

  @override
  Widget build(BuildContext context) {
    final lit = done || now || bad;
    return IntrinsicHeight(
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(
          width: 22,
          child: Column(children: [
            Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: bad
                    ? RUi.red
                    : done
                        ? shipGreen
                        : now
                            ? RUi.blue
                            : shipSoftGray,
                boxShadow:
                    now ? const [BoxShadow(color: Color(0xFFC6D6F8), spreadRadius: 4)] : null,
              ),
              child: done
                  ? const Icon(Icons.check, size: 13, color: Colors.white)
                  : bad
                      ? const Icon(Icons.close, size: 13, color: Colors.white)
                      : null,
            ),
            if (!last)
              Expanded(child: Container(width: 3, color: done ? shipGreen : shipSoftGray)),
          ]),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Padding(
            padding: EdgeInsets.only(bottom: last ? 0 : 16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  child: Text(title,
                      style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: bad
                              ? RUi.red
                              : now
                                  ? RUi.blue
                                  : done
                                      ? ExpressColors.text
                                      : shipLineGray)),
                ),
                if (lit)
                  Text(time, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
              ]),
              if (place != null)
                Text(place!,
                    style: TextStyle(
                        fontSize: 13, color: lit ? ExpressColors.textMuted : shipLineGray)),
            ]),
          ),
        ),
      ]),
    );
  }
}
