/// Reglas puras de cuándo conectarse a ZEGO. ZEGO cobra por usuarios activos al
/// mes, así que solo se conecta quien tiene un servicio en curso (o está
/// llamando) y un cupo agotado no se reintenta durante horas.
library;

/// Estados de viaje en los que se puede llamar (igual que la Edge `zego-call`).
const voiceActiveTripStatuses = <String>[
  'driver_assigned',
  'driver_arriving',
  'driver_waiting',
  'in_progress',
];

/// Estados de envío / pedido con repartidor en los que se puede llamar.
const voiceActiveDeliveryStatuses = <String>[
  'accepted',
  'picked_up',
  'in_transit',
];

enum VoiceFailureKind { monthlyLimit, invalidToken, other }

VoiceFailureKind classifyVoiceFailure(Object? error) {
  final text = error?.toString().toLowerCase() ?? '';
  if (text.contains('102002') || text.contains('exceed user mau')) {
    return VoiceFailureKind.monthlyLimit;
  }
  if (text.contains('6000105')) return VoiceFailureKind.invalidToken;
  return VoiceFailureKind.other;
}

/// Código numérico más útil del error de ZEGO, para el registro.
String voiceFailureCode(Object? error) {
  final text = error?.toString() ?? '';
  final inner = RegExp(r'code:\s*(\d{3,})').firstMatch(text)?.group(1);
  if (inner != null) return inner;
  return RegExp(r'\b(\d{6,7})\b').firstMatch(text)?.group(1) ?? '';
}

/// Causa de un fallo de Stream para el registro: corta, sin URL, claves ni
/// tokens. No es para mostrar a las personas.
String streamFailureText(String? cause) {
  final detail = (cause ?? '')
      .replaceAll(RegExp(r'(https?|wss?)://[^\s,}]+', caseSensitive: false), '[url]')
      .replaceAll(RegExp(r'bearer\s+[^\s,}]+', caseSensitive: false), '[oculto]')
      .replaceAll(
          RegExp(r'''(api_?key|token|authorization)["']?\s*[=:]\s*["']?[^\s&,}"']+''',
              caseSensitive: false),
          '[oculto]')
      .replaceAll(RegExp(r'eyJ[\w-]+(\.[\w-]+)*'), '[oculto]')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  if (detail.isEmpty) return 'stream_unavailable';
  return 'stream_unavailable: '
      '${detail.length > 200 ? detail.substring(0, 200) : detail}';
}

/// Memoria de la ejecución actual: límite mensual, registros ya enviados y
/// espera entre reintentos automáticos.
class VoiceConnectionMemory {
  VoiceConnectionMemory({DateTime Function()? now}) : _now = now ?? DateTime.now;

  static const limitPause = Duration(hours: 6);
  static const retryPause = Duration(minutes: 5);

  final DateTime Function() _now;
  DateTime? _limitUntil;
  DateTime? _retryAfter;
  bool _limitReported = false;
  bool _failureReported = false;

  bool get monthlyLimitActive =>
      _limitUntil != null && _now().isBefore(_limitUntil!);

  /// Solo los reintentos automáticos; tocar «Llamar» no espera.
  bool get automaticRetryBlocked =>
      monthlyLimitActive ||
      (_retryAfter != null && _now().isBefore(_retryAfter!));

  /// Devuelve true la primera vez de la ejecución (hay que registrarlo).
  bool noteMonthlyLimit() {
    _limitUntil = _now().add(limitPause);
    if (_limitReported) return false;
    _limitReported = true;
    return true;
  }

  /// Devuelve true solo para el primer error de conexión del arranque.
  bool noteConnectionFailure() {
    _retryAfter = _now().add(retryPause);
    if (_failureReported) return false;
    _failureReported = true;
    return true;
  }

  /// Un servicio nuevo merece un intento sin esperar.
  void newService() => _retryAfter = null;

  /// El servidor pide volver a preguntar el proveedor: sin esperas. El cupo
  /// agotado es de ZEGO y no debe impedir conectar con Stream.
  void refreshed() {
    _limitUntil = null;
    _retryAfter = null;
  }

  void connected() {
    _limitUntil = null;
    _retryAfter = null;
  }
}

/// Identifica el servicio en curso que admite llamada, o null si no hay.
String? voiceServiceKey(
  Map<String, dynamic>? trip,
  Map<String, dynamic>? delivery,
) {
  if (trip != null &&
      voiceActiveTripStatuses.contains(trip['status']?.toString())) {
    return 'trip:${trip['id']}:${trip['driver_id']}';
  }
  final courier = delivery?['courier_id']?.toString() ?? '';
  if (delivery != null &&
      courier.isNotEmpty &&
      voiceActiveDeliveryStatuses.contains(delivery['status']?.toString())) {
    return 'delivery:${delivery['id']}:$courier';
  }
  return null;
}
