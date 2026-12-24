/// Piezas visuales del módulo de envíos, con las medidas de la maqueta J1–J20.
library;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import 'design/express_tokens.dart';
import 'map_provider.dart';
import 'restaurant_ui.dart';
import 'shipping_data.dart';

const shipOrange = Color(0xFFD9822B);
const shipGreen = Color(0xFF2E9E5B);
const shipLineGray = Color(0xFF94A3B8);
const shipSoftGray = Color(0xFFEDF0F7);

/// Pantalla ancha (con menú lateral): la maqueta «Web».
bool shipWide(BuildContext context) => MediaQuery.sizeOf(context).width >= 900;

Color shipmentColor(ShipmentStage s) => switch (s) {
      ShipmentStage.searching => RUi.amber,
      ShipmentStage.accepted || ShipmentStage.waiting => RUi.blue,
      ShipmentStage.onWay => RUi.purple,
      ShipmentStage.completed => RUi.green,
      ShipmentStage.cancelled || ShipmentStage.expired => RUi.red,
    };

const shipMuted = TextStyle(color: ExpressColors.textMuted);
const shipMuted13 = TextStyle(fontSize: 13, color: ExpressColors.textMuted);

/// Título pequeño en mayúsculas de una tarjeta («RECORRIDO»).
class ShipCap extends StatelessWidget {
  const ShipCap(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(text,
            style: const TextStyle(
                fontSize: 11.5,
                letterSpacing: .6,
                fontWeight: FontWeight.w800,
                color: ExpressColors.textMuted)),
      );
}

/// «Etiqueta ........ valor».
class ShipLine extends StatelessWidget {
  const ShipLine(this.label, this.value, {super.key, this.size = 14.5});
  final String label;
  final String value;
  final double size;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 7),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
              child: Text(label, style: TextStyle(fontSize: size, color: ExpressColors.textSoft))),
          const SizedBox(width: 12),
          Text(value,
              style: TextStyle(
                  fontSize: size, fontWeight: FontWeight.w700, color: ExpressColors.text)),
        ]),
      );
}

/// Bloque gris «Cobros del repartidor».
class ShipCollections extends StatelessWidget {
  const ShipCollections({super.key, required this.lines, required this.currency});
  final List<(String, double)> lines;
  final String currency;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration:
            BoxDecoration(color: ExpressColors.raised, borderRadius: BorderRadius.circular(12)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Cobros del repartidor',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
          for (final (label, amount) in lines)
            ShipLine(label, shipMoney(amount, currency), size: 13),
        ]),
      );
}

/// Tarjeta numerada del formulario.
class ShipStep extends StatelessWidget {
  const ShipStep(this.number, this.title, {super.key, required this.children});
  final int number;
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => RCard(
        margin: const EdgeInsets.only(bottom: 14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(
              width: 28,
              height: 28,
              alignment: Alignment.center,
              decoration:
                  const BoxDecoration(color: ExpressColors.blueInk, shape: BoxShape.circle),
              child: Text('$number',
                  style: const TextStyle(
                      fontWeight: FontWeight.w900, fontSize: 14, color: RUi.blue)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(title,
                  style: const TextStyle(
                      fontSize: 17, fontWeight: FontWeight.w900, color: ExpressColors.text)),
            ),
          ]),
          const SizedBox(height: 14),
          ...children,
        ]),
      );
}

/// Opción seleccionable en forma de tarjeta.
class ShipChoice extends StatelessWidget {
  const ShipChoice({
    super.key,
    required this.icon,
    required this.title,
    required this.sub,
    required this.selected,
    required this.onTap,
  });
  final IconData icon;
  final String title;
  final String sub;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        selected: selected,
        button: true,
        child: Material(
          color: selected ? ExpressColors.blueInk : ExpressColors.surface,
          shape: RoundedRectangleBorder(
            side: BorderSide(
                color: selected ? RUi.blue : ExpressColors.border, width: selected ? 2 : 1),
            borderRadius: BorderRadius.circular(14),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
              child: Row(children: [
                Icon(icon, size: 20, color: selected ? RUi.blue : ExpressColors.textMuted),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
                    Text(sub, style: shipMuted13),
                  ]),
                ),
              ]),
            ),
          ),
        ),
      );
}

/// Varias piezas en una fila en pantallas anchas y en columna en el teléfono.
class ShipRow extends StatelessWidget {
  const ShipRow({super.key, required this.children, this.gap = 12});
  final List<Widget> children;
  final double gap;

