import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Clave de la sesión del portal de restaurantes. La web principal usa la clave por defecto
/// (`sb-<proyecto>-auth-token`); al ser distintas, cada una tiene su propia sesión aunque
/// compartan origen (expressviajes.online).
const restaurantPortalSessionKey = 'sb-express-restaurantes-auth-token';

/// Prefijo del almacenamiento PKCE del portal. gotrue guarda el code verifier con una clave
/// fija ('supabase.auth.token-code-verifier'); con este prefijo el del portal no choca con
/// el de la web principal.
const restaurantPortalPkcePrefix = 'express-restaurantes.';

/// Code verifier PKCE guardado en SharedPreferences con un prefijo propio.
class PrefixedPkceStorage extends GotrueAsyncStorage {
  const PrefixedPkceStorage(this.prefix);

  final String prefix;

  @override
  Future<String?> getItem({required String key}) async =>
      (await SharedPreferences.getInstance()).getString('$prefix$key');

  @override
  Future<void> removeItem({required String key}) async {
    await (await SharedPreferences.getInstance()).remove('$prefix$key');
  }

  @override
  Future<void> setItem({required String key, required String value}) async {
    await (await SharedPreferences.getInstance()).setString(
      '$prefix$key',
      value,
    );
  }
}

/// Almacenamiento PKCE propio del portal.
class RestaurantPortalPkceStorage extends PrefixedPkceStorage {
  const RestaurantPortalPkceStorage() : super(restaurantPortalPkcePrefix);
}
