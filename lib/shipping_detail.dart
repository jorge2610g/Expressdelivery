/// Seguimiento de un envío (J8 a J11 y J20) y sus ventanas: mapa grande, compartir y chat
/// (J12 y J14).
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import 'design/express_skeleton.dart';
import 'design/express_tokens.dart';
import 'restaurant_courier_page.dart' show courierShareWhatsApp;
import 'restaurant_courier_live_map.dart' show courierQuickReplies, courierVehicleLabel;
import 'restaurant_ui.dart';
import 'shipping_controller.dart';
import 'shipping_data.dart';
import 'shipping_widgets.dart';

class ShippingDetail extends StatefulWidget {
  const ShippingDetail({
    super.key,
    required this.controller,
    required this.id,
    required this.onRepeat,
    this.padding,
  });
  final ShippingController controller;
  final String id;
  final void Function(Map<String, dynamic> detail) onRepeat;
  final EdgeInsets? padding;

  @override
  State<ShippingDetail> createState() => ShippingDetailState();
}

class ShippingDetailState extends State<ShippingDetail> {
  Map<String, dynamic>? _detail;
  Map<String, dynamic>? _live;
  String? _error;
  Timer? _poll;
  Timer? _tick;
  String? _rowStage;
  int _generation = 0;
  bool _sharing = false;
  bool _cancelling = false;

  List<LatLng> _route = const [];
  List<LatLng> _toPickup = const [];
  String? _routeKey;
  DateTime? _liveRouteAt;
  /// Enlace temporal de cada foto, por su ruta.
  final Map<String, String> _photoUrls = {};
  int _messages = 0;
  String? _messageTrip;
  StreamSubscription<List<Map<String, dynamic>>>? _messageSub;

  /// Se redibuja el mapa grande cuando llegan datos nuevos.
  final _mapChanges = ValueNotifier<int>(0);

  ShippingController get _c => widget.controller;
  ShippingDeps get _deps => _c.deps;

