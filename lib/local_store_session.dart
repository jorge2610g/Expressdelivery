/// El menú propio de un local (`/local/<nombre>`) comparte dominio con la web de
/// Express, pero tiene su sesión y sus datos guardados aparte. Una sola sesión
/// sirve para todos los menús.
library;

import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'local_store_link.dart';
import 'restaurant_portal_storage.dart';

const localStoreSessionKey = 'sb-express-locales-auth-token';
const localStorePrefix = 'express-locales.';

final localStoreAuthOptions = FlutterAuthClientOptions(
  localStorage: SharedPreferencesLocalStorage(
    persistSessionKey: localStoreSessionKey,
  ),
  pkceAsyncStorage: const PrefixedPkceStorage(localStorePrefix),
);

/// Debe llamarse antes de usar SharedPreferences: así la caché de cuenta, la
/// última ubicación y el resto de los datos del menú no tocan los de la web.
void isolateLocalStore(String slug) {
  SharedPreferences.setPrefix(localStorePrefix);
  activeLocalStoreSlug = slug;
}
