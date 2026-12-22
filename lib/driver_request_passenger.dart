import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Datos del pasajero que el backend adjunta a cada solicitud para el conductor
/// (migración 20261112120000): primer nombre, foto y calificación.
/// El teléfono nunca llega aquí; sigue reservado al viaje activo.
class DriverRequestPassenger {
  const DriverRequestPassenger({
    required this.firstName,
    required this.avatarUrl,
    required this.rating,
    required this.ratingCount,
    this.verified = false,
    this.profilePhotoPath,
  });

  final String? firstName;
  final String? avatarUrl;
  final double? rating;
  final int ratingCount;

  /// El pasajero pasó la verificación de identidad (carnet y selfie). Solo una marca: el servidor
  /// nunca manda el carnet ni sus datos.
  final bool verified;

  /// Foto de perfil verificada (ruta en el depósito privado `passenger-profile`); solo si está verificado.
  final String? profilePhotoPath;

  /// Devuelve null si la fila no trae ningún dato del pasajero (respuesta
  /// anterior a la migración, o pedido de restaurante/marketplace).
  static DriverRequestPassenger? fromRide(Map<String, dynamic> ride) {
    final hasAny = ride.containsKey('passenger_first_name') ||
        ride.containsKey('passenger_rating_count') ||
        ride.containsKey('passenger_rating') ||
        ride.containsKey('passenger_avatar_url') ||
        ride.containsKey('passenger_verified');
    if (!hasAny) return null;

    String? clean(Object? raw) {
      final text = raw?.toString().trim();
      return text == null || text.isEmpty ? null : text;
    }

    final rawRating = ride['passenger_rating'];
    final rating = rawRating is num
        ? rawRating.toDouble()
        : double.tryParse(rawRating?.toString() ?? '');
    final rawCount = ride['passenger_rating_count'];
    final count = rawCount is num
        ? rawCount.toInt()
        : int.tryParse(rawCount?.toString() ?? '') ?? 0;

    final avatar = clean(ride['passenger_avatar_url']);
    final avatarUri = avatar == null ? null : Uri.tryParse(avatar);
    final safeAvatar = avatarUri != null &&
            (avatarUri.scheme == 'https' || avatarUri.scheme == 'http')
        ? avatar
        : null;

    return DriverRequestPassenger(
      firstName: clean(ride['passenger_first_name']),
      avatarUrl: safeAvatar,
      rating: rating,
      ratingCount: count < 0 ? 0 : count,
      verified: ride['passenger_verified'] == true,
      profilePhotoPath: ride['passenger_verified'] == true
          ? clean(ride['passenger_profile_photo_path'])
          : null,
    );
  }

  /// Nombre a mostrar; si no hay nombre, una palabra neutra.
  String get displayName => firstName ?? 'Pasajero';

  /// Texto de la marca de seguridad para la oferta.
  static const String verifiedLabel = 'Pasajero verificado';

  bool get hasRating => rating != null && ratingCount > 0;

  /// Línea para la tarjeta: «★ 3.3 · 3 calificaciones» o un texto neutro.
  String get ratingLabel {
    if (!hasRating) return 'Sin calificaciones aún';
    final stars = rating!.toStringAsFixed(1);
    final noun = ratingCount == 1 ? 'calificación' : 'calificaciones';
    return '★ $stars · $ratingCount $noun';
  }

  /// Versión corta para la tarjeta de la solicitud: «★ 4.9 (37)».
  String get shortRatingLabel => hasRating
      ? '★ ${rating!.toStringAsFixed(1)} ($ratingCount)'
      : 'Sin calificaciones aún';

  /// Versión corta para la tarjeta flotante: «Anita ★ 3.3 (3)».
  String get floatingSummary {
    if (!hasRating) return verified ? '$displayName · ✔ verificado' : displayName;
    return '$displayName ★ ${rating!.toStringAsFixed(1)} ($ratingCount)';
  }
}

/// Foto de perfil verificada del pasajero para la oferta del conductor. Se pide con una dirección
/// temporal del depósito privado; si no se puede cargar, no se muestra nada.
class DriverVerifiedPassengerPhoto extends StatefulWidget {
  const DriverVerifiedPassengerPhoto({super.key, required this.path, this.size = 44});

  final String path;
  final double size;

  @override
  State<DriverVerifiedPassengerPhoto> createState() =>
      _DriverVerifiedPassengerPhotoState();
}

class _DriverVerifiedPassengerPhotoState
    extends State<DriverVerifiedPassengerPhoto> {
  String? _url;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant DriverVerifiedPassengerPhoto oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.path != widget.path) _load();
  }

  Future<void> _load() async {
    try {
      final url = await Supabase.instance.client.storage
          .from('passenger-profile')
          .createSignedUrl(widget.path, 600);
      if (mounted) setState(() => _url = url);
    } catch (_) {
      // Sin foto: la oferta se ve igual.
    }
  }

  @override
  Widget build(BuildContext context) {
    final url = _url;
    if (url == null) return SizedBox(width: widget.size, height: widget.size);
    return ClipOval(
      child: Image.network(
        url,
        key: const Key('driver-verified-passenger-photo'),
        width: widget.size,
        height: widget.size,
        fit: BoxFit.cover,
        cacheWidth: (widget.size * 2).ceil(),
        errorBuilder: (_, __, ___) =>
            SizedBox(width: widget.size, height: widget.size),
      ),
    );
  }
}
