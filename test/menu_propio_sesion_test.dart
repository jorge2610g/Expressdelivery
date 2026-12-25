import 'dart:convert';
import 'dart:io';

import 'package:expressdelivery/core/account_device_cache.dart';
import 'package:expressdelivery/local_store_link.dart';
import 'package:expressdelivery/local_store_session.dart';
import 'package:expressdelivery/restaurant_portal_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

String _script(String file, String marker) => File(file)
    .readAsStringSync()
    .split('<script>')
    .map((s) => s.split('</script>').first)
    .firstWhere((s) => s.contains(marker));

/// Ejecuta el script real de la página con un navegador simulado.
Object? _node(String program, Map<String, Object?> input) {
  final result = Process.runSync('node', ['-e', program, jsonEncode(input)]);
  expect(result.exitCode, 0, reason: '${result.stderr}');
  return jsonDecode(result.stdout as String);
}

const _indexRunner = r'''
const vm = require('vm'), inp = JSON.parse(process.argv[1]);
const out = inp.cases.map((c) => {
  const u = new URL(c.url), names = [];
  class Channel { constructor(n) { names.push(n); } }
  const window = { BroadcastChannel: Channel };
  vm.runInNewContext(inp.src, {
    window, URLSearchParams,
    document: { querySelector: () => ({ getAttribute: () => c.base || '/' }) },
    location: { pathname: u.pathname, search: u.search, hash: u.hash, replace() {} },
    // Sin removeItem: la marca la consume la app.
    sessionStorage: { getItem: () => c.mark },
  });
  new window.BroadcastChannel('x');
  return names[0];
});
console.log(JSON.stringify(out));
''';

const _pagoRunner = r'''
const vm = require('vm'), inp = JSON.parse(process.argv[1]);
const out = inp.cases.map((search) => {
  const els = { t: {}, p: {}, b: { href: 'https://expressviajes.online/', textContent: 'Volver a Express' } };
  vm.runInNewContext(inp.src, {
    URLSearchParams, location: { search }, navigator: { userAgent: 'Chrome' },
    document: { getElementById: (id) => els[id] }, window: {},
  });
  return [els.b.href, els.b.textContent];
});
console.log(JSON.stringify(out));
''';

