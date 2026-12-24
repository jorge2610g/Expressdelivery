import 'dart:async';

import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import 'design/express_skeleton.dart';
import 'design/express_tokens.dart';
import 'restaurant_ui.dart';
import 'shipping_controller.dart';
import 'shipping_data.dart';
import 'shipping_widgets.dart';

/// «Direcciones de recogida» (J15 y J16).
class ShippingAddressesPage extends StatelessWidget {
  const ShippingAddressesPage({super.key, required this.controller});
  final ShippingController controller;

  Future<void> _edit(BuildContext context, [Map<String, dynamic>? address]) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => ShipmentAddressDialog(controller: controller, address: address),
    );
    if (saved == true && context.mounted) shipSnack(context, 'Dirección guardada.');
  }

  Future<void> _delete(BuildContext context, Map<String, dynamic> a) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Eliminar dirección'),
        content: Text('¿Eliminar «${shipText(a['title'])}»?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false), child: const Text('Cancelar')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true), child: const Text('Eliminar')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      controller.setAddresses(await controller.repo.deleteAddress(a['id'] as Object));
      if (context.mounted) shipSnack(context, 'Dirección eliminada.');
    } catch (e) {
      if (context.mounted) shipSnack(context, shippingError(e));
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: controller,
        builder: (context, _) {
          // La ubicación de la empresa (sin `id`) no es una dirección guardada.
          final list = controller.addresses?.where((a) => a['id'] != null).toList();
          if (list == null) {
            return controller.addressError == null
                ? const ExpressSkeleton(ExpressSkeletonKind.cards)
                : ShipRetry(
                    message: controller.addressError!, onRetry: controller.loadAddresses);
          }
          final edit = controller.canEdit;
          return RPage(maxWidth: 820, onRefresh: controller.loadAddresses, children: [
            const RSectionTitle('Direcciones de recogida',
                sub: 'Los lugares donde el repartidor recoge tus paquetes.'),
            RCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                RSectionTitle('Guardadas',
                    sub: 'La principal sale elegida en cada envío nuevo.',
                    trailing: edit
                        ? FilledButton.icon(
                            onPressed: () => _edit(context),
                            icon: const Icon(Icons.add_rounded),
                            label: const Text('Agregar'))
                        : null),
                if (list.isEmpty)
                  const Text('Aún no tienes direcciones guardadas.', style: shipMuted),
                for (final a in list) _row(context, a, edit),
              ]),
            ),
          ]);
        },
      );

  Widget _row(BuildContext context, Map<String, dynamic> a, bool edit) => Container(
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration:
            BoxDecoration(color: ExpressColors.raised, borderRadius: BorderRadius.circular(12)),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Wrap(spacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                Text(shipText(a['title']),
                    style: const TextStyle(fontWeight: FontWeight.w900)),
                if (a['is_default'] == true) const RChip('Principal', color: RUi.green),
              ]),
              Text(shipText(a['address']), style: shipMuted13),
              Text(
                  [shipText(a['contact']), shipText(a['phone'])]
                      .where((s) => s.isNotEmpty)
                      .join(' · '),
                  style: shipMuted13),
            ]),
          ),
          if (edit) ...[
            IconButton(
                tooltip: 'Editar',
                onPressed: () => _edit(context, a),
                icon: const Icon(Icons.edit_outlined)),
            IconButton(
                tooltip: 'Eliminar',
                color: RUi.red,
                onPressed: () => _delete(context, a),
                icon: const Icon(Icons.delete_outline_rounded)),
          ],
        ]),
      );
}

class ShipmentAddressDialog extends StatefulWidget {
  const ShipmentAddressDialog({super.key, required this.controller, this.address});
  final ShippingController controller;
  final Map<String, dynamic>? address;

  @override
  State<ShipmentAddressDialog> createState() => _ShipmentAddressDialogState();
}

