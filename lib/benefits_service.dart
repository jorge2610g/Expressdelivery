import 'core/runtime_channel.dart';
import 'core/supabase_client.dart';

/// Read only surface for the account's available benefits. Campaigns and
/// rewards are never redeemed here; ride settlement remains authoritative.
class BenefitsService {
  /// [role] es 'driver' o 'passenger'; el servidor solo devuelve los
  /// programas dirigidos a ese público.
  Future<Map<String, dynamic>> overview({String? role}) async {
    final raw = await supabase.rpc('my_benefits_overview', params: {
      'p_channel': ExpressRuntimeChannel.name,
      'p_role': role,
    });
    if (raw is! Map) throw StateError('Beneficios no disponibles.');
    return Map<String, dynamic>.from(raw);
  }

  /// Avance del pasajero en las campañas de fidelidad de su zona. Falla en
  /// vacío: si no se puede leer, la tarjeta se muestra sin barra de avance.
  Future<List<Map<String, dynamic>>> loyaltyProgress() async {
    try {
      final raw = await supabase.rpc('benefit_loyalty_progress_v1', params: {
        'p_channel': ExpressRuntimeChannel.name,
      });
      if (raw is! List) return const [];
      return raw
          .whereType<Map>()
          .map((row) => Map<String, dynamic>.from(row))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  /// «Cupones y beneficios» del pasajero: viaje gratis, cupones que puede usar y usados.
  Future<Map<String, dynamic>> passengerBenefits() async {
    final raw = await supabase.rpc('passenger_benefits_v1', params: {
      'p_channel': ExpressRuntimeChannel.name,
    });
    if (raw is! Map) throw StateError('Beneficios no disponibles.');
    return Map<String, dynamic>.from(raw);
  }

  Future<Map<String, dynamic>> driverReferralStatus() async {
    final raw = await supabase.rpc('my_driver_referral_status', params: {
      'p_channel': ExpressRuntimeChannel.name,
    });
    if (raw is! Map) throw StateError('Referidos de conductores no disponibles.');
    return Map<String, dynamic>.from(raw);
  }

  Future<Map<String, dynamic>> applyDriverReferralCode(String code) async {
    final raw = await supabase.rpc('apply_driver_referral_code', params: {
      'p_code': code.trim().toUpperCase(),
      'p_channel': ExpressRuntimeChannel.name,
    });
    if (raw is! Map) throw StateError('No se pudo aplicar el código.');
    return Map<String, dynamic>.from(raw);
  }

  Future<Map<String, dynamic>> joinDriverChallenge(String programId) async {
    final raw = await supabase.rpc('driver_join_benefit_challenge', params: {
      'p_program_id': programId,
      'p_channel': ExpressRuntimeChannel.name,
    });
    if (raw is! Map) throw StateError('No se pudo registrar tu inscripción.');
    return Map<String, dynamic>.from(raw);
  }

  /// Read-only check of a ride coupon before the ride is created.
  Future<Map<String, dynamic>> validateCoupon({
    required String code,
    required double latitude,
    required double longitude,
    required String category,
    required num fare,
    required String paymentMethod,
  }) async {
    final raw = await supabase.rpc('validate_benefit_coupon', params: {
      'p_code': code.trim().toUpperCase(),
      'p_channel': ExpressRuntimeChannel.name,
      'p_lat': latitude,
      'p_lng': longitude,
      'p_category': category,
      'p_fare': fare,
      'p_payment_method': paymentMethod,
    });
    if (raw is! Map) throw StateError('No se pudo validar el cupón.');
    return Map<String, dynamic>.from(raw);
  }

  /// Carga un cupón de regalo en la cuenta del pasajero (la primera cuenta que lo escribe se
  /// lo queda). `status`: claimed, already_yours, taken, expired, disabled, throttled o
  /// not_gift (el código no es un regalo: se valida como cupón normal).
  Future<Map<String, dynamic>> claimGiftCoupon(String code) async {
    final raw = await supabase.rpc('claim_gift_coupon_v1', params: {
      'p_code': code.trim().toUpperCase(),
      'p_channel': ExpressRuntimeChannel.name,
    });
    if (raw is! Map) throw StateError('No se pudo cargar el cupón.');
    return Map<String, dynamic>.from(raw);
  }

  /// Cupones que el pasajero puede usar ahora (los de aplicación automática y los suyos),
  /// validados por el servidor. Lista vacía si el interruptor del panel está apagado.
  Future<List<Map<String, dynamic>>> availableCoupons({
    required double latitude,
    required double longitude,
    required String category,
    required num fare,
    required String paymentMethod,
  }) async {
    final raw = await supabase.rpc('available_coupons_v1', params: {
      'p_channel': ExpressRuntimeChannel.name,
      'p_lat': latitude,
      'p_lng': longitude,
      'p_category': category,
      'p_fare': fare,
      'p_payment_method': paymentMethod,
    });
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((row) => Map<String, dynamic>.from(row))
        .toList();
  }

  /// Cupón de «solo primer viaje» que el pasajero puede usar ahora, validado por el servidor
  /// con las mismas reglas que un código escrito a mano. {valid:false} si no hay ninguno.
  Future<Map<String, dynamic>> autoFirstTripCoupon({
    required double latitude,
    required double longitude,
    required String category,
    required num fare,
    required String paymentMethod,
  }) async {
    final raw = await supabase.rpc('auto_first_trip_coupon_v1', params: {
      'p_channel': ExpressRuntimeChannel.name,
      'p_lat': latitude,
      'p_lng': longitude,
      'p_category': category,
      'p_fare': fare,
      'p_payment_method': paymentMethod,
    });
    if (raw is! Map) return const {'valid': false};
    return Map<String, dynamic>.from(raw);
  }
}