  @override
  Widget build(BuildContext context) {
    if (!shipWide(context)) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final (i, c) in children.indexed) ...[if (i > 0) SizedBox(height: gap), c],
      ]);
    }
    return IntrinsicHeight(
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final (i, c) in children.indexed) ...[
          if (i > 0) SizedBox(width: gap),
          Expanded(child: c),
        ],
      ]),
    );
  }
}

/// Barra de avance del seguimiento: cinco pasos.
class ShipProgress extends StatelessWidget {
  const ShipProgress({super.key, required this.stage});
  final ShipmentStage stage;

  @override
  Widget build(BuildContext context) {
    final step = stage.step;
    final color = shipmentColor(stage);
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (var i = 0; i < shipmentSteps.length; i++) ...[
        if (i > 0) const SizedBox(width: 5),
        Expanded(
          child: Column(children: [
            Container(
              height: 6,
              decoration: BoxDecoration(
                  color: i <= step ? color : shipSoftGray,
                  borderRadius: BorderRadius.circular(9)),
            ),
            const SizedBox(height: 6),
            Text(shipmentSteps[i],
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: shipWide(context) ? 11.5 : 10,
                    height: 1.2,
                    fontWeight: FontWeight.w800,
                    color: i == step ? color : shipLineGray)),
          ]),
        ),
      ],
    ]);
  }
}

/// Punto redondo con borde blanco sobre el mapa.
class _Pin extends StatelessWidget {
  const _Pin(this.icon, this.color);
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 3)),
        child: Icon(icon, size: 18, color: Colors.white),
      );
}

Marker shipPin(LatLng point, IconData icon, Color color) =>
    Marker(point: point, width: 34, height: 34, child: _Pin(icon, color));

/// Mapa con marcadores y líneas; los avisos van encima.
class ShipMap extends StatelessWidget {
  const ShipMap({
    super.key,
    required this.markers,
    required this.fit,
    this.lines = const [],
    this.overlays = const [],
    this.tiles = true,
    this.onTap,
    this.radius = 14,
  });
  final List<Marker> markers;

  /// Puntos que tienen que verse.
  final List<LatLng> fit;
  final List<Polyline> lines;
  final List<Widget> overlays;
  final bool tiles;
  final VoidCallback? onTap;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final center = fit.isEmpty ? const LatLng(-14.8333, -64.9) : fit.first;
    final far = fit.toSet().length > 1;
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: Stack(children: [
        Positioned.fill(
          child: FlutterMap(
            // Se vuelve a encuadrar solo si cambian los puntos fijos.
            key: ValueKey(fit.map((p) => '${p.latitude},${p.longitude}').join(';')),
            options: MapOptions(
              backgroundColor: const Color(0xFFE9EDF3),
              initialCenter: center,
              initialZoom: 15,
              initialCameraFit: far
                  ? CameraFit.coordinates(
                      coordinates: fit,
                      // Arriba van las tarjetas y los pines crecen hacia arriba.
                      padding: const EdgeInsets.fromLTRB(48, 68, 48, 40),
                      maxZoom: 16)
                  : null,
              onTap: onTap == null ? null : (_, __) => onTap!(),
            ),
            children: [
              if (tiles) const ExpressBaseTileLayer(),
              if (lines.isNotEmpty) PolylineLayer(polylines: lines),
              MarkerLayer(markers: markers),
            ],
          ),
        ),
        ...overlays,
      ]),
    );
  }
}

/// Botón flotante «Ver mapa grande».
class ShipBigMapButton extends StatelessWidget {
  const ShipBigMapButton({super.key, required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: Colors.white,
        shape: RoundedRectangleBorder(
            side: const BorderSide(color: ExpressColors.text, width: 2),
            borderRadius: BorderRadius.circular(20)),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onTap,
          child: const Padding(
            padding: EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.fullscreen, size: 18, color: ExpressColors.text),
              SizedBox(width: 6),
              Text('Ver mapa grande',
                  style: TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w800, color: ExpressColors.text)),
            ]),
          ),
        ),
      );
}

/// Carga fallida con «Reintentar».
class ShipRetry extends StatelessWidget {
  const ShipRetry({super.key, required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            FilledButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh),
                label: const Text('Reintentar')),
          ]),
        ),
      );
}

void shipSnack(BuildContext context, String text) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
}
