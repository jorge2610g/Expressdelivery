import 'package:flutter/material.dart';

import 'design/express_skeleton.dart';
import 'design/express_tokens.dart';
import 'restaurant_ui.dart';
import 'shipping_controller.dart';
import 'shipping_data.dart';
import 'shipping_widgets.dart';

/// Inicio de una empresa de envíos: saludo, accesos, indicadores y tablero (J1 y J2).
class ShippingHomePage extends StatelessWidget {
  const ShippingHomePage({
    super.key,
    required this.controller,
    required this.name,
    required this.logo,
    required this.onNew,
    required this.onList,
    required this.onAddresses,
    required this.onReports,
    required this.onOpen,
  });
  final ShippingController controller;
  final String name;

  /// Foto o inicial de la empresa, del tamaño pedido.
  final Widget Function(double size) logo;
  final VoidCallback onNew, onList, onAddresses, onReports;
  final void Function(String id) onOpen;

  static const _days = [
    'Lunes', 'Martes', 'Miércoles', 'Jueves', 'Viernes', 'Sábado', 'Domingo' //
  ];
  static const _months = [
    'enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', 'agosto', 'septiembre',
    'octubre', 'noviembre', 'diciembre' //
  ];

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: controller,
        builder: (context, _) {
          final rows = controller.rows;
          if (rows == null) {
            return controller.error == null
                ? const ExpressSkeleton(ExpressSkeletonKind.cards)
                : ShipRetry(
                    message: 'No se pudo cargar la empresa.', onRetry: controller.refresh);
          }
          return _body(context, rows);
        },
      );

  Widget _body(BuildContext context, List<Map<String, dynamic>> rows) {
    final wide = shipWide(context);
    final now = controller.deps.now();
    final today = [
      for (final r in rows)
        if (shipSameDay(r['created_at'], now) && shipmentStage(r) != ShipmentStage.cancelled) r,
    ];
    int count(ShipmentStage s) => today.where((r) => shipmentStage(r) == s).length;
    final delivered = count(ShipmentStage.completed);
    final spent = today.fold<double>(
        0, (s, r) => s + (r['payer'] == 'recipient' ? 0 : shipNum(r['fee']) ?? 0));
    final hour = now.hour;
    final greeting = hour < 12
        ? 'Buenos días'
        : hour < 19
            ? 'Buenas tardes'
            : 'Buenas noches';

    // En el tablero, los entregados son los de hoy; lo que sigue en curso se ve siempre.
    final columns = <(String, Set<ShipmentStage>, Color, IconData)>[
      ('Buscando repartidor', {ShipmentStage.searching}, RUi.amber, Icons.search_rounded),
      (
        'Por recoger',
        {ShipmentStage.accepted, ShipmentStage.waiting},
        RUi.blue,
        Icons.two_wheeler_rounded
      ),
      ('En camino', {ShipmentStage.onWay}, RUi.purple, Icons.delivery_dining_rounded),
      ('Entregados', {ShipmentStage.completed}, RUi.green, Icons.check_circle_rounded),
    ];

    return RefreshIndicator(
      onRefresh: controller.refresh,
      child: RPage(maxWidth: 1180, children: [
        RHero(
          child: Row(children: [
            logo(wide ? 64 : 46),
            const SizedBox(width: 16),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(
                    '${_days[now.weekday - 1]} ${now.day} de ${_months[now.month - 1]}',
                    style: TextStyle(
                        color: Colors.white.withValues(alpha: .85),
                        fontSize: 13,
                        fontWeight: FontWeight.w700)),
                const SizedBox(height: 3),
                Text('$greeting, $name',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: wide ? 24 : 20,
                        fontWeight: FontWeight.w900,
                        height: 1.2)),
                const SizedBox(height: 5),
                Text(
                    today.isEmpty
                        ? 'Todavía no hay envíos hoy.'
                        : 'Hoy llevas ${today.length} envío${today.length == 1 ? '' : 's'} · '
                            '$delivered entregado${delivered == 1 ? '' : 's'}',
                    style: const TextStyle(color: Colors.white)),
              ]),
            ),
          ]),
        ),
        const SizedBox(height: 14),
        _quick(context),
        const SizedBox(height: 14),
        RGrid(minWidth: 160, children: [
          RStat(
              label: 'Envíos hoy',
              value: '${today.length}',
              icon: Icons.shopping_bag_rounded,
              color: RUi.blue),
          RStat(
              label: 'En camino',
              value: '${count(ShipmentStage.onWay)}',
              icon: Icons.delivery_dining_rounded,
              color: RUi.purple),
          RStat(
              label: 'Entregados',
              value: '$delivered',
              icon: Icons.check_circle_rounded,
              color: RUi.green),
          RStat(
              label: wide ? 'Gasto en envíos hoy' : 'Gasto de hoy',
              value: shipMoney(spent, controller.currency),
              icon: Icons.payments_rounded,
              color: RUi.amber,
              hint: 'Paga la empresa'),
        ]),
        const SizedBox(height: 22),
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(children: [
            const Expanded(
              child: Text('Tablero de envíos',
                  style: TextStyle(
                      fontSize: 18, fontWeight: FontWeight.w900, color: ExpressColors.text)),
            ),
            TextButton.icon(
              onPressed: onList,
              icon: const Icon(Icons.open_in_new_rounded, size: 18),
              label: const Text('Ver todos'),
            ),
          ]),
        ),
        RGrid(minWidth: 210, children: [
          for (final (title, stages, color, icon) in columns)
            _column(title, color, icon, [
              for (final r in rows)
                if (stages.contains(shipmentStage(r)) &&
                    (shipmentStage(r) != ShipmentStage.completed ||
                        shipSameDay(r['created_at'], now)))
                  r,
            ]),
        ]),
      ]),
    );
  }

  Widget _quick(BuildContext context) {
    final wide = shipWide(context);
    final row = Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (final (title, icon, onTap) in [
        ('Nuevo envío', Icons.add_circle_outline_rounded, onNew),
        ('Mis envíos', Icons.history_rounded, onList),
        ('Direcciones', Icons.place_outlined, onAddresses),
        ('Reportes', Icons.insights_rounded, onReports),
      ])
        Expanded(
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                      color: ExpressColors.blueInk, borderRadius: BorderRadius.circular(15)),
                  child: Icon(icon, color: RUi.blue, size: 24),
                ),
                const SizedBox(height: 6),
                Text(title,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: wide ? 13.5 : 12,
                        height: 1.2,
                        fontWeight: FontWeight.w700,
                        color: ExpressColors.text)),
              ]),
            ),
          ),
        ),
    ]);
    return Material(
      color: wide ? ExpressColors.surface : Colors.transparent,
      shape: RoundedRectangleBorder(
        side: wide ? const BorderSide(color: ExpressColors.border) : BorderSide.none,
        borderRadius: BorderRadius.circular(16),
      ),
      child: wide
          ? Padding(padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12), child: row)
          : row,
    );
  }

  Widget _column(String title, Color color, IconData icon, List<Map<String, dynamic>> list) =>
      Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: color.withValues(alpha: .05),
          border: Border.all(color: color.withValues(alpha: .18)),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Icon(icon, size: 18, color: color),
            const SizedBox(width: 8),
            Expanded(
              child: Text(title,
                  style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: color)),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
              decoration: BoxDecoration(
                  color: color, borderRadius: BorderRadius.circular(ExpressRadii.pill)),
              child: Text('${list.length}',
                  style: const TextStyle(
                      color: Colors.white, fontWeight: FontWeight.w900, fontSize: 12)),
            ),
          ]),
          if (list.isEmpty)
            const Padding(
              padding: EdgeInsets.fromLTRB(0, 14, 0, 6),
              child: Text('Sin envíos',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13, color: ExpressColors.textFaint)),
            )
          else
            for (final r in list.take(4)) _tile(r, color),
          if (list.length > 4)
            TextButton(onPressed: onList, child: Text('+${list.length - 4} más')),
        ]),
      );

  /// Qué está pasando, en una línea.
  String _nowLine(Map<String, dynamic> r) {
    final eta = controller.etas['${r['id']}'];
    final who = shipFirstName(r['driver_name']);
    switch (shipmentStage(r)) {
      case ShipmentStage.searching:
        final end = shipTime(r['expires_at']);
        return end == null
            ? 'Buscando'
            : 'Buscando · ${shipCountdown(end.difference(controller.deps.now()))}';
      case ShipmentStage.accepted:
        return eta == null ? '$who va a recoger' : '$who llega en ${eta.minutes} min';
      case ShipmentStage.waiting:
        return '$who te espera';
      case ShipmentStage.onWay:
        return eta == null
            ? 'En camino'
            : 'A ${eta.km.toStringAsFixed(1)} km · ${eta.minutes} min';
      case ShipmentStage.completed:
        final at = shipClock(r['delivered_at']);
        final got = 'Recibió ${shipFirstName(r['recipient_name'])}';
        return at.isEmpty ? got : '$got · $at';
      case final other:
        return other.label;
    }
  }

  Widget _tile(Map<String, dynamic> r, Color color) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Material(
          color: ExpressColors.surface,
          shape: RoundedRectangleBorder(
            side: const BorderSide(color: ExpressColors.border),
            borderRadius: BorderRadius.circular(12),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => onOpen('${r['id']}'),
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
              decoration: BoxDecoration(border: Border(left: BorderSide(color: color, width: 4))),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(
                    child: Text('#${r['code']}',
                        style: const TextStyle(fontWeight: FontWeight.w900)),
                  ),
                  Text(shipMoney(r['fee'], '${r['currency'] ?? controller.currency}'),
                      style: const TextStyle(fontWeight: FontWeight.w900)),
                ]),
                Text(shipText(r['recipient_name']),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: ExpressColors.textSoft)),
                Text(shipText(r['dest_address']),
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: shipMuted13),
                const SizedBox(height: 4),
                Text(_nowLine(r),
                    style:
                        TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: color)),
                const SizedBox(height: 5),
                Row(children: [
                  const Icon(Icons.schedule_rounded, size: 13, color: ExpressColors.textFaint),
                  const SizedBox(width: 4),
                  Text(shipClock(r['created_at']), style: shipMuted13),
                  const SizedBox(width: 4),
                  // En columnas angostas la etiqueta se achica en vez de salirse.
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: RChip(r['payer'] == 'recipient'
                            ? 'Paga quien recibe'
                            : 'Paga la empresa'),
                      ),
                    ),
                  ),
                ]),
              ]),
            ),
          ),
        ),
      );
}
