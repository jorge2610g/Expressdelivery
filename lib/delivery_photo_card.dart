import 'package:flutter/material.dart';

import 'core/supabase_client.dart';
import 'design/passenger_palette.dart';
import 'trip_photo_viewer.dart';

/// Foto con la que se entregó el envío o el pedido, para quien lo pidió. El servidor solo
/// la da al terminar; sin foto no ocupa espacio.
class DeliveryPhotoCard extends StatefulWidget {
  /// Devuelve la URL firmada y la hora, o `null` si no hay foto.
  final Future<({String url, DateTime? at})?> Function() load;

  /// Texto bajo la foto en grande.
  final String caption;

  const DeliveryPhotoCard(
      {super.key, required this.load, this.caption = 'Así se entregó tu paquete'});

  factory DeliveryPhotoCard.trip(String tripId) => DeliveryPhotoCard(
        key: ValueKey('delivery-photo-$tripId'),
        load: () => _signed('my_shipment_delivery_photo_v1', {'p_trip_id': tripId}),
      );

  /// Pedido de restaurante o súper.
  factory DeliveryPhotoCard.order(String orderId) => DeliveryPhotoCard(
        key: ValueKey('delivery-photo-order-$orderId'),
        caption: 'Así se entregó tu pedido',
        load: () => _signed(
            'marketplace_order_delivery_photo_v1', {'p_order_id': orderId}),
      );

  static Future<({String url, DateTime? at})?> _signed(
      String function, Map<String, dynamic> params) async {
    final data = await supabase.rpc(function, params: params);
    final path = data is Map ? data['path']?.toString() : null;
    if (path == null || path.isEmpty) return null;
    return (
      url: await supabase.storage
          .from('parcel-evidence')
          .createSignedUrl(path, 3600),
      at: DateTime.tryParse(data['at']?.toString() ?? '')?.toLocal(),
    );
  }

  @override
  State<DeliveryPhotoCard> createState() => _DeliveryPhotoCardState();
}

class _DeliveryPhotoCardState extends State<DeliveryPhotoCard> {
  ({String url, DateTime? at})? _photo;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final photo = await widget.load();
      if (mounted && photo != null) setState(() => _photo = photo);
    } catch (_) {} // Sin foto la pantalla queda como antes.
  }

  @override
  Widget build(BuildContext context) {
    final photo = _photo;
    if (photo == null) return const SizedBox.shrink();
    final at = photo.at;
    final time = at == null
        ? ''
        : ' · ${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}';
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: PassengerPalette.surface(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: PassengerPalette.border(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Foto de la entrega$time',
              style: TextStyle(
                  color: PassengerPalette.text(context),
                  fontWeight: FontWeight.w800)),
          const SizedBox(height: 10),
          Semantics(
            button: true,
            label: 'Ver la foto de la entrega',
            child: InkWell(
              onTap: () => showTripPhotoViewer(
                context,
                title: 'Foto de la entrega',
                icon: Icons.photo_camera_rounded,
                caption: widget.caption,
                networkUrl: photo.url,
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.network(
                  photo.url,
                  height: 180,
                  width: double.infinity,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => Text('No se pudo cargar la foto.',
                      style: TextStyle(color: PassengerPalette.muted(context))),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
