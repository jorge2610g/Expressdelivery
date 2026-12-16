// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use

import 'dart:html' as html;

const _key = 'express.restaurantLoginIntent';

void rememberRestaurantLoginIntent() {
  try {
    html.window.sessionStorage[_key] =
        DateTime.now().millisecondsSinceEpoch.toString();
  } catch (_) {}
}

bool consumeRestaurantLoginIntent() {
  try {
    final startedAt = int.tryParse(html.window.sessionStorage[_key] ?? '');
    html.window.sessionStorage.remove(_key);
    if (startedAt == null) return false;
    final age = DateTime.now().millisecondsSinceEpoch - startedAt;
    return age >= 0 && age <= const Duration(minutes: 15).inMilliseconds;
  } catch (_) {
    return false;
  }
}

bool _hasOAuthReturnParams(Uri uri) {
  final query = uri.queryParameters;
  final fragment = uri.fragment;
  return query.containsKey('code') ||
      query.containsKey('error') ||
      query.containsKey('error_description') ||
      fragment.contains('access_token=') ||
      fragment.contains('error=');
}

/// Si el acceso empezó en el portal (intención vigente) y la URL trae el retorno de OAuth
/// (?code= / #access_token / error), reenvía la URL completa a /restaurantes/. true = reenviado.
/// Solo completa el login iniciado en el portal; cualquier otra visita a / se queda en /.
bool forwardRestaurantOAuthReturnIfPending() {
  try {
    final uri = Uri.base;
    if (!_hasOAuthReturnParams(uri)) return false;
    if (!consumeRestaurantLoginIntent()) return false;
    final target = Uri(
      path: '/restaurantes/',
      query: uri.hasQuery ? uri.query : null,
      fragment: uri.fragment.isEmpty ? null : uri.fragment,
    );
    html.window.location.replace(target.toString());
    return true;
  } catch (_) {
    return false;
  }
}
