import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'design/passenger_palette.dart';

/// Iniciales de un local: «La Caleta» → «LC».
String merchantInitials(String name) => name
    .trim()
    .split(RegExp(r'\s+'))
    .where((word) => word.isNotEmpty)
    .take(2)
    .map((word) => word.characters.first.toUpperCase())
    .join();

/// Nombre y logo del local de una solicitud: pedido de restaurante o supermercado, o envío
/// pedido por un local. Null si no es de un local. [ride] es la fila que manda el servidor.
({String name, String? logoUrl})? driverOfferMerchant(
    Map<String, dynamic> ride) {
  final order = ride['marketplace_order_id'] != null;
  if (!order && ride['merchant_courier'] != true) return null;
  // En un envío de un local el servidor pone el local donde iría el pasajero.
  final name = ride[order ? 'merchant_name' : 'passenger_first_name']
          ?.toString()
          .trim() ??
      '';
  if (name.isEmpty) return null;
  return (
    name: name,
    logoUrl: _httpsOrNull(
        ride[order ? 'merchant_image_url' : 'passenger_avatar_url']),
  );
}

String? _httpsOrNull(Object? raw) {
  final url = raw?.toString().trim() ?? '';
  return url.startsWith('https://') ? url : null;
}

/// Logo del local en un círculo; sin logo, o si no carga, sus iniciales.
class DriverMerchantLogo extends StatelessWidget {
  const DriverMerchantLogo({
    super.key,
    required this.name,
    this.url,
    this.size = 44,
  });

  final String name;
  final String? url;
  final double size;

  @override
  Widget build(BuildContext context) {
    final initials = Text(
      merchantInitials(name),
      textScaler: TextScaler.noScaling,
      style: TextStyle(
        color: PassengerPalette.isDark(context)
            ? PassengerPalette.accent(context)
            : PassengerPalette.blueDark,
        fontSize: size * .34,
        fontWeight: FontWeight.w900,
      ),
    );
    final link = _httpsOrNull(url);
    return Semantics(
      image: true,
      label: 'Logo de $name',
      excludeSemantics: true,
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: PassengerPalette.accentSoft(context),
          shape: BoxShape.circle,
        ),
        foregroundDecoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: PassengerPalette.border(context)),
        ),
        child: link == null
            ? initials
            : Image.network(
                link,
                width: size,
                height: size,
                fit: BoxFit.cover,
                cacheWidth: (size * 3).ceil(),
                frameBuilder: (_, child, frame, sync) =>
                    sync || frame != null
                        ? ColoredBox(color: Colors.white, child: child)
                        : initials,
                errorBuilder: (_, __, ___) => initials,
              ),
      ),
    );
  }
}

/// Logo del local en un envío ya aceptado: la fila del viaje no lo trae, así que se pide aparte
/// y se guarda para no repetir la consulta. Mientras llega, o si falla, se ven las iniciales.
class DriverCourierMerchantLogo extends StatefulWidget {
  const DriverCourierMerchantLogo({
    super.key,
    required this.rideId,
    required this.name,
    this.size = 48,
    this.fetch,
  });

  final String rideId;
  final String name;
  final double size;

  /// Solo para pruebas.
  final Future<Object?> Function(String rideId)? fetch;

  @override
  State<DriverCourierMerchantLogo> createState() =>
      _DriverCourierMerchantLogoState();
}

class _DriverCourierMerchantLogoState extends State<DriverCourierMerchantLogo> {
  static final Map<String, String?> _known = {};
  String? _url;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant DriverCourierMerchantLogo oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.rideId != widget.rideId) {
      _url = null;
      _load();
    }
  }

  Future<void> _load() async {
    final id = widget.rideId;
    if (id.isEmpty) return;
    if (_known.containsKey(id)) {
      _url = _known[id];
      return;
    }
    try {
      final raw = await (widget.fetch?.call(id) ??
          Supabase.instance.client
              .rpc('driver_ride_merchant_logo_v1', params: {'p_ride_id': id}));
      final url = _httpsOrNull(raw);
      _known[id] = url;
      if (mounted && widget.rideId == id) setState(() => _url = url);
    } catch (_) {
      // Sin logo: se ven las iniciales.
    }
  }

  @override
  Widget build(BuildContext context) =>
      DriverMerchantLogo(name: widget.name, url: _url, size: widget.size);
}
