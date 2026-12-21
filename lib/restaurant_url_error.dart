/// Aviso para el login del portal cuando el enlace del correo (recuperar contraseña)
/// vuelve con un error en la dirección, p. ej. `#error=access_denied&error_code=otp_expired`.
const restaurantExpiredLinkMessage =
    'El enlace venció o ya se usó. Pide uno nuevo con «¿Olvidaste tu contraseña?»';

/// Texto que el login muestra al abrir el portal; se calcula en `main` antes de que
/// Supabase limpie la dirección.
String? restaurantInitialLinkNotice;

/// Devuelve el aviso si [uri] trae un error de autenticación en la consulta o en el
/// fragmento (`error`, `error_code` o `error_description`); si no, null.
String? restaurantLinkErrorNotice(Uri uri) {
  bool has(Map<String, String> p) =>
      p.containsKey('error') ||
      p.containsKey('error_code') ||
      p.containsKey('error_description');
  if (has(uri.queryParameters)) return restaurantExpiredLinkMessage;
  var fragment = uri.fragment;
  final q = fragment.indexOf('?');
  if (q >= 0) fragment = fragment.substring(q + 1);
  try {
    if (has(Uri.splitQueryString(fragment)))
      return restaurantExpiredLinkMessage;
  } catch (_) {}
  return null;
}
