import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  String read(String path) => File(path).readAsStringSync();

  test('el portal usa sesión y verifier PKCE propios', () {
    final portal = read('lib/restaurant_portal_web.dart');
    final storage = read('lib/restaurant_portal_storage.dart');
    expect(portal, contains('persistSessionKey: restaurantPortalSessionKey'));
    expect(
      portal,
      contains('pkceAsyncStorage: const RestaurantPortalPkceStorage()'),
    );
    expect(storage, contains("'sb-express-restaurantes-auth-token'"));
    expect(storage, contains('restaurantPortalPkcePrefix'));
    // La web principal conserva la clave por defecto: no se fuerza otra.
    expect(read('lib/web_main.dart'), isNot(contains('persistSessionKey')));
  });

  test('cerrar sesión en el portal es local', () {
    expect(
      read('lib/restaurant_portal_web.dart'),
      contains('signOut(scope: SignOutScope.local)'),
    );
  });

  test('web_main ya no desvía a /restaurantes/ después del login', () {
    final main = read('lib/web_main.dart');
    expect(main, isNot(contains('goToRestaurantPortal')));
    expect(main, isNot(contains('consumeRestaurantLoginIntent')));
  });

  test('web_main reenvía retorno OAuth solo con intención vigente, antes de inicializar', () {
    final main = read('lib/web_main.dart');
    final forward = main.indexOf('forwardRestaurantOAuthReturnIfPending()');
    expect(forward, greaterThan(0));
    expect(forward, lessThan(main.indexOf('Supabase.initialize(')));
    final web = read('lib/restaurant_login_intent_web.dart');
    expect(web, contains("fragment.contains('access_token=')"));
    expect(web, contains("query.containsKey('code')"));
    expect(web, contains('consumeRestaurantLoginIntent()'));
    expect(web, contains('minutes: 15'));
    expect(web, contains("path: '/restaurantes/'"));
  });

  test('canales, avisos y rutas de cada web no se cruzan', () {
    final html = read('web/index.html');
    final isolation = html.indexOf("super('express-restaurantes.' + name)");
    expect(isolation, greaterThan(0));
    expect(isolation, lessThan(html.indexOf('flutter_bootstrap.js')));
    expect(html, contains("location.replace('/restaurantes/' +"));
    final worker = read('web/express_push_sw.js');
    expect('isOwnClient(client)'.allMatches(worker).length, 3);
  });

  test('el portal no salta a la raíz por su cuenta', () {
    for (final f in Directory('lib').listSync().whereType<File>().where(
      (f) => RegExp(r'restaurant_.*\.dart$').hasMatch(f.path),
    )) {
      final src = f.readAsStringSync();
      expect(src, isNot(contains("location.replace('/')")), reason: f.path);
    }
  });
}
