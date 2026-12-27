import 'dart:async';

import 'package:expressdelivery/services/express_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Sin red, el error debe llegar solo a quien llama, nunca suelto a la zona.
void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'http://127.0.0.1:1',
      anonKey: 'prueba',
      authOptions: const FlutterAuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient(
        (_) async => throw http.ClientException('Failed host lookup'),
      ),
    );
  });

  Future<void> check(Future<Object?> Function(ExpressService) call) async {
    final uncaught = <Object>[];
    Object? received;
    final done = Completer<void>();
    runZonedGuarded(() async {
      try {
        await call(ExpressService());
      } catch (error) {
        received = error;
      }
      await Future<void>.delayed(const Duration(milliseconds: 50));
      done.complete();
    }, (error, _) => uncaught.add(error));
    await done.future;
    expect('$received', contains('Failed host lookup'));
    expect(uncaught, isEmpty);
  }

  test('configuración: el error no queda sin capturar', () async {
    await check((service) => service.runtimeConfig(forceRefresh: true));
  });

  test('catálogo de servicios: el error no queda sin capturar', () async {
    await check((service) => service.serviceCatalog(forceRefresh: true));
  });
}
