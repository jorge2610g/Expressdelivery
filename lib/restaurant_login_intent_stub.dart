void rememberRestaurantLoginIntent() {}

/// true si había un acceso reciente desde el portal de restaurantes (y lo borra).
bool consumeRestaurantLoginIntent() => false;

/// Si el acceso empezó en el portal (intención vigente) y la URL trae el retorno de OAuth
/// (?code= / #access_token / error), reenvía la URL completa a /restaurantes/. true = reenviado.
bool forwardRestaurantOAuthReturnIfPending() => false;