  @override
  void initState() {
    super.initState();
    _rowStage = shipText(_c.row(widget.id)?['stage']);
    _c.addListener(_onController);
    reload();
    _poll = Timer.periodic(const Duration(seconds: 5), (_) {
      final d = _detail;
      // Lo terminado ya no cambia.
      if (d != null && shipmentStage(d).finished) return;
      reload(quiet: true);
    });
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      final d = _detail;
      if (mounted && d != null && shipmentStage(d) == ShipmentStage.searching) setState(() {});
    });
  }

  @override
  void dispose() {
    _c.removeListener(_onController);
    _poll?.cancel();
    _tick?.cancel();
    _messageSub?.cancel();
    _mapChanges.dispose();
    super.dispose();
  }

  void _onController() {
    final stage = shipText(_c.row(widget.id)?['stage']);
    if (stage.isNotEmpty && _rowStage != null && stage != _rowStage) reload(quiet: true);
    _rowStage = stage;
    if (mounted) setState(() {});
  }

  Future<void> reload({bool quiet = false}) async {
    final generation = ++_generation;
    if (!quiet) setState(() => _error = null);
    try {
      final d = await _c.repo.detail(widget.id);
      if (!mounted || generation != _generation) return;
      setState(() {
        _detail = d;
        _error = null;
      });
      unawaited(_loadRoute(d));
      unawaited(_loadLive(d));
      unawaited(_loadPhotos(d));
      _watchMessages(d);
    } catch (e) {
      if (mounted && generation == _generation && _detail == null) {
        setState(() => _error = shippingError(e));
      }
    }
  }

  LatLng? _originOf(Map<String, dynamic> d) {
    final o = shipMap(d['origin']);
    return shipPoint(o['lat'], o['lng']);
  }

  LatLng? _destOf(Map<String, dynamic> d) {
    final o = shipMap(d['dest']);
    return shipPoint(o['lat'], o['lng']);
  }

  Future<void> _loadRoute(Map<String, dynamic> d) async {
    final from = _originOf(d), to = _destOf(d);
    if (from == null || to == null) return;
    final key = '$from$to';
    if (key == _routeKey) return;
    _routeKey = key;
    var points = [from, to];
    try {
      final r = await _deps.route(from, to);
      if (r.points.length > 1) points = r.points;
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _route = points;
    });
    _mapChanges.value++;
  }

  Future<void> _loadLive(Map<String, dynamic> d) async {
    final stage = shipmentStage(d);
    final moving = stage == ShipmentStage.accepted ||
        stage == ShipmentStage.waiting ||
        stage == ShipmentStage.onWay;
    if (!moving || d['ride_request_id'] == null) {
      if (_live != null && mounted) setState(() => _live = null);
      return;
    }
    try {
      final live = await _c.repo.live(d['ride_request_id'] as Object);
      if (!mounted) return;
      final on = live['feature_enabled'] != false && live['active'] == true;
      setState(() => _live = on ? live : null);
      _mapChanges.value++;
      if (!on || stage != ShipmentStage.accepted) return;
      final driver = shipPoint(live['driver_latitude'], live['driver_longitude']);
      final from = _originOf(d);
      final now = _deps.now();
      if (driver == null || from == null) return;
      if (_liveRouteAt != null && now.difference(_liveRouteAt!).inSeconds < 30) return;
      _liveRouteAt = now;
      var points = [driver, from];
      try {
        final r = await _deps.route(driver, from);
        if (r.points.length > 1) points = r.points;
      } catch (_) {}
      if (!mounted) return;
      setState(() => _toPickup = points);
      _mapChanges.value++;
    } catch (_) {}
  }

  Future<void> _loadPhotos(Map<String, dynamic> d) async {
    for (final photo in shipmentPhotos(d)) {
      final path = photo.path;
      if (path.isEmpty || _photoUrls.containsKey(path)) continue;
      // Si falla se reintenta en la próxima carga.
      final url = await _deps.proofUrl(path);
      if (!mounted) return;
      if (url != null) setState(() => _photoUrls[path] = url);
    }
  }

  void _watchMessages(Map<String, dynamic> d) {
    final trip = d['can_chat'] == true ? shipText(d['trip_id']) : '';
    if (trip == (_messageTrip ?? '')) return;
    _messageSub?.cancel();
    _messageTrip = trip;
    if (trip.isEmpty) return;
    try {
      _messageSub = _deps.messages(trip).listen((rows) {
        if (mounted) setState(() => _messages = rows.length);
      }, onError: (_) {});
    } catch (_) {}
  }

  // ---- Acciones ----

  Future<void> _share(Map<String, dynamic> d) async {
    if (_sharing) return;
    setState(() => _sharing = true);
    try {
      final token = await _c.repo.share(widget.id);
      if (!mounted) return;
      setState(() => _sharing = false);
      await showDialog<void>(
        context: context,
        builder: (_) => ShipmentShareDialog(
            recipient: d['recipient_name'],
            phone: d['recipient_phone'],
            token: token,
            open: _deps.open),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _sharing = false);
      shipSnack(context, shippingError(e));
    }
  }

  Future<void> _cancel() async {
    if (_cancelling) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Cancelar solicitud'),
        content: const Text('Se dejará de buscar un repartidor para este envío.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false), child: const Text('Volver')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Cancelar envío')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _cancelling = true);
    try {
      await _c.repo.cancel(widget.id);
      // El envío abierto no desaparece: la lista pasa a «Cancelados».
      if (_c.filter == ShipmentFilter.active) _c.filter = ShipmentFilter.cancelled;
      await reload(quiet: true);
      await _c.refresh(quiet: true);
    } catch (e) {
      if (mounted) shipSnack(context, shippingError(e));
    } finally {
      if (mounted) setState(() => _cancelling = false);
    }
  }

  // ---- Pantalla ----

  @override
  Widget build(BuildContext context) {
    final d = _detail;
    if (d == null) {
      return _error == null
          ? const ExpressSkeleton(ExpressSkeletonKind.cards)
          : ShipRetry(message: _error!, onRetry: reload);
    }
    final wide = shipWide(context);
    final stage = shipmentStage(d);
    final driver = shipMap(d['driver']);
    final events = <String, Object?>{
      for (final e in shipList(d['events'])) shipText(e['key']): e['at'],
    };
    final recorrido = RCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const ShipCap('RECORRIDO'),
        ShipmentTimeline(detail: d, events: events),
      ]),
    );
    final photos = shipmentPhotos(d);
    final left = [recorrido, if (photos.isNotEmpty) _photos(d, photos)];
    final right = [_points(d), _package(d)];
    Widget column(List<Widget> items) =>
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final (i, w) in items.indexed) ...[if (i > 0) const SizedBox(height: 14), w],
        ]);
    return RefreshIndicator(
      onRefresh: () => reload(quiet: true),
      child: ListView(
        key: ValueKey('det-${widget.id}'),
        padding: widget.padding ?? EdgeInsets.all(wide ? 18 : 14),
        children: [
          // Una sola columna de bloques: todos quedan armados aunque no se vean.
          Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _header(d),
            const SizedBox(height: 14),
            if (stage == ShipmentStage.cancelled)
              RCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const ShipCap('MOTIVO'),
                  Text(shipText(d['cancel_reason']),
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                ]),
              )
            else if (_originOf(d) != null && _destOf(d) != null)
              _mapCard(d),
            if (driver.isNotEmpty && shipText(driver['name']).isNotEmpty) ...[
              const SizedBox(height: 14),
              _driverCard(d, driver),
            ],
            const SizedBox(height: 14),
            if (wide)
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: column(left)),
                const SizedBox(width: 14),
                Expanded(child: column(right)),
              ])
            else
              column([...left, ...right]),
          ]),
        ],
      ),
    );
  }

  Widget _header(Map<String, dynamic> d) {
    final wide = shipWide(context);
    final stage = shipmentStage(d);
    final color = shipmentColor(stage);
    final currency = '${d['currency'] ?? _c.currency}';
    final title = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('${stage.label} · ${shipAgo(d['created_at'], _deps.now())}'.toUpperCase(),
          style: TextStyle(
              fontSize: 12, letterSpacing: .5, fontWeight: FontWeight.w800, color: color)),
      const SizedBox(height: 4),
      Text('#${d['code']}',
          style: const TextStyle(fontSize: 28, height: 1.2, fontWeight: FontWeight.w900)),
      const SizedBox(height: 2),
      Text(shipText(d['recipient_name']),
          style: const TextStyle(color: ExpressColors.textSoft)),
    ]);
    final cost = Column(
        crossAxisAlignment: wide ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          const Text('Costo del envío',
              style: TextStyle(fontSize: 12.5, color: ExpressColors.textMuted)),
          Text(shipMoney(d['fee'], currency),
              style: const TextStyle(fontSize: 28, height: 1.25, fontWeight: FontWeight.w900)),
          RChip(shipmentPayerLabel(d['payer'])),
        ]);
    Widget wideButton(Widget b) => SizedBox(width: double.infinity, child: b);
    Widget? action;
    if (stage == ShipmentStage.completed || stage == ShipmentStage.cancelled) {
      action = wideButton(OutlinedButton.icon(
          onPressed: () => widget.onRepeat(d),
          icon: const Icon(Icons.refresh_rounded),
          label: const Text('Repetir envío')));
    } else if (stage == ShipmentStage.expired) {
      action = wideButton(FilledButton.icon(
          onPressed: () => widget.onRepeat(d),
          icon: const Icon(Icons.refresh_rounded),
          label: const Text('Volver a pedir')));
    } else if (stage == ShipmentStage.searching) {
      if (d['can_cancel'] != false) {
        action = TextButton(
            onPressed: _cancelling ? null : _cancel,
            style: TextButton.styleFrom(foregroundColor: RUi.red),
            child: const Text('Cancelar envío'));
      }
    } else if (d['can_share'] != false) {
      action = wideButton(FilledButton.icon(
          onPressed: _sharing ? null : () => _share(d),
          icon: const Icon(Icons.share_outlined),
          label: Text(_sharing ? 'Creando enlace…' : 'Compartir seguimiento')));
    }
    return RCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (wide)
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: title),
            const SizedBox(width: 12),
            cost,
          ])
        else ...[title, const SizedBox(height: 12), cost],
        const SizedBox(height: 16),
        if (stage == ShipmentStage.cancelled)
          const RChip('Envío cancelado', color: RUi.red)
        else if (stage == ShipmentStage.expired)
          const RChip('Sin repartidor', color: RUi.red)
        else
          ShipProgress(stage: stage),
        if (action != null) ...[const SizedBox(height: 14), action],
      ]),
    );
  }

  Widget _map(Map<String, dynamic> d, {VoidCallback? onBig, double radius = 14}) {
    final stage = shipmentStage(d);
    final from = _originOf(d)!, to = _destOf(d)!;
    final live = _live;
    final driver =
        live == null ? null : shipPoint(live['driver_latitude'], live['driver_longitude']);
    final points = _route.length > 1 ? _route : [from, to];
    final lineColor = stage == ShipmentStage.onWay || stage == ShipmentStage.completed
        ? shipGreen
        : shipLineGray;
    String? big, small;
    if (driver != null) {
      switch (stage) {
        case ShipmentStage.accepted:
          big = '${shipEta(driver, from).minutes} min';
          small = 'hasta la recogida';
        case ShipmentStage.waiting:
          big = 'En la recogida';
          small = 'esperando el paquete';
        case ShipmentStage.onWay:
          final eta = shipEta(driver, to);
          big = '${eta.minutes} min';
          small = 'hasta el destinatario · ${eta.km.toStringAsFixed(1)} km';
        default:
          break;
      }
    }
    return ShipMap(
      tiles: _deps.tiles,
      radius: radius,
      fit: [from, to, ..._route],
      lines: [
        if (stage == ShipmentStage.accepted && driver != null)
          Polyline(
              points: _toPickup.length > 1 ? _toPickup : [driver, from],
              strokeWidth: 6,
              color: shipOrange),
        if (stage != ShipmentStage.searching && stage != ShipmentStage.expired)
          Polyline(points: points, strokeWidth: 6, color: lineColor),
      ],
      markers: [
        shipPin(from, Icons.storefront_rounded, shipOrange),
        shipPin(to, Icons.home_rounded, shipGreen),
        if (driver != null) shipPin(driver, Icons.two_wheeler_rounded, RUi.blue),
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
                Text(big, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
                Text(small!,
                    style: const TextStyle(fontSize: 12, color: ExpressColors.textMuted)),
              ]),
            ),
          ),
          const Positioned(right: 12, top: 12, child: _LiveChip()),
        ],
        if (onBig != null)
          Positioned(right: 8, bottom: 8, child: ShipBigMapButton(onTap: onBig)),
      ],
    );
  }

  Widget _mapCard(Map<String, dynamic> d) {
    final stage = shipmentStage(d);
    final end = shipTime(d['expires_at']);
    final created = shipTime(d['created_at']);
    Widget? searching;
    if (stage == ShipmentStage.searching && end != null) {
      final left = end.difference(_deps.now());
      final total = created == null ? 0 : end.difference(created).inSeconds;
      searching = Padding(
        padding: const EdgeInsets.fromLTRB(4, 12, 4, 2),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Expanded(
              child: Text('Buscando repartidor…',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
            ),
            Text(shipCountdown(left),
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
          ]),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(9),
            child: LinearProgressIndicator(
              value: total <= 0 ? 0 : (left.inSeconds / total).clamp(0.0, 1.0),
              minHeight: 8,
              color: RUi.amber,
              backgroundColor: shipSoftGray,
            ),
          ),
          const SizedBox(height: 4),
          const Text('Ofreciendo a repartidores cercanos.',
              style: TextStyle(fontSize: 12, color: ExpressColors.textMuted)),
        ]),
      );
    }
    return RCard(
      padding: const EdgeInsets.all(8),
      child: Column(children: [
        SizedBox(height: 240, child: _map(d, onBig: _openBigMap)),
        if (searching != null) searching,
      ]),
    );
  }

  void _openBigMap() {
    final wide = shipWide(context);
    showDialog<void>(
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
                  child: Text('Envío #${_detail!['code']}',
                      style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                ),
                IconButton(
                    tooltip: 'Cerrar',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close)),
              ]),
            ),
            Expanded(
              child: ValueListenableBuilder(
                valueListenable: _mapChanges,
                builder: (_, __, ___) => _map(_detail!, radius: 0),
              ),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _driverCard(Map<String, dynamic> d, Map<String, dynamic> driver) {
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
    final canChat = d['can_chat'] == true && shipText(d['trip_id']).isNotEmpty;
    final buttons = <Widget>[
      if (phone.isNotEmpty) ...[
        OutlinedButton.icon(
            onPressed: () => _deps.open(Uri(scheme: 'tel', path: phone)),
            icon: const Icon(Icons.call_rounded, size: 18),
            label: const Text('Llamar')),
        OutlinedButton.icon(
            onPressed: () => _deps.open(
                Uri.https('wa.me', '/${phone.replaceAll(RegExp(r'\D'), '')}')),
            icon: const Icon(Icons.chat_rounded, size: 18),
            label: const Text('WhatsApp')),
      ],
      if (canChat)
        OutlinedButton.icon(
            onPressed: () => showDialog<void>(
                  context: context,
                  builder: (_) => ShipmentChatDialog(
                      deps: _deps, tripId: shipText(d['trip_id']), driverName: name),
                ),
            icon: const Icon(Icons.forum_outlined, size: 18),
            label: Text(_messages > 0 ? 'Chat · $_messages' : 'Chat')),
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
      ]),
    );
  }

  String _when(Object? at) {
    final time = shipTime(at);
    if (time == null) return '';
    return shipSameDay(at, _deps.now())
        ? 'Hoy a las ${shipClock(at)}'
        : 'El ${time.day}/${time.month} a las ${shipClock(at)}';
  }

  /// Fotos al recoger y al entregar, una al lado de la otra.
  Widget _photos(Map<String, dynamic> d, List<ShipmentPhoto> photos) => RCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const ShipCap('FOTOS DEL ENVÍO'),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (var i = 0; i < 2; i++) ...[
              if (i > 0) const SizedBox(width: 10),
              Flexible(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 240),
                  child: i < photos.length ? _photo(photos[i]) : const SizedBox.shrink(),
                ),
              ),
            ],
          ]),
          if (shipmentStage(d) == ShipmentStage.completed) ...[
            const SizedBox(height: 10),
            Text('Recibió ${shipText(d['recipient_name'])}',
                style: const TextStyle(fontWeight: FontWeight.w700)),
          ],
        ]),
      );

  Widget _photo(ShipmentPhoto photo) {
    final url = _photoUrls[photo.path];
    final when = _when(photo.at);
    final taken = photo.path.isNotEmpty;
    Widget box = ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: ColoredBox(
        color: const Color(0xFFEEF1F5),
        child: !taken
            ? const Center(
                child: Icon(Icons.no_photography_outlined,
                    size: 40, color: Color(0xFF98A2B3)))
            : url == null
                ? const Center(
                    child: Icon(Icons.shopping_bag_outlined,
                        size: 48, color: Color(0xFF98A2B3)))
                : Image.network(
                    url,
                    fit: BoxFit.cover,
                    semanticLabel: 'Foto ${photo.label.toLowerCase()}',
                    errorBuilder: (_, __, ___) => const Icon(Icons.shopping_bag_outlined,
                        size: 48, color: Color(0xFF98A2B3)),
                  ),
      ),
    );
    if (taken && url != null) {
      box = Semantics(
        button: true,
        label: 'Ver la foto ${photo.label.toLowerCase()} en grande',
        child: GestureDetector(
          onTap: () => showDialog<void>(
              context: context,
              builder: (_) =>
                  ShipmentPhotoDialog(title: photo.label, when: when, url: url)),
          child: MouseRegion(cursor: SystemMouseCursors.click, child: box),
        ),
      );
    }
    return Column(
        key: ValueKey('foto-${photo.label}'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AspectRatio(aspectRatio: 4 / 3, child: SizedBox.expand(child: box)),
          const SizedBox(height: 8),
          Text(photo.label, style: const TextStyle(fontWeight: FontWeight.w700)),
          if (when.isNotEmpty) Text(when, style: shipMuted13),
          if (!taken) Text('Sin foto: ${photo.skipReason}', style: shipMuted13),
        ]);
  }

  Widget _point(IconData icon, String title, String address, String person, String phone,
          [String reference = '']) =>
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
              color: ExpressColors.blueInk, borderRadius: BorderRadius.circular(10)),
          child: Icon(icon, size: 19, color: RUi.blue),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title,
                style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: ExpressColors.textMuted)),
            Text(address, style: const TextStyle(fontWeight: FontWeight.w700)),
            if (person.isNotEmpty) Text(person, style: shipMuted13),
            if (phone.isNotEmpty) Text(phone, style: shipMuted13),
            if (reference.isNotEmpty)
              Text('«$reference»',
                  style: const TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w700, color: Color(0xFFB45309))),
          ]),
        ),
        if (phone.isNotEmpty)
          IconButton(
              tooltip: 'Llamar a $person',
              color: RUi.blue,
              onPressed: () => _deps.open(Uri(scheme: 'tel', path: phone)),
              icon: const Icon(Icons.call_rounded)),
      ]);

  Widget _points(Map<String, dynamic> d) {
    final origin = shipMap(d['origin']), dest = shipMap(d['dest']);
    final title = shipText(d['origin_title']);
    return RCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const ShipCap('RECOGER Y ENTREGAR'),
        _point(
            Icons.storefront_rounded,
            title.isEmpty ? 'Recoger' : 'Recoger · $title',
            shipText(origin['address']),
            shipText(origin['contact']),
            shipText(origin['phone'])),
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 12),
          child: Divider(height: 1, color: shipSoftGray),
        ),
        _point(
            Icons.place_outlined,
            'Entregar',
            shipText(d['dest_address'] ?? dest['address']),
            shipText(d['recipient_name']),
            shipText(d['recipient_phone']),
            shipText(d['dest_reference'])),
      ]),
    );
  }

  Widget _package(Map<String, dynamic> d) {
    final currency = '${d['currency'] ?? _c.currency}';
    final fee = shipNum(d['fee']) ?? 0;
    final value = shipNum(d['package_value']) ?? 0;
    final companyPays = d['payer'] != 'recipient';
    Widget pair(String a, String b) => Padding(
          padding: const EdgeInsets.only(top: 7),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(a, style: const TextStyle(color: ExpressColors.textSoft)),
            const SizedBox(width: 12),
            Expanded(
                child: Text(b,
                    textAlign: TextAlign.right,
                    style: const TextStyle(fontWeight: FontWeight.w700))),
          ]),
        );
    final notes = shipText(d['notes']);
    return RCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const ShipCap('PAQUETE Y PAGO'),
        pair('Qué es', shipText(d['description'])),
        pair('Tamaño', shipmentSizeLabel(d['size'])),
        if (notes.isNotEmpty) pair('Nota', notes),
        pair('Costo del envío', shipMoney(fee, currency)),
        pair('Quién paga', companyPays ? 'La empresa' : 'El destinatario'),
        if (value > 0) pair('Valor del paquete', shipMoney(value, currency)),
        if (shipmentStage(d) != ShipmentStage.cancelled &&
            shipmentStage(d) != ShipmentStage.expired) ...[
          const SizedBox(height: 12),
          ShipCollections(
              currency: currency,
              lines: shipmentCollections(
                  fee: fee, companyPays: companyPays, packageValue: value)),
        ],
      ]),
    );
  }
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

