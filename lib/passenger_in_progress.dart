import 'parcel_wording.dart';
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import 'design/passenger_palette.dart';
import 'map_provider.dart' show isExpressPlaceholderAddress;
import 'restaurant_courier_live_map.dart' show courierEtaMinutes;

/// Qué tono lleva una tarjeta: normal, «ya está» (verde) o «te toca» (azul).
enum InProgressTone { normal, ready, action }

/// Un viaje, envío o pedido que sigue activo.
/// Especificación: docs/maquetas/flujo-pasajero/ESPECIFICACION.md, 4.1.0.
class InProgressItem {
  /// `ride` (viaje o envío con conductor), `delivery` (envío anterior) u `order`.
  final String kind;
  final String id;

  /// `ride`, `delivery`, `restaurants` o `markets`.
  final String service;
  final String? category;
  final String title;
  final String subtitle;

  /// Texto de la derecha en píldora («Te espera», «Elige», «Pagar»).
  final String? action;

  /// Minutos, solo si se conocen.
  final int? minutes;

  /// Avance, de 1 a 4.
  final int step;
  final int priority;
  final InProgressTone tone;

  const InProgressItem({
    required this.kind,
    required this.id,
    required this.service,
    required this.category,
    required this.title,
    required this.subtitle,
    required this.action,
    required this.minutes,
    required this.step,
    required this.priority,
    required this.tone,
  });

  /// 0 viajes, 1 envíos, 2 pedidos.
  int get group => kind == 'order' ? 2 : (service == 'delivery' ? 1 : 0);

  String? get end => action ?? (minutes == null ? null : '$minutes min');

  /// Null si no va en «En curso» (terminado o programado para más tarde).
  static InProgressItem? fromRow(
    Map<String, dynamic> row, {
    DateTime? now,
    int scheduledLeadMinutes = 10,
  }) {
    final id = row['id']?.toString() ?? '';
    final kind = row['kind']?.toString() ?? '';
    final status = row['status']?.toString() ?? '';
    if (id.isEmpty || !const {'ride', 'delivery', 'order'}.contains(kind)) {
      return null;
    }
    if (const {'completed', 'cancelled', 'delivered', 'expired'}
        .contains(status)) {
      return null;
    }
    final clock = (now ?? DateTime.now()).toUtc();
    final searching = status == 'searching' || status == 'offers_received';
    final scheduled =
        DateTime.tryParse(row['scheduled_for']?.toString() ?? '')?.toUtc();
    if (searching &&
        scheduled != null &&
        scheduled.isAfter(clock.add(Duration(minutes: scheduledLeadMinutes)))) {
      return null;
    }

    final order = kind == 'order';
    final parcel = !order && row['service'] == 'delivery';
    final offers = _num(row['offers'])?.toInt() ?? 0;
    final minutes = _minutes(row, clock);

    // [título, píldora, minutos, avance, prioridad, tono]
    final (String, String?, int?, int, int, InProgressTone) s;
    const normal = InProgressTone.normal;
    if (order) {
      s = switch (status) {
        'picked_up' ||
        'delivering' =>
          ('Pedido en camino', null, minutes, 4, 2, normal),
        'driver_assigned' =>
          ('Repartidor camino al local', null, null, 3, 3, normal),
        'ready' ||
        'searching_driver' =>
          ('Buscando repartidor', null, null, 3, 4, normal),
        'preparing' => ('Preparando tu pedido', null, null, 2, 3, normal),
        'awaiting_payment' || 'awaiting_transfer' => (
            'Falta pagar tu pedido',
            'Pagar',
            null,
            1,
            1,
            InProgressTone.action
          ),
        _ => ('Esperando al local', null, null, 1, 4, normal),
      };
    } else if (searching) {
      s = offers > 0
          ? (
              offers == 1 ? 'Tienes 1 oferta' : 'Tienes $offers ofertas',
              'Elige',
              null,
              1,
              1,
              InProgressTone.action
            )
          : (
              parcel ? 'Buscando repartidor' : 'Buscando conductor',
              null,
              null,
              1,
              4,
              normal
            );
    } else {
      s = switch (status) {
        'driver_waiting' => (
            parcel ? 'Repartidor en la recogida' : 'Tu conductor llegó',
            'Te espera',
            null,
            3,
            0,
            InProgressTone.ready
          ),
        'driver_assigned' || 'driver_arriving' || 'accepted' => (
            parcel ? 'Repartidor camino a recoger' : 'Conductor en camino',
            null,
            minutes,
            2,
            2,
            normal
          ),
        _ => (
            parcel ? 'Paquete en camino' : 'Viaje en curso',
            null,
            minutes,
            4,
            2,
            normal
          ),
      };
    }

    final service = order
        ? (row['service'] == 'markets' ? 'markets' : 'restaurants')
        : (parcel ? 'delivery' : 'ride');
    final category = row['category']?.toString();
    final label = row['label']?.toString().trim() ?? '';
    final String subtitle;
    if (order) {
      subtitle = label.isEmpty
          ? (service == 'markets' ? 'Súper' : 'Restaurante')
          : label;
    } else {
      final name = parcel ? parcelNounCap() : inProgressRideName(category);
      final place = isExpressPlaceholderAddress(label)
          ? ''
          : label.split(',').first.trim();
      subtitle = place.isEmpty ? name : '$name · A $place';
    }
    return InProgressItem(
      kind: kind,
      id: id,
      service: service,
      category: category,
      title: s.$1,
      subtitle: subtitle,
      action: s.$2,
      minutes: s.$3,
      step: s.$4,
      priority: s.$5,
      tone: s.$6,
    );
  }

