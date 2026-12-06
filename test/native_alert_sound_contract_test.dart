import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Contrato: en Android la alerta con la app abierta reproduce el audio propio
/// y no depende de SystemSound.click (mudo si «sonidos al tocar» está apagado).
void main() {
  late String native;
  late String pubspec;

  setUpAll(() {
    native = File('lib/push_notifications_native.dart').readAsStringSync();
    pubspec = File('pubspec.yaml').readAsStringSync();
  });

  test('los sonidos existen y están declarados como assets', () {
    expect(File('assets/sounds/express_oferta.wav').existsSync(), isTrue);
    expect(File('assets/sounds/express_aviso.wav').existsSync(), isTrue);
    expect(pubspec, contains('- assets/sounds/'));
  });

  test('la alerta usa el audio propio, en bucle solo la oferta larga', () {
    expect(native, contains("'assets/sounds/express_oferta.wav'"));
    expect(native, contains("'assets/sounds/express_aviso.wav'"));
    expect(native, contains('setLooping(!shortNotice)'));
    expect(native, contains('seconds <= 3'));
  });

  test('stop libera el reproductor e invalida arranques pendientes', () {
    final stop = native.substring(native.indexOf('void stopExpressAlertSound()'));
    expect(stop, contains('_alertGeneration++'));
    expect(stop, contains('dispose()'));
  });
}