/// Una foto del envío, o el motivo por el que el repartidor no pudo tomarla.
typedef ShipmentPhoto = ({String label, String path, Object? at, String skipReason});

/// Las fotos que hay del envío; una etapa sin foto ni motivo no deja hueco.
List<ShipmentPhoto> shipmentPhotos(Map<String, dynamic> detail) {
  final photos = shipMap(detail['photos']);
  final out = <ShipmentPhoto>[];
  for (final (key, label) in const [('pickup', 'Al recoger'), ('delivery', 'Al entregar')]) {
    final p = shipMap(photos[key]);
    final path = shipText(p['path']), reason = shipText(p['skip_reason']);
    if (path.isEmpty && reason.isEmpty) continue;
    out.add((label: label, path: path, at: p['at'], skipReason: reason));
  }
  return out;
}

/// La foto en grande.
class ShipmentPhotoDialog extends StatelessWidget {
  const ShipmentPhotoDialog(
      {super.key, required this.title, required this.when, required this.url});
  final String title;
  final String when;
  final String url;

  @override
  Widget build(BuildContext context) => Dialog(
        constraints: const BoxConstraints(maxWidth: 720),
        insetPadding: const EdgeInsets.all(16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        clipBehavior: Clip.antiAlias,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title,
                      style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                  if (when.isNotEmpty) Text(when, style: shipMuted13),
                ]),
              ),
              IconButton(
                  tooltip: 'Cerrar',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close)),
            ]),
          ),
          Flexible(
            child: InteractiveViewer(
              child: Image.network(
                url,
                fit: BoxFit.contain,
                semanticLabel: 'Foto ${title.toLowerCase()}',
                errorBuilder: (_, __, ___) => const Padding(
                  padding: EdgeInsets.all(48),
                  child: Icon(Icons.shopping_bag_outlined,
                      size: 64, color: Color(0xFF98A2B3)),
                ),
              ),
            ),
          ),
        ]),
      );
}