  static num? _num(Object? v) =>
      v is num ? v : num.tryParse(v?.toString() ?? '');

  /// Minutos en línea recta a 22 km/h, como en el seguimiento. Null si falta
  /// una posición o la del conductor es vieja: nunca se inventa.
  static int? _minutes(Map<String, dynamic> row, DateTime now) {
    final a = _num(row['driver_latitude'])?.toDouble();
    final b = _num(row['driver_longitude'])?.toDouble();
    final c = _num(row['target_latitude'])?.toDouble();
    final d = _num(row['target_longitude'])?.toDouble();
    if (a == null || b == null || c == null || d == null) return null;
    final at = DateTime.tryParse(row['location_updated_at']?.toString() ?? '');
    if (at == null || now.difference(at.toUtc()).inMinutes >= 5) return null;
    return courierEtaMinutes(
        const Distance().as(LengthUnit.Meter, LatLng(a, b), LatLng(c, d)));
  }
}

String inProgressRideName(String? category) => switch (category) {
      'motorcycle' => 'Mototaxi',
      'motorcycle_comfort' => 'Moto Plus',
      'comfort' => 'Confort',
      'xl' => 'XL',
      'economy' => 'Económico',
      _ => 'Viaje',
    };

/// Primero lo que necesita a la persona, después por minutos.
List<InProgressItem> sortInProgress(Iterable<InProgressItem> items) {
  final list = items.toList();
  final order = {for (var i = 0; i < list.length; i++) list[i]: i};
  list.sort((a, b) {
    final p = a.priority.compareTo(b.priority);
    if (p != 0) return p;
    final m = (a.minutes ?? 9999).compareTo(b.minutes ?? 9999);
    return m != 0 ? m : order[a]!.compareTo(order[b]!);
  });
  return list;
}

/// «1 viaje en curso», «5 viajes y 2 pedidos en curso».
String inProgressTitle(List<InProgressItem> items) {
  final words = [
    ('viaje', 'viajes'),
    (parcelNoun(), parcelNouns()),
    ('pedido', 'pedidos'),
  ];
  final parts = <String>[];
  for (var g = 0; g < 3; g++) {
    final n = items.where((i) => i.group == g).length;
    if (n > 0) parts.add('$n ${n == 1 ? words[g].$1 : words[g].$2}');
  }
  if (parts.isEmpty) return '';
  final last = parts.removeLast();
  return '${parts.isEmpty ? '' : '${parts.join(', ')} y '}$last en curso';
}

/// Lista de lo que está en curso. Consulta solo mientras el inicio se ve:
/// cada 10 segundos si hay algo activo y cada minuto si no.
class PassengerInProgressController extends ChangeNotifier {
  final Future<List<Map<String, dynamic>>> Function() load;
  final int Function() scheduledLeadMinutes;

  PassengerInProgressController({
    required this.load,
    int Function()? scheduledLeadMinutes,
  }) : scheduledLeadMinutes = scheduledLeadMinutes ?? (() => 10);

  List<InProgressItem> _items = const [];
  List<InProgressItem> get items => _items;
  bool get isNotEmpty => _items.isNotEmpty;

  Timer? _timer;
  bool _attached = false;
  bool _disposed = false;
  bool _again = false;
  Future<void>? _running;

  void attach() {
    _attached = true;
    unawaited(refresh());
  }

  void detach() {
    _attached = false;
    _timer?.cancel();
    _timer = null;
  }

