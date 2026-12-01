import 'package:expressdelivery/friendly_app_error.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('mensaje claro del servidor se conserva sin envoltorio técnico', () {
    final text = friendlyActionError(
      'No se pudo inscribir',
      'PostgrestException(message: Este reto es exclusivo y no se puede combinar con otros retos, code: P0001, details: Bad Request, hint: null)',
    );
    expect(text,
        'No se pudo inscribir: Este reto es exclusivo y no se puede combinar con otros retos.');
  });

  test('StateError en español se muestra sin "Bad state"', () {
    final text = friendlyAppError(StateError('No puedes ponerte en línea mientras tienes un servicio activo'));
    expect(text, contains('No puedes ponerte en línea'));
    expect(text, isNot(contains('Bad state')));
  });

  test('errores de red dicen que revises la conexión', () {
    expect(friendlyActionError('No se pudo enviar', 'SocketException: Failed host lookup'),
        contains('conexión'));
    expect(friendlyAppError('ClientException: Connection closed'), contains('conexión'));
  });

  test('errores técnicos no se muestran', () {
    for (final e in [
      "type 'Null' is not a subtype of type 'String'",
      'PostgrestException(message: permission denied for table users, code: 42501, details: , hint: null)',
      'FormatException: Unexpected character',
      'Exception: 500',
      'Instance of _Future',
    ]) {
      final text = friendlyActionError('No se pudo guardar', e);
      expect(text, startsWith('No se pudo guardar.'));
      expect(text, isNot(contains('Postgrest')));
      expect(text, isNot(contains('permission')));
      expect(text, isNot(contains('type')));
    }
  });

  test('mensajes cortos del servidor se conservan', () {
    expect(friendlyAppError('PostgrestException(message: PIN incorrecto, code: P0001, details: Bad Request, hint: null)'),
        'PIN incorrecto.');
    expect(friendlyActionError('No se pudo enviar la oferta', 'Oferta vencida o no disponible'),
        'No se pudo enviar la oferta: Oferta vencida o no disponible.');
  });

  test('null da texto genérico', () {
    expect(friendlyAppError(null), contains('Ocurrió un problema'));
  });
}
