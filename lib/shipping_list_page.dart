import 'package:flutter/material.dart';

import 'design/express_skeleton.dart';
import 'design/express_tokens.dart';
import 'restaurant_ui.dart';
import 'shipping_controller.dart';
import 'shipping_data.dart';
import 'shipping_detail.dart';
import 'shipping_widgets.dart';

/// «Mis envíos» (J7): buscador, filtros y la lista; en pantallas anchas el seguimiento va al
/// lado y en el teléfono ocupa la pantalla.
class ShippingListPage extends StatefulWidget {
  const ShippingListPage(
      {super.key, required this.controller, required this.onNew, required this.onRepeat});
  final ShippingController controller;
  final VoidCallback onNew;
  final void Function(Map<String, dynamic> detail) onRepeat;

  @override
  State<ShippingListPage> createState() => _ShippingListPageState();
}

class _ShippingListPageState extends State<ShippingListPage> {
  late final _search = TextEditingController(text: widget.controller.search);
  GlobalKey<ShippingDetailState> _detailKey = GlobalKey();
  String? _detailId;

  ShippingController get _c => widget.controller;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: _c,
        builder: (context, _) {
          final rows = _c.rows;
          if (rows == null) {
            return _c.error == null
                ? const ExpressSkeleton(ExpressSkeletonKind.cards)
                : ShipRetry(message: _c.error!, onRetry: _c.refresh);
          }
          if (_search.text != _c.search) _search.text = _c.search;
          if (rows.isEmpty && !_c.hasMore) {
            return RPage(maxWidth: 1180, children: [
              REmpty(
                  icon: Icons.delivery_dining_rounded,
                  title: 'Todavía no tienes envíos.',
                  action: FilledButton.icon(
                      onPressed: widget.onNew,
                      icon: const Icon(Icons.add),
                      label: const Text('Nuevo envío'))),
            ]);
          }
          return shipWide(context) ? _split() : _phone();
        },
      );

  Widget _detail(String id, {EdgeInsets? padding}) {
    if (id != _detailId) {
      _detailId = id;
      _detailKey = GlobalKey();
    }
    return ShippingDetail(
        key: _detailKey,
        controller: _c,
        id: id,
        onRepeat: widget.onRepeat,
        padding: padding);
  }

  Widget _searchField(String label) => TextField(
        controller: _search,
        onChanged: _c.setSearch,
        decoration: InputDecoration(
            hintText: label, prefixIcon: const Icon(Icons.search, size: 20)),
      );

  List<Widget> _pills() => [
        for (final f in ShipmentFilter.values)
          RFilterPill(
              '${f.label} · ${_c.rows!.where((r) => shipmentMatches(r, f, '')).length}',
              selected: _c.filter == f,
              onTap: () => _c.setFilter(f)),
      ];

  static const _noMatches = REmpty(
      icon: Icons.inbox_outlined, title: 'No hay envíos con esta búsqueda o este estado.');

  Widget _more() => Center(
        child: TextButton(onPressed: _c.loadMore, child: const Text('Ver más envíos')),
      );

  Widget _phone() {
    // Abierto un envío, la barra de arriba (volver y actualizar) la pone el portal.
    if (_c.openId != null) return _detail(_c.openId!);
    final shown = _c.shown;
    return RefreshIndicator(
      onRefresh: _c.refresh,
      child: ListView(padding: const EdgeInsets.fromLTRB(16, 14, 16, 28), children: [
        _searchField('Buscar por nombre, teléfono o número'),
        const SizedBox(height: 12),
        RPills(children: _pills()),
        const SizedBox(height: 14),
        if (shown.isEmpty) _noMatches,
        for (final r in shown) _card(r),
        if (_c.hasMore) _more(),
      ]),
    );
  }

  /// Botón «Actualizar» de la barra del portal.
  Future<void> reload() async => _detailKey.currentState?.reload(quiet: true);

  Widget _split() {
    final shown = _c.shown;
    final open = _c.openId;
    final selected = shown.any((r) => '${r['id']}' == open)
        ? open
        : shown.isEmpty
            ? null
            : '${shown.first['id']}';
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 320, child: _searchField('Nombre, teléfono o número')),
          const SizedBox(width: 16),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 7),
              child: Wrap(spacing: 8, runSpacing: 8, children: _pills()),
            ),
          ),
        ]),
        const SizedBox(height: 14),
        Expanded(
          child: selected == null
              ? const Align(alignment: Alignment.topCenter, child: _noMatches)
              : Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  SizedBox(
                    width: 320,
                    child: ListView(padding: const EdgeInsets.all(1), children: [
                      for (final r in shown) _card(r, selected: '${r['id']}' == selected),
                      if (_c.hasMore) _more(),
                    ]),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Container(
                      clipBehavior: Clip.antiAlias,
                      decoration: RUi.card(color: ExpressColors.ground),
                      child: _detail(selected),
                    ),
                  ),
                ]),
        ),
      ]),
    );
  }

  Widget _card(Map<String, dynamic> r, {bool selected = false}) {
    final stage = shipmentStage(r);
    final color = shipmentColor(stage);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Container(
        foregroundDecoration: BoxDecoration(
          border: Border.all(
              color: selected ? RUi.blue : ExpressColors.border, width: selected ? 2 : 1),
          borderRadius: BorderRadius.circular(14),
        ),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(14)),
        child: Material(
          color: ExpressColors.surface,
          child: InkWell(
            onTap: () => _c.open('${r['id']}'),
            child: Container(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              decoration: BoxDecoration(border: Border(left: BorderSide(color: color, width: 5))),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(
                    child: Text('#${r['code']}',
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
                  ),
                  Text(shipMoney(r['fee'], '${r['currency'] ?? _c.currency}'),
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
                ]),
                const SizedBox(height: 3),
                Row(children: [
                  Expanded(
                    child: Text(shipText(r['recipient_name']),
                        style: const TextStyle(fontSize: 13.5, color: ExpressColors.textSoft)),
                  ),
                  Text(shipAgo(r['created_at'], _c.deps.now()),
                      style: const TextStyle(fontSize: 12.5, color: ExpressColors.textFaint)),
                ]),
                const SizedBox(height: 8),
                RChip(stage.label, color: color),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
