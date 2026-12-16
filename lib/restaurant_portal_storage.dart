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

/// Almacenamiento PKCE (code verifier) propio del portal, con prefijo en SharedPreferences.
class RestaurantPortalPkceStorage extends GotrueAsyncStorage {
  const RestaurantPortalPkceStorage();

  @override
  Future<String?> getItem({required String key}) async =>
      (await SharedPreferences.getInstance()).getString(
        '$restaurantPortalPkcePrefix$key',
      );

  @override
  Future<void> removeItem({required String key}) async {
    await (await SharedPreferences.getInstance()).remove(
      '$restaurantPortalPkcePrefix$key',
    );
  }

  @override
  Future<void> setItem({required String key, required String value}) async {
    await (await SharedPreferences.getInstance()).setString(
      '$restaurantPortalPkcePrefix$key',
      value,
    );
  }
}
