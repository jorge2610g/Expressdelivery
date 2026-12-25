/// Enlace propio de cada local: `https://expressviajes.online/local/<nombre>`.
/// Es la misma web de Express mostrando un solo local.
library;

final _slug = RegExp(r'^[a-z0-9]+(-[a-z0-9]+)*$');

String? _clean(String? raw) {
  final value = raw?.trim().toLowerCase() ?? '';
  return value.length <= 64 && _slug.hasMatch(value) ? value : null;
}

/// Nombre del local en `/local/<nombre>` o `?local=<nombre>` (vuelta del correo).
String? localStoreSlugFromUri(Uri uri) {
  final path = uri.pathSegments.where((s) => s.trim().isNotEmpty).toList();
  if (path.length == 2 && path.first.toLowerCase() == 'local') {
    return _clean(path[1]);
  }
  return path.isEmpty ? _clean(uri.queryParameters['local']) : null;
}

/// Local del menú propio abierto en esta página; null en la web y en la app.
String? activeLocalStoreSlug;

/// Lo que se comparte.
String localStoreUrl(String slug) => 'https://expressviajes.online/local/$slug';

/// Google y el correo vuelven a la raíz de la web con estos datos.
bool isAuthReturnUri(Uri uri) =>
    uri.queryParameters.containsKey('code') ||
    uri.queryParameters.containsKey('error') ||
    uri.fragment.contains('access_token=') ||
    uri.fragment.contains('error=');
