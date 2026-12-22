/// Mensajes de error claros para el usuario.
///
/// La app mostraba errores técnicos (PostgrestException, códigos, "Bad state",
/// "SocketException"…). Esta función los traduce: si el servidor ya explica el
/// problema en español (los `raise exception` de la base), se muestra esa frase;
/// si es un fallo técnico, se muestra un texto genérico claro.
library;

const _genericRetry =
    'Ocurrió un problema. Inténtalo de nuevo; si persiste, contacta con soporte.';
const _offline =
    'No hay conexión o es inestable. Revisa tu internet e inténtalo de nuevo.';

final _technical = RegExp(
  r'Exception|Error\b|PostgrestException|AuthException|StorageException|'
  r'FormatException|RangeError|TypeError|NoSuchMethod|StackTrace|'
  r'permission denied|violates|duplicate key|syntax|relation |column |'
  r'function .* does not exist|JWT|\bnull\b|type .* is not a subtype|'
  r'code:|details:|hint:|statusCode|HTTP \d{3}|\b(4|5)\d\d\b|'
  r'socket|handshake|certificate|failed host lookup|xmlhttprequest|'
  r'timed? ?out|minified|Unhandled|Instance of',
  caseSensitive: false,
);

final _networkError = RegExp(
  r'SocketException|ClientException|Failed host lookup|XMLHttpRequest|'
  r'HandshakeException|Connection (closed|refused|reset)|Network is unreachable|'
  r'TimeoutException|timed out|Software caused connection abort|'
  r'AuthRetryableFetchException',
  caseSensitive: false,
);

/// Falló la conexión, no la operación: conviene reintentar solo.
bool isConnectionError(Object? error) =>
    error != null && _networkError.hasMatch(error.toString());

String _coreMessage(Object error) {
  var raw = error.toString().trim();
  // PostgrestException(message: ..., code: ..., details: ..., hint: ...)
  final postgrest = RegExp(r'message:\s*(.*?)(?:,\s*code:|\)\s*$|$)', dotAll: true)
      .firstMatch(raw);
  if (postgrest != null && (postgrest.group(1) ?? '').trim().isNotEmpty) {
    raw = postgrest.group(1)!.trim();
  }
  raw = raw
      .replaceFirst(RegExp(r'^(Bad state|Invalid argument\(s\)|Exception|StateError):\s*'), '')
      .trim();
  return raw;
}

bool _looksLikeHumanSpanish(String text) {
  if (text.isEmpty || text.length > 220) return false;
  if (_technical.hasMatch(text)) return false;
  // Frases del servidor y de la app: empiezan con mayúscula/signo y tienen
  // varias palabras, normalmente con vocales acentuadas o palabras comunes.
  final words = text.split(RegExp(r'\s+'));
  if (words.length < 2) return false;
  return RegExp(r'[áéíóúñ¿¡]|\b(no|el|la|los|las|tu|tus|de|del|para|con|por|ya|este|esta|solicitud|viaje|cuenta|pago|incorrecto|vencid[ao]|inv[aá]lid[ao]|disponible|permiso|saldo|cancelad[ao]|oferta|conductor|pasajero|zona|monto|tarifa|documento|registrad[ao]|existe|autorizad[ao]|requiere|necesit\w+|debe|puede|falta|activ[ao]|aprobad[ao]|c[oó]digo|correo|tel[eé]fono)\b',
          caseSensitive: false)
      .hasMatch(text);
}

/// Texto claro para mostrar a la persona a partir de cualquier error.
String friendlyAppError(Object? error) {
  if (error == null) return _genericRetry;
  final raw = error.toString();
  if (_networkError.hasMatch(raw)) return _offline;
  final core = _coreMessage(error);
  if (_looksLikeHumanSpanish(core)) {
    return core.endsWith('.') || core.endsWith('!') || core.endsWith('?')
        ? core
        : '$core.';
  }
  return _genericRetry;
}

/// «No se pudo cancelar» + motivo claro. Si el motivo es técnico, solo el
/// aviso genérico de reintento.
String friendlyActionError(String prefix, Object? error) {
  final cleanPrefix = prefix.trim().replaceAll(RegExp(r'[:\s]+$'), '');
  if (error == null) return '$cleanPrefix. $_genericRetry';
  final raw = error.toString();
  if (_networkError.hasMatch(raw)) return '$cleanPrefix. $_offline';
  final core = _coreMessage(error);
  if (_looksLikeHumanSpanish(core)) {
    final end = core.endsWith('.') || core.endsWith('!') || core.endsWith('?')
        ? core
        : '$core.';
    return '$cleanPrefix: $end';
  }
  return '$cleanPrefix. $_genericRetry';
}
