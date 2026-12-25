/// «Repartidor» y «Seguimiento» dentro de «Gestionar pedido» del local.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import 'restaurant_ui.dart';
import 'shipping_data.dart';
import 'shipping_tracking.dart';
import 'shipping_widgets.dart';

/// Estados del pedido con el repartidor en camino.
const _moving = {'driver_assigned', 'picked_up', 'delivering'};

/// Con el repartidor a menos de esto del local, antes de recoger, está «En el local».
const _atStoreMeters = 80;

/// Una posición más vieja que esto ya no da tiempos (como en «En curso» del cliente).
const _staleAfter = Duration(minutes: 5);

class MerchantOrderCourier extends StatefulWidget {
  const MerchantOrderCourier({
    super.key,
    required this.orderId,
    required this.code,
    required this.detail,
    required this.status,
    required this.deps,
    required this.onStatusChanged,
  });
  final String orderId;
  final String code;

  /// El detalle abierto: al recargarse, también se recarga el repartidor.
  final Object detail;
  final String status;
  final ShippingDeps deps;

  /// El pedido avanzó y el detalle todavía no lo sabe.
  final VoidCallback onStatusChanged;

  @override
  State<MerchantOrderCourier> createState() => _MerchantOrderCourierState();
}

class _MerchantOrderCourierState extends State<MerchantOrderCourier>
    with AutomaticKeepAliveClientMixin {
  Map<String, dynamic>? _data;
  Timer? _poll;
  bool _loading = false;
  bool _again = false;
  bool _failed = false;
  bool _bigMap = false;
  String? _announced;

  late final ShipRoadRoute _route = _road();
  late final ShipRoadRoute _toStore = _road();

  /// Posición con la que se encuadró el mapa: cambia solo cuando el repartidor se sale.
  LatLng? _framed;

  /// Se redibuja el mapa grande cuando llegan datos nuevos.
  final _changes = ValueNotifier<int>(0);

  ShippingDeps get _deps => widget.deps;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(MerchantOrderCourier old) {
    super.didUpdateWidget(old);
    if (!identical(old.detail, widget.detail) || old.status != widget.status) _load();
  }

  ShipRoadRoute _road() => ShipRoadRoute(
        deps: _deps,
        active: () => mounted && _moving.contains(widget.status),
        visible: () => mounted && _visible,
        onRoute: () {
          if (!mounted) return;
          setState(() {});
          _changes.value++;
        },
      );

  @override
  void dispose() {
    _route.dispose();
    _toStore.dispose();
    _poll?.cancel();
    _changes.dispose();
    super.dispose();
  }

  bool get _visible {
    final app = WidgetsBinding.instance.lifecycleState;
    if (app != null && app != AppLifecycleState.resumed) return false;
    // El mapa grande tapa esta pantalla, pero se sigue mirando.
    if (_bigMap) return true;
    return TickerMode.valuesOf(context).enabled && (ModalRoute.of(context)?.isCurrent ?? true);
  }

  /// Sondeo solo mientras haya un repartidor en camino.
  void _schedule() {
    final on = _moving.contains(widget.status) && shipMap(_data?['driver']).isNotEmpty;
    if (!on) {
      _poll?.cancel();
      _poll = null;
    } else {
      _poll ??= Timer.periodic(const Duration(seconds: 5), (_) {
        if (mounted && _visible) _load();
      });
    }
  }

  Future<void> _load() async {
    if (widget.status == 'cancelled' || widget.status == 'rejected') {
      _route.stop();
      _toStore.stop();
      _schedule();
      return;
    }
    if (_loading) {
      _again = true;
      return;
    }
    _loading = true;
    try {
      final raw =
          await _deps.rpc('marketplace_order_courier_v1', {'p_order_id': widget.orderId});
      if (!mounted) return;
      final data = shipMap(raw);
      setState(() {
        _data = data;
        _failed = false;
      });
      _changes.value++;
      final status = shipText(data['status']);
      final step = '${widget.status}>$status';
      if (status.isNotEmpty && status != widget.status && step != _announced) {
        _announced = step;
        widget.onStatusChanged();
      }
      _loadRoutes(data);
    } catch (_) {
      // Sin la función o sin red el pedido se ve igual; lo ya cargado se conserva.
      if (mounted) setState(() => _failed = true);
    } finally {
      _loading = false;
      if (mounted) {
        _schedule();
        if (_again) {
          _again = false;
          unawaited(_load());
        }
      }
    }
  }

  static LatLng? _point(Map<String, dynamic> live, String who) =>
      shipPoint(live['${who}_latitude'], live['${who}_longitude']);

  void _loadRoutes(Map<String, dynamic> data) {
    final live = shipMap(data['live']);
    final store = _point(live, 'store'), dest = _point(live, 'destination');
    final driver = _point(live, 'driver');
    final moving = _moving.contains(widget.status);
    if (store == null || dest == null) {
      _route.stop();
      _toStore.stop();
      return;
    }
    // Entregado no hay coordenadas; con el pedido activo se pide la ruta al cliente.
    moving ? _route.request(store, dest) : _route.stop();
    if (widget.status == 'driver_assigned' && driver != null) {
      _toStore.request(driver, store, every: const Duration(seconds: 30));
    } else {
      _toStore.stop();
    }
  }

  /// Lo que se sabe del repartidor en este momento.
  ({String stage, String? note, String? big, String? small}) _now(Map<String, dynamic> live) {
    final driver = _point(live, 'driver');
    final toStore = widget.status == 'driver_assigned';
    final target = _point(live, toStore ? 'store' : 'destination');
    final stage = toStore ? 'Va camino al local' : 'Va camino al cliente';
    final at = shipTime(live['driver_updated_at']);
    if (driver == null) {
      return (stage: stage, note: 'Esperando la ubicación del repartidor…', big: null, small: null);
    }
    final age = at == null ? null : _deps.now().difference(at);
    if (age == null || age >= _staleAfter) {
      final ago = age == null
          ? 'Ubicación sin hora de actualización'
          : age.inHours < 1
              ? 'Ubicación actualizada hace ${age.inMinutes} min'
              : 'Última ubicación disponible hace ${age.inHours} h';
      return (stage: stage, note: ago, big: null, small: null);
    }
    if (target == null) return (stage: stage, note: null, big: null, small: null);
    final eta = shipEta(driver, target);
    if (toStore && eta.km * 1000 <= _atStoreMeters) {
      return (stage: 'En el local', note: null, big: 'En el local', small: 'esperando el pedido');
    }
    return (
      stage: '$stage · unos ${eta.minutes} min',
      note: null,
      big: '${eta.minutes} min',
      small: toStore ? 'hasta el local' : 'hasta el cliente · ${eta.km.toStringAsFixed(1)} km',
    );
  }

  Widget _map(Map<String, dynamic> live, {VoidCallback? onBig, double radius = 14}) {
    final now = _now(live);
    final store = _point(live, 'store')!;
    final driver = _point(live, 'driver');
    final toStore = widget.status == 'driver_assigned';
    final dest = _point(live, 'destination')!;
    _framed = shipFramed(_framed, [store, dest, ..._route.points], driver);
    return ShipTrackingMap(
      tiles: _deps.tiles,
      radius: radius,
      from: store,
      to: dest,
      route: _route.points,
      alsoFit: [if (_framed != null) _framed!],
      driver: driver,
      toPickup: toStore && driver != null ? _toStore.points : null,
      routeColor: toStore ? shipLineGray : shipGreen,
      big: now.big,
      small: now.small,
      onBig: onBig,
    );
  }

  Future<void> _openBigMap() async {
    _bigMap = true;
    await showShipBigMap(context,
        title: 'Pedido #${widget.code}',
        changes: _changes,
        map: (context) {
          final live = shipMap(_data?['live']);
          // Se entregó o se apagó con el mapa abierto.
          if (!_moving.contains(widget.status) || live.isEmpty) {
            return const Center(child: Text('El seguimiento terminó.'));
          }
          return _map(live, radius: 0);
        });
    _bigMap = false;
  }

  Widget _tracking(Map<String, dynamic> live) {
    final now = _now(live);
    final hasMap = _point(live, 'store') != null && _point(live, 'destination') != null;
    return RCard(
      padding: const EdgeInsets.all(8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const ShipCap('SEGUIMIENTO'),
            Text(now.stage, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            if (now.note != null) Text(now.note!, style: shipMuted13),
            if (_failed)
              const Text('No se pudo actualizar el mapa. Reintentando…', style: shipMuted13),
          ]),
        ),
        if (hasMap) SizedBox(height: 240, child: _map(live, onBig: _openBigMap)),
      ]),
    );
  }

  /// Recorrido con horas de un pedido ya entregado.
  Widget _history(Map<String, dynamic> data) {
    const titles = {
      'assigned': 'Repartidor asignado',
      'picked_up': 'Recogió el pedido',
      'delivered': 'Entregado',
    };
    final events = [
      for (final e in shipList(data['events']))
        if (titles.containsKey(e['key'])) e,
    ];
    if (events.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: RCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const ShipCap('SEGUIMIENTO'),
          for (final (i, e) in events.indexed)
            ShipTimelineStep(
                title: titles[e['key']]!,
                time: shipClock(e['at']),
                done: true,
                last: i == events.length - 1),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final data = _data;
    final driver = shipMap(data?['driver']);
    if (data == null ||
        shipText(driver['name']).isEmpty ||
        widget.status == 'cancelled' ||
        widget.status == 'rejected') {
      return const SizedBox.shrink();
    }
    final active = _moving.contains(widget.status);
    final liveOn = data['live_enabled'] == true;
    final live = shipMap(data['live']);
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        ShipDriverCard(
            // Entregado o ya sin llamadas: nunca queda un teléfono de antes.
            driver: active ? driver : {...driver, 'phone': null},
            open: _deps.open),
        if (liveOn && active && live.isNotEmpty) ...[
          const SizedBox(height: 14),
          _tracking(live),
        ],
        if (liveOn && widget.status == 'delivered') _history(data),
      ]),
    );
  }
}