  /// Muestra al instante lo que la pantalla ya sabe, mientras llega la lista.
  void seed(Map<String, dynamic> row) {
    final item = _parse(row);
    if (item == null) return;
    _set([
      for (final i in _items)
        if (i.id != item.id) i,
      item,
    ]);
  }

  void remove(String id) => _set([
        for (final i in _items)
          if (i.id != id) i,
      ]);

  InProgressItem? _parse(Map<String, dynamic> row) => InProgressItem.fromRow(
        row,
        scheduledLeadMinutes: scheduledLeadMinutes(),
      );

  void _set(List<InProgressItem> next) {
    if (_disposed) return;
    _items = sortInProgress(next);
    notifyListeners();
  }

  /// Si ya hay una consulta en marcha, al terminar se hace otra: la primera
  /// pudo salir antes del último cambio.
  Future<void> refresh() {
    final running = _running;
    if (running != null) {
      _again = true;
      return running;
    }
    return _running = _run();
  }

  Future<void> _run() async {
    _timer?.cancel();
    try {
      do {
        _again = false;
        final rows = await load().timeout(const Duration(seconds: 10));
        if (_disposed) return;
        if (!_again) _set(rows.map(_parse).whereType<InProgressItem>().toList());
      } while (_again);
    } catch (_) {
      // Sin señal se conserva lo último que se vio.
    } finally {
      _running = null;
      _schedule();
    }
  }

  void _schedule() {
    _timer?.cancel();
    if (!_attached || _disposed) return;
    _timer = Timer(Duration(seconds: _items.isEmpty ? 60 : 10), () {
      final state = WidgetsBinding.instance.lifecycleState;
      if (state == null || state == AppLifecycleState.resumed) {
        unawaited(refresh());
      } else {
        _schedule();
      }
    });
  }

  @override
  void dispose() {
    _disposed = true;
    detach();
    super.dispose();
  }
}

/// Sección «En curso» del inicio. Sin nada activo no ocupa espacio.
class PassengerInProgressSection extends StatefulWidget {
  final PassengerInProgressController controller;
  final ValueChanged<InProgressItem> onOpen;

  const PassengerInProgressSection({
    super.key,
    required this.controller,
    required this.onOpen,
  });

  @override
  State<PassengerInProgressSection> createState() =>
      _PassengerInProgressSectionState();
}

