/// Aviso al conductor: qué viajes cuentan para los retos.
const String kChallengeFixedPriceNote =
    'Para los retos solo son válidos los viajes con precio fijo. Los viajes normales no cuentan.';

/// Texto claro para el conductor cuando no puede inscribirse en un reto.
/// Evita mostrar el error técnico (PostgrestException, código, detalles).
String friendlyChallengeJoinError(Object error) {
  var raw = error.toString();
  // PostgrestException(message: ..., code: ..., details: ..., hint: ...)
  final match = RegExp(r'message:\s*(.*?)(?:,\s*code:|\)$|$)', dotAll: true).firstMatch(raw);
  if (match != null && (match.group(1) ?? '').trim().isNotEmpty) {
    raw = match.group(1)!.trim();
  }
  final text = raw.toLowerCase();
  if (text.contains('exclusivo')) {
    return 'Ya estás inscrito en otro reto de esta semana. '
        'Los retos exclusivos no se pueden combinar.';
  }
  if (text.contains('compatible')) {
    return 'Este reto no se puede combinar con el reto en el que ya estás inscrito.';
  }
  if (text.contains('no está disponible') || text.contains('no esta disponible')) {
    return 'Este reto ya no está disponible en tu zona.';
  }
  if (text.contains('zona activa')) {
    return 'Para inscribirte necesitas tener una zona activa.';
  }
  if (text.contains('no autorizado')) {
    return 'No puedes inscribirte con esta cuenta.';
  }
  return 'No se pudo inscribir. Inténtalo de nuevo en unos minutos.';
}

/// Nombre del reto en el que el conductor ya está inscrito y que impide entrar
/// a [item], o null si puede inscribirse. Replica la regla del servidor:
/// si alguno de los dos es exclusivo no se combinan; si no, deben ser compatibles.
String? challengeBlockedBy(
  Map<String, dynamic> item,
  Iterable<Map<String, dynamic>> allChallenges,
) {
  bool exclusiveOf(Map<String, dynamic> row) {
    final config = row['config'];
    return config is Map && config['exclusive'] == true;
  }

  bool lists(Map<String, dynamic> row, String? otherId) {
    final config = row['config'];
    if (config is! Map || otherId == null) return false;
    final compatible = config['compatible_programs'];
    return compatible is List && compatible.map((e) => e.toString()).contains(otherId);
  }

  final id = item['id']?.toString();
  for (final other in allChallenges) {
    final otherId = other['id']?.toString();
    if (otherId == null || otherId == id) continue;
    final challenge = other['challenge'];
    if (challenge is! Map || challenge['enrolled'] != true) continue;
    if (exclusiveOf(item) || exclusiveOf(other)) {
      return other['name']?.toString() ?? 'otro reto';
    }
    if (!lists(item, otherId) && !lists(other, id)) {
      return other['name']?.toString() ?? 'otro reto';
    }
  }
  return null;
}
