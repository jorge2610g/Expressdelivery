// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use

import 'dart:convert';
import 'dart:html' as html;

const _key = 'express.localStoreLogin';

void rememberLocalStoreLogin(String slug, String cart) {
  try {
    html.window.sessionStorage[_key] = jsonEncode({
      'slug': slug,
      'cart': cart,
      'at': DateTime.now().millisecondsSinceEpoch,
    });
  } catch (_) {}
}

/// Se usa una sola vez y dura 15 minutos.
({String slug, String cart})? takeLocalStoreLogin() {
  try {
    final raw = html.window.sessionStorage.remove(_key);
    if (raw == null) return null;
    final data = jsonDecode(raw) as Map;
    final age = DateTime.now().millisecondsSinceEpoch - (data['at'] as int);
    if (age < 0 || age > const Duration(minutes: 15).inMilliseconds) return null;
    return (slug: data['slug'].toString(), cart: data['cart'].toString());
  } catch (_) {
    return null;
  }
}

/// La dirección vuelve a ser la del local: al recargar se queda en él.
void showLocalStorePath(String slug) {
  try {
    if (html.window.location.pathname == '/local/$slug') return;
    html.window.history.replaceState(null, '', '/local/$slug');
  } catch (_) {}
}