/// Recorrido con horas.
class ShipmentTimeline extends StatelessWidget {
  const ShipmentTimeline({super.key, required this.detail, required this.events});
  final Map<String, dynamic> detail;
  final Map<String, Object?> events;

  @override
  Widget build(BuildContext context) {
    final d = detail;
    final stage = shipmentStage(d);
    final stopped = stage == ShipmentStage.cancelled || stage == ShipmentStage.expired;
    final origin = shipMap(d['origin']);
    final from = [shipText(d['origin_title']), shipText(origin['address'])]
        .where((s) => s.isNotEmpty)
        .join(' · ');
    final driver = shipText(shipMap(d['driver'])['name']);
    final who = driver.isEmpty ? '' : shipFirstName(driver);
    String at(String key) => shipClock(events[key]);
    final steps = <(String, String, String)>[
      ('Pedido', at('requested'), from),
      if (stage == ShipmentStage.cancelled)
        ('Cancelado', at('cancelled'), shipText(d['cancel_reason']))
      else if (stage == ShipmentStage.expired)
        ('Sin repartidor', shipClock(d['expires_at']), 'Nadie aceptó a tiempo')
      else ...[
        (
          who.isEmpty ? 'Buscando repartidor' : '$who aceptó',
          at('assigned'),
          who.isEmpty ? 'Ofreciendo a repartidores cercanos' : 'Va a recoger'
        ),
        ('Llegó a la recogida', at('arrived_pickup'), from),
        ('Recogió el paquete', at('picked_up'), from),
        ('En camino', at('picked_up'), shipText(d['dest_address'])),
        ('Entregado', at('delivered'), 'Recibe ${shipText(d['recipient_name'])}'),
      ],
    ];
    final current = switch (stage) {
      ShipmentStage.searching || ShipmentStage.accepted => 1,
      ShipmentStage.waiting => 2,
      ShipmentStage.onWay => 4,
      _ => -1,
    };
    return Column(children: [
      for (var i = 0; i < steps.length; i++)
        _step(
          steps[i],
          last: i == steps.length - 1,
          now: i == current,
          bad: stopped && i == 1,
          done: stopped ? i == 0 : i != current && (current < 0 || i < current),
        ),
    ]);
  }

