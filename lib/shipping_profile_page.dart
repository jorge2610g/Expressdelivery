import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

import 'design/express_tokens.dart';
import 'restaurant_ui.dart';
import 'shipping_controller.dart';
import 'shipping_data.dart';
import 'shipping_widgets.dart';

/// «Mi empresa» (J18): datos que define Express y la dirección principal de recogida.
class ShippingProfilePage extends StatelessWidget {
  const ShippingProfilePage(
      {super.key, required this.controller, required this.onAddresses});
  final ShippingController controller;
  final VoidCallback onAddresses;

  Widget _info(IconData icon, String label, String value) => Padding(
        padding: const EdgeInsets.only(top: 14),
        child: Row(children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
                color: ExpressColors.blueInk, borderRadius: BorderRadius.circular(10)),
            child: Icon(icon, size: 19, color: RUi.blue),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: shipMuted13),
              Text(value, style: const TextStyle(fontWeight: FontWeight.w700)),
            ]),
          ),
        ]),
      );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: controller,
        builder: (context, _) {
          final p = controller.profile;
          final main = controller.mainAddress;
          final phone = shipText(main?['phone']);
          // Solo se muestra un costo que el servidor dé cerrado; la fórmula no se inventa.
          final flat = shipNum(p['courier_flat_fare']) ?? 0;
          final point = main == null
              ? shipPoint(p['latitude'], p['longitude'])
              : shipPoint(main['lat'], main['lng']);
          final data = RCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Datos de la empresa',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
              _info(Icons.storefront_outlined, 'Nombre', shipText(p['name'])),
              _info(Icons.mail_outline, 'Correo', controller.deps.email()),
              if (phone.isNotEmpty) _info(Icons.phone_outlined, 'Teléfono', phone),
              if (p['courier_pricing'] == 'flat' && flat > 0)
                _info(Icons.delivery_dining_rounded, 'Costo de cada envío',
                    '${shipMoney(flat, controller.currency)} (precio fijo)'),
              const SizedBox(height: 14),
              const Text(
                  'El nombre y el costo del envío los define Express. Si necesitas cambiarlos, escríbenos desde Soporte.',
                  style: shipMuted13),
            ]),
          );
          final place = RCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Dirección principal de recogida',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
              const SizedBox(height: 3),
              Text(
                  main == null
                      ? 'Aún no tienes direcciones guardadas.'
                      : '${shipText(main['title'])} · ${shipText(main['address'])}',
                  style: shipMuted13),
              const SizedBox(height: 14),
              SizedBox(
                height: 220,
                child: ShipMap(
                  tiles: controller.deps.tiles,
                  fit: [if (point != null) point],
                  markers: [
                    if (point != null)
                      Marker(
                          point: point,
                          width: 44,
                          height: 52,
                          alignment: Alignment.topCenter,
                          child: const Icon(Icons.location_pin, size: 40, color: RUi.red)),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                  onPressed: onAddresses,
                  icon: const Icon(Icons.place_outlined),
                  label: const Text('Ver direcciones de recogida')),
            ]),
          );
          return RPage(maxWidth: 1180, children: [
            const RSectionTitle('Mi empresa', sub: 'Datos con los que pides repartidores.'),
            if (shipWide(context))
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(flex: 2, child: data),
                const SizedBox(width: 16),
                Expanded(flex: 3, child: place),
              ])
            else ...[data, const SizedBox(height: 14), place],
          ]);
        },
      );
}