void main() {
  test('sesión y PKCE distintos de la web y del portal', () async {
    expect(localStoreSessionKey, 'sb-express-locales-auth-token');
    expect(localStoreSessionKey, isNot(restaurantPortalSessionKey));
    expect(localStoreSessionKey, isNot(startsWith('sb-zgpijrznvaskgcmauwxx')));
    expect(localStorePrefix, isNot(restaurantPortalPkcePrefix));

    SharedPreferences.setMockInitialValues({});
    const key = 'supabase.auth.token-code-verifier';
    await const PrefixedPkceStorage(localStorePrefix).setItem(key: key, value: 'menu');
    await const RestaurantPortalPkceStorage().setItem(key: key, value: 'portal');
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('express-locales.$key'), 'menu');
    expect(prefs.getString('express-restaurantes.$key'), 'portal');
    expect(prefs.getString(key), isNull);
    expect(await const PrefixedPkceStorage(localStorePrefix).getItem(key: key), 'menu');
  });

  test('entrar o salir en el menú no toca los datos de la web', () async {
    SharedPreferences.setMockInitialValues({
      accountUidMarkerKey: 'cuenta-web',
      'express_last_valid_location_v1': 'web',
    });
    isolateLocalStore('pizza');
    expect(activeLocalStoreSlug, 'pizza');
    await switchAccountDeviceCachesIfNeeded('cuenta-menu');
    await clearAccountDeviceCaches();
    SharedPreferences.resetStatic();
    SharedPreferences.setPrefix('flutter.');
    final web = await SharedPreferences.getInstance();
    expect(web.getString(accountUidMarkerKey), 'cuenta-web');
    expect(web.getString('express_last_valid_location_v1'), 'web');
    activeLocalStoreSlug = null;
  });

  test('web_main separa antes de guardar o iniciar Supabase', () {
    final main = File('lib/web_main.dart').readAsStringSync();
    final isolate = main.indexOf('isolateLocalStore(initialStoreSlug)');
    expect(isolate, greaterThan(0));
    expect(isolate, lessThan(main.indexOf('SalesCodeStore.save')));
    expect(isolate, lessThan(main.indexOf('Supabase.initialize(')));
    expect(main, contains('? localStoreAuthOptions'));
    expect(main,
        contains('if (widget.initialStoreSlug == null) await stopPushBeforeSignOut();'));
    expect('stopPushBeforeSignOut()'.allMatches(main).length, 1);
    final auth = File('lib/auth_entry.dart').readAsStringSync();
    final google = auth.substring(auth.indexOf('Future<void> _signInWithGoogle()'));
    expect(google.indexOf('_emailRedirectUrl()'),
        lessThan(google.indexOf('signInWithOAuth')));
  });

  test('index.html separa los avisos con las mismas reglas que la app', () {
    final now = DateTime.now().millisecondsSinceEpoch;
    String mark(int minutes) =>
        jsonEncode({'slug': 'pizza', 'cart': '[]', 'at': now - minutes * 60000});
    const web = 'https://expressviajes.online';
    final cases = <(String, String?, bool)>[
      ('$web/local/pizza-tattu', null, true),
      ('$web/local/Pizza', null, true),
      ('$web/?local=pizza&code=1', null, true),
      ('$web/?code=1', mark(1), true),
      ('$web/?error=access_denied', mark(14), true),
      ('$web/#access_token=x', mark(1), true),
      ('$web/?code=1', mark(16), false),
      ('$web/?code=1', mark(-1), false),
      ('$web/?code=1', null, false),
      ('$web/', mark(1), false),
      ('$web/', null, false),
      ('$web/local/a/b', null, false),
      ('$web/local/-mal', null, false),
    ];
    final names = _node(_indexRunner, {
      'src': _script('web/index.html', 'esMenuPropio'),
      'cases': [
        for (final c in cases) {'url': c.$1, 'mark': c.$2},
        {'url': '$web/restaurantes/?local=a', 'base': '/restaurantes/'},
      ],
    }) as List;
    for (var i = 0; i < cases.length; i++) {
      final (url, _, menu) = cases[i];
      expect(names[i], menu ? 'express-locales.x' : 'x', reason: url);
      // Lo que decide la app por la dirección coincide.
      if (localStoreSlugFromUri(Uri.parse(url)) != null) {
        expect(menu, isTrue, reason: url);
      }
    }
    expect(names.last, 'express-restaurantes.x');
  });

  test('regreso de Mercado Pago: al menú solo con un nombre válido', () {
    final out = _node(_pagoRunner, {
      'src': _script('web/pago/index.html', 'collection_status'),
      'cases': [
        '?o=web&l=pizza-tattu',
        '?o=web&l=..%2F..%2Fx',
        '?o=web&l=%3Cx%3E',
        '?o=web&l=${'a' * 65}',
        '?o=web',
      ],
    }) as List;
    expect(out.first,
        ['https://expressviajes.online/local/pizza-tattu', 'Volver al menú']);
    for (final other in out.skip(1)) {
      expect(other, ['https://expressviajes.online/', 'Volver a Express']);
    }
  });

  test('el nombre viaja solo desde el menú y el servidor lo comprueba', () {
    final service = File('lib/services/express_service.dart').readAsStringSync();
    expect(service,
        contains("if (activeLocalStoreSlug != null) 'local_slug': activeLocalStoreSlug,"));
    final fn = File('supabase/functions/marketplace-payments/index.ts')
        .readAsStringSync();
    expect(fn, contains("if (store?.share_slug === body.local_slug) localSlug"));
    expect(fn, contains(".eq('id',order.merchant_id)"));
    expect(fn, contains("(localSlug ? '&l=' + encodeURIComponent(localSlug) : '')"));
  });
}