class _ShipmentAddressDialogState extends State<ShipmentAddressDialog> {
  late final Map<String, dynamic> _a = widget.address ?? const {};
  late final _title = TextEditingController(text: shipText(_a['title']));
  late final _address = TextEditingController(text: shipText(_a['address']));
  late final _contact = TextEditingController(text: shipText(_a['contact']));
  late final _phone = TextEditingController(text: shipText(_a['phone']));
  late bool _main = _a['is_default'] == true;
  late LatLng? _point = shipPoint(_a['lat'], _a['lng']);
  List<ShippingPlace> _suggestions = const [];
  Timer? _timer;
  int _revision = 0;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _timer?.cancel();
    for (final c in [_title, _address, _contact, _phone]) {
      c.dispose();
    }
    super.dispose();
  }

  void _typed(String value) {
    _timer?.cancel();
    final query = value.trim();
    final revision = ++_revision;
    setState(() {
      _point = null;
      if (query.length < 3) _suggestions = const [];
    });
    if (query.length < 3) return;
    _timer = Timer(const Duration(milliseconds: 350), () async {
      var found = const <ShippingPlace>[];
      try {
        final c = widget.controller;
        found = await c.deps.search(
            query,
            c.country,
            shipPoint(c.profile['latitude'], c.profile['longitude']) ??
                const LatLng(-14.8333, -64.9));
      } catch (_) {}
      if (!mounted || revision != _revision) return;
      setState(() {
        _suggestions = found;
        _error = found.isEmpty
            ? 'No encontramos esa dirección. Prueba con otra escritura.'
            : null;
      });
    });
  }

  Future<void> _save() async {
    if (_saving) return;
    if (_title.text.trim().isEmpty || _address.text.trim().isEmpty) {
      setState(() => _error = 'Escribe el nombre y la dirección.');
      return;
    }
    if (_point == null) {
      setState(() => _error = 'Elige una de las direcciones sugeridas.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final list = await widget.controller.repo.saveAddress({
        if (_a['id'] != null) 'id': _a['id'],
        'title': _title.text.trim(),
        'address': _address.text.trim(),
        'lat': _point!.latitude,
        'lng': _point!.longitude,
        'contact': _contact.text.trim(),
        'phone': _phone.text.trim(),
        'is_default': _main,
      });
      widget.controller.setAddresses(list);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = shippingError(e);
        });
      }
    }
  }

  Widget _field(TextEditingController c, String label,
          {IconData? icon, TextInputType? keyboard, ValueChanged<String>? onChanged}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: TextField(
          controller: c,
          keyboardType: keyboard,
          onChanged: onChanged,
          decoration: InputDecoration(
              labelText: label, prefixIcon: icon == null ? null : Icon(icon, size: 20)),
        ),
      );

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.address == null ? 'Agregar dirección' : 'Editar dirección'),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(top: 6),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              _field(_title, 'Nombre (ej. Oficina central)'),
              _field(_address, 'Dirección', icon: Icons.place_outlined, onChanged: _typed),
              for (final s in _suggestions)
                ListTile(
                  dense: true,
                  leading: const Icon(Icons.place_outlined),
                  title: Text(s.label, maxLines: 2, overflow: TextOverflow.ellipsis),
                  onTap: () => setState(() {
                    _revision++;
                    _address.text = s.label;
                    _point = LatLng(s.latitude, s.longitude);
                    _suggestions = const [];
                    _error = null;
                  }),
                ),
              _field(_contact, 'Quién entrega'),
              _field(_phone, 'Teléfono', keyboard: TextInputType.phone),
              Row(children: [
                const Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Principal'),
                    Text('Sale elegida en cada envío nuevo.', style: shipMuted13),
                  ]),
                ),
                Semantics(
                    label: 'Principal',
                    child: RSwitch(value: _main, onChanged: (v) => setState(() => _main = v))),
              ]),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(_error!, style: const TextStyle(color: RUi.red)),
                ),
            ]),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(context).pop(), child: const Text('Cancelar')),
          FilledButton(onPressed: _saving ? null : _save, child: const Text('Guardar')),
        ],
      );
}