  Widget _step((String, String, String) s,
      {required bool last, required bool now, required bool bad, required bool done}) {
    final (title, time, place) = s;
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
              Text(place,
                  style: TextStyle(
                      fontSize: 13, color: lit ? ExpressColors.textMuted : shipLineGray)),
            ]),
          ),
        ),
      ]),
    );
  }
}

/// «Compartir seguimiento» (J12).
class ShipmentShareDialog extends StatelessWidget {
  const ShipmentShareDialog({
    super.key,
    required this.recipient,
    required this.phone,
    required this.token,
    required this.open,
  });
  final Object? recipient;
  final Object? phone;
  final String token;
  final Future<bool> Function(Uri uri) open;

  Future<void> _copy(BuildContext context, String text) async {
    final messenger = ScaffoldMessenger.of(context);
    Navigator.of(context).pop();
    await Clipboard.setData(ClipboardData(text: text));
    messenger.showSnackBar(
        const SnackBar(content: Text('Enlace copiado. Pégalo en el chat del destinatario.')));
  }

  @override
  Widget build(BuildContext context) {
    final text = shipmentShareText(recipient, token);
    return AlertDialog(
      title: const Text('Compartir seguimiento'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                  'El destinatario verá en el mapa cuándo el repartidor recoge el paquete y '
                  'cuándo se lo entrega. El enlace dura 12 horas y no muestra teléfonos ni montos.',
                  style: shipMuted),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                    color: ExpressColors.raised, borderRadius: BorderRadius.circular(12)),
                child: Text(text, style: const TextStyle(fontSize: 13)),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: () async {
                  final opened = await open(courierShareWhatsApp(
                      {'customer_phone': phone}, text));
                  if (!context.mounted) return;
                  if (opened) {
                    Navigator.of(context).pop();
                  } else {
                    await _copy(context, text);
                  }
                },
                icon: const Icon(Icons.send_rounded),
                label: const Text('Enviar por WhatsApp'),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () => _copy(context, text),
                icon: const Icon(Icons.copy_rounded),
                label: const Text('Copiar enlace'),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: () => open(
                    Uri.https('expressviajes.online', '/', {'trip_share': token})),
                child: const Text('Ver lo que ve tu cliente'),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cerrar')),
      ],
    );
  }
}