class _PassengerInProgressSectionState
    extends State<PassengerInProgressSection> {
  PassengerInProgressController? _attached;

  void _sync() {
    final wanted = (ModalRoute.isCurrentOf(context) ?? true) &&
        Visibility.of(context);
    final next = wanted ? widget.controller : null;
    if (identical(next, _attached)) return;
    _attached?.detach();
    _attached = next;
    if (next != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && identical(_attached, next)) next.attach();
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(covariant PassengerInProgressSection old) {
    super.didUpdateWidget(old);
    _sync();
  }

  @override
  void dispose() {
    _attached?.detach();
    super.dispose();
  }

  Future<void> _openAll() async {
    final picked = await showModalBottomSheet<InProgressItem>(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      backgroundColor: Colors.transparent,
      barrierColor: const Color(0x73111827),
      builder: (_) => _InProgressSheet(controller: widget.controller),
    );
    if (picked != null && mounted) widget.onOpen(picked);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: widget.controller,
        builder: (context, _) {
          final items = widget.controller.items;
          if (items.isEmpty) return const SizedBox.shrink();
          final one = items.length == 1;
          return Padding(
            key: const ValueKey('passenger-in-progress'),
            padding: const EdgeInsets.only(top: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 32),
                    child: Row(
                      children: [
                        const _LiveDot(),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Semantics(
                            header: true,
                            child: Text(
                              inProgressTitle(items),
                              style: TextStyle(
                                fontSize: 15,
                                height: 1.25,
                                fontWeight: FontWeight.w800,
                                color: PassengerPalette.text(context),
                              ),
                            ),
                          ),
                        ),
                        if (!one)
                          InkWell(
                            key: const ValueKey('in-progress-all'),
                            borderRadius: BorderRadius.circular(10),
                            onTap: _openAll,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 6, vertical: 13),
                              child: Text(
                                'Ver todos',
                                style: TextStyle(
                                  fontSize: 14,
                                  height: 1.25,
                                  fontWeight: FontWeight.w700,
                                  color: PassengerPalette.accent(context),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                SizedBox(height: one ? 8 : 2),
                if (one)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 0, 18, 4),
                    child: _InProgressCard(
                      item: items.first,
                      wrapTitle: true,
                      onTap: () => widget.onOpen(items.first),
                    ),
                  )
                else
                  SingleChildScrollView(
                    key: const ValueKey('in-progress-carousel'),
                    scrollDirection: Axis.horizontal,
                    physics: const _CardSnapPhysics(),
                    padding: const EdgeInsets.fromLTRB(18, 0, 18, 4),
                    child: Row(
                      children: [
                        for (var i = 0; i < items.length; i++) ...[
                          if (i > 0) const SizedBox(width: 10),
                          SizedBox(
                            width: _cardWidth,
                            child: _InProgressCard(
                              item: items[i],
                              onTap: () => widget.onOpen(items[i]),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
              ],
            ),
          );
        },
      );
}

const double _cardWidth = 302;

/// El carrusel se detiene siempre al comienzo de una tarjeta.
class _CardSnapPhysics extends ScrollPhysics {
  const _CardSnapPhysics({super.parent});

  @override
  _CardSnapPhysics applyTo(ScrollPhysics? ancestor) =>
      _CardSnapPhysics(parent: buildParent(ancestor));

  @override
  Simulation? createBallisticSimulation(
      ScrollMetrics position, double velocity) {
    if (position.outOfRange) {
      return super.createBallisticSimulation(position, velocity);
    }
    const page = _cardWidth + 10;
    var card = position.pixels / page;
    if (velocity.abs() > toleranceFor(position).velocity) {
      card = velocity > 0 ? card.ceilToDouble() : card.floorToDouble();
    } else {
      card = card.roundToDouble();
    }
    final target =
        (card * page).clamp(position.minScrollExtent, position.maxScrollExtent);
    if ((target - position.pixels).abs() < toleranceFor(position).distance) {
      return null;
    }
    return ScrollSpringSimulation(spring, position.pixels, target, velocity,
        tolerance: toleranceFor(position));
  }
}

/// Punto verde que late: esto se mueve en vivo.
class _LiveDot extends StatefulWidget {
  const _LiveDot();

  @override
  State<_LiveDot> createState() => _LiveDotState();
}

class _LiveDotState extends State<_LiveDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 800),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _c.value = 0;
    } else if (!_c.isAnimating) {
      _c.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
        opacity: Tween<double>(begin: 1, end: .35).animate(_c),
        child: Container(
          width: 8,
          height: 8,
          decoration: const BoxDecoration(
            color: PassengerPalette.green,
            shape: BoxShape.circle,
          ),
        ),
      );
}

Color _toneColor(BuildContext context, InProgressTone tone) =>
    tone == InProgressTone.ready
        ? (PassengerPalette.isDark(context)
            ? PassengerPalette.green
            : const Color(0xFF15803D))
        : PassengerPalette.accent(context);

class _InProgressCard extends StatelessWidget {
  final InProgressItem item;
  final VoidCallback onTap;

  /// Con una sola tarjeta el título puede ocupar más de una línea.
  final bool wrapTitle;

  const _InProgressCard({
    required this.item,
    required this.onTap,
    this.wrapTitle = false,
  });

  @override
  Widget build(BuildContext context) {
    final color = _toneColor(context, item.tone);
    final border = PassengerPalette.border(context);
    return Material(
      color: PassengerPalette.surface(context),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          width: 1.5,
          color: item.tone == InProgressTone.normal ? border : color,
        ),
      ),
      child: InkWell(
        key: ValueKey('in-progress-${item.id}'),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _InProgressLine(item: item, wrapTitle: wrapTitle),
              const SizedBox(height: 11),
              Row(
                children: [
                  for (var n = 1; n <= 4; n++) ...[
                    if (n > 1) const SizedBox(width: 4),
                    Expanded(
                      child: Container(
                        height: 4,
                        decoration: BoxDecoration(
                          color: n <= item.step ? color : border,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Ícono, estado, a dónde va y minutos: igual en la tarjeta y en la hoja.
class _InProgressLine extends StatelessWidget {
  final InProgressItem item;
  final bool wrapTitle;
  const _InProgressLine({required this.item, this.wrapTitle = false});

  @override
  Widget build(BuildContext context) {
    final color = _toneColor(context, item.tone);
    final end = item.end;
    return Row(
      children: [
        _InProgressIcon(item: item),
        const SizedBox(width: 11),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                item.title,
                maxLines: wrapTitle ? 2 : 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 15,
                  height: 1.2,
                  fontWeight: FontWeight.w900,
                  color: PassengerPalette.text(context),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                item.subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  color: PassengerPalette.muted(context),
                ),
              ),
            ],
          ),
        ),
        if (end != null) ...[
          const SizedBox(width: 11),
          if (item.action == null)
            Text(
              end,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w900,
                color: color,
              ),
            )
          else
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(9),
              ),
              child: Text(
                end,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w900,
                  color: PassengerPalette.isDark(context) &&
                          item.tone == InProgressTone.action
                      ? PassengerPalette.ink
                      : Colors.white,
                ),
              ),
            ),
        ],
      ],
    );
  }
}

class _InProgressIcon extends StatelessWidget {
  final InProgressItem item;
  const _InProgressIcon({required this.item});

  @override
  Widget build(BuildContext context) {
    final art = item.service != 'ride'
        ? null
        : switch (item.category) {
            'comfort' || 'xl' => 'assets/vehiculos/confort.webp',
            'economy' => 'assets/vehiculos/economico.webp',
            _ => 'assets/vehiculos/moto.webp',
          };
    return Container(
      width: 48,
      height: 44,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: PassengerPalette.soft(context),
        borderRadius: BorderRadius.circular(12),
      ),
      child: art != null
          ? Image.asset(art, width: 40, excludeFromSemantics: true)
          : Icon(
              switch (item.service) {
                'delivery' => Icons.inventory_2_outlined,
                'markets' => Icons.shopping_cart_outlined,
                _ => Icons.restaurant_outlined,
              },
              size: 24,
              color: PassengerPalette.accent(context),
            ),
    );
  }
}

/// Hoja «Ver todos», separada en Viajes, Envíos y Pedidos. Se actualiza sola.
class _InProgressSheet extends StatefulWidget {
  final PassengerInProgressController controller;
  const _InProgressSheet({required this.controller});

  @override
  State<_InProgressSheet> createState() => _InProgressSheetState();
}

class _InProgressSheetState extends State<_InProgressSheet> {
  // El inicio queda tapado y deja de consultar: aquí se sigue consultando.
  late final Timer _timer = Timer.periodic(
    const Duration(seconds: 10),
    (_) => unawaited(widget.controller.refresh()),
  );

  @override
  void initState() {
    super.initState();
    _timer;
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final names = ['Viajes', parcelNounsCap(), 'Pedidos'];
    final text = PassengerPalette.text(context);
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final items = widget.controller.items;
        return Container(
          key: const ValueKey('in-progress-sheet'),
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * .82,
          ),
          decoration: BoxDecoration(
            color: PassengerPalette.surface(context),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          ),
          child: Material(
            type: MaterialType.transparency,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(
                  button: true,
                  label: 'Cerrar',
                  child: InkWell(
                    onTap: () => Navigator.pop(context),
                    child: SizedBox(
                      height: 26,
                      child: Center(
                        child: Container(
                          width: 40,
                          height: 4,
                          decoration: BoxDecoration(
                            color: PassengerPalette.fieldLine,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 2, 18, 10),
                  child: Text(
                    items.isEmpty
                        ? 'Ya no hay nada en curso'
                        : inProgressTitle(items),
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: text,
                    ),
                  ),
                ),
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    padding: EdgeInsets.fromLTRB(18, 0, 18,
                        math.max(22, MediaQuery.paddingOf(context).bottom + 12)),
                    children: [
                      for (var g = 0; g < 3; g++)
                        if (items.any((i) => i.group == g)) ...[
                          Padding(
                            padding: const EdgeInsets.only(top: 8, bottom: 2),
                            child: Text(
                              '${names[g]} · '
                              '${items.where((i) => i.group == g).length}',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w900,
                                color: text,
                              ),
                            ),
                          ),
                          for (final item in items.where((i) => i.group == g))
                            InkWell(
                              key: ValueKey('in-progress-row-${item.id}'),
                              onTap: () => Navigator.pop(context, item),
                              child: Container(
                                constraints:
                                    const BoxConstraints(minHeight: 66),
                                padding:
                                    const EdgeInsets.symmetric(vertical: 8),
                                decoration: BoxDecoration(
                                  border: Border(
                                    bottom: BorderSide(
                                      color: PassengerPalette.isDark(context)
                                          ? PassengerPalette.border(context)
                                          : const Color(0xFFF0F1F3),
                                    ),
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Expanded(child: _InProgressLine(item: item)),
                                    const SizedBox(width: 11),
                                    Icon(Icons.chevron_right_rounded,
                                        size: 22,
                                        color: PassengerPalette.muted(context)),
                                  ],
                                ),
                              ),
                            ),
                        ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
