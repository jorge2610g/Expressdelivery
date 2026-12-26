import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Google vuelve a Express Aliados, nunca a la web de pasajeros.
void main() {
  final page = File('web/aliados/entrar.html').readAsStringSync();
  final deploy = File('.github/workflows/deploy-web.yml').readAsStringSync();

  test('la página abre solo la app Express Aliados', () {
    expect(page, contains('scheme=com.expressdelivery.restaurante;'));
    expect(page, contains('package=com.expressdelivery.restaurante;'));
    expect(page, isNot(contains('com.express.usuario1')));
    expect(page, contains("encodeURIComponent('https://expressviajes.online/restaurantes/')"));
  });

  test('la web la publica en /aliados/entrar/', () {
    expect(deploy, contains('cp web/aliados/entrar.html build/web/aliados/entrar/index.html'));
  });
}