/// Chat con el repartidor (J14): la misma conversación del viaje.
class ShipmentChatDialog extends StatefulWidget {
  const ShipmentChatDialog(
      {super.key, required this.deps, required this.tripId, required this.driverName});
  final ShippingDeps deps;
  final String tripId;
  final String driverName;

  @override
  State<ShipmentChatDialog> createState() => _ShipmentChatDialogState();
}

class _ShipmentChatDialogState extends State<ShipmentChatDialog> {
  final _text = TextEditingController();
  late final Stream<List<Map<String, dynamic>>> _stream =
      widget.deps.messages(widget.tripId);
  bool _sending = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _send(String body) async {
    final text = body.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      await widget.deps.sendMessage(widget.tripId, text);
      if (_text.text.trim() == text) _text.clear();
    } catch (e) {
      if (mounted) shipSnack(context, shippingError(e));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = widget.deps.userId();
    return Dialog(
      constraints: const BoxConstraints(maxWidth: 460),
      insetPadding: const EdgeInsets.all(16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(22),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(
              child: Text('Chat con ${shipFirstName(widget.driverName)}',
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            ),
            IconButton(
                tooltip: 'Cerrar',
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close)),
          ]),
          const SizedBox(height: 14),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final q in courierQuickReplies)
              RFilterPill(q, selected: false, onTap: () => _send(q)),
          ]),
          const SizedBox(height: 8),
          Container(
            height: 260,
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
                color: ExpressColors.ground, borderRadius: BorderRadius.circular(12)),
            child: StreamBuilder<List<Map<String, dynamic>>>(
              stream: _stream,
              builder: (context, snap) {
                final rows = snap.data ?? const <Map<String, dynamic>>[];
                if (rows.isEmpty) {
                  return const Center(
                      child: Text('Escribe el primer mensaje.', style: shipMuted));
                }
                return ListView(reverse: true, children: [
                  for (final m in rows.reversed)
                    Align(
                      alignment: m['sender_id'] == me
                          ? Alignment.centerRight
                          : Alignment.centerLeft,
                      child: Container(
                        margin: const EdgeInsets.only(top: 8),
                        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
                        constraints: const BoxConstraints(maxWidth: 300),
                        decoration: BoxDecoration(
                            color: m['sender_id'] == me ? RUi.blue : Colors.white,
                            borderRadius: BorderRadius.circular(16)),
                        child: Text('${m['body'] ?? ''}',
                            style: TextStyle(
                                color: m['sender_id'] == me
                                    ? Colors.white
                                    : ExpressColors.text)),
                      ),
                    ),
                ]);
              },
            ),
          ),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(
              child: TextField(
                controller: _text,
                maxLength: 2000,
                onSubmitted: _send,
                decoration: const InputDecoration(
                    hintText: 'Escribe al repartidor…', counterText: ''),
              ),
            ),
            const SizedBox(width: 12),
            FilledButton(
                onPressed: _sending ? null : () => _send(_text.text),
                child: const Text('Enviar')),
          ]),
        ]),
      ),
    );
  }
}
