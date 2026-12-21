import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  late String page;
  late String hub;

  setUpAll(() {
    page = File('lib/socure_verification_page.dart').readAsStringSync();
    hub = File('lib/express_account_pages.dart').readAsStringSync();
  });

  test('la página inicia Socure, abre el navegador y lee el estado propio', () {
    expect(page, contains("'socure-docv-start'"));
    expect(page, contains('LaunchMode.externalApplication'));
    expect(page, contains("'socure_docv_checks'"));
    expect(page, contains('AppLifecycleState.resumed'));
    expect(page, contains('Empezar verificación'));
    expect(page, contains('Verificar de nuevo'));
    expect(page, contains('Ya terminé, revisar resultado'));
  });

  test('la página deja elegir el país del carnet y lo envía', () {
    expect(page, contains("'document_country': _country"));
    expect(page, contains('País de tu carnet'));
    expect(page, contains('Bolivia'));
    expect(page, contains("_country = 'BO'"));
    expect(page, contains('Elige un país válido.'));
  });

  test('muestra los textos de cada estado y de error', () {
    for (final t in [
      'Identidad verificada',
      'Verificación en curso.',
      'No pudimos verificar tu identidad.',
      'Tu verificación quedó en revisión.',
      'Hubo un problema. Intenta otra vez.',
      'no guardamos las fotos en Express',
      'La verificación no está disponible para tu cuenta.',
      'Hiciste muchos intentos hoy. Prueba mañana.',
    ]) {
      expect(page, contains(t));
    }
  });

  test('la entrada del hub depende del interruptor socure_docv_enabled', () {
    expect(hub, contains("settings['socure_docv_enabled'] == true"));
    expect(hub, contains('if (_socureEnabled)'));
    expect(hub, contains("title: 'Verificar identidad'"));
    expect(hub, contains('SocureVerificationPage()'));
  });
}
