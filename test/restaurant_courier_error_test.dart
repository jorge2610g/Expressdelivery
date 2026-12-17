import 'package:expressdelivery/restaurant_courier_page.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  countdownTests();
  test('Envíos apagado se explica en lenguaje del local', () {
    expect(
      restaurantCourierError(
        'PostgrestException(message: Envíos no habilitado en esta zona y entorno, code: P0001, details: Bad Request, hint: null)',
      ),
      'Envíos no está disponible en tu zona.',
    );
  });

  test('frase clara del servidor se muestra', () {
    expect(
      restaurantCourierError(
        'PostgrestException(message: Ya tienes 10 solicitudes en curso. Espera a que se completen., code: P0001, details: Bad Request, hint: null)',
      ),
      contains('Ya tienes 10 solicitudes en curso'),
    );
  });

  test('error técnico o de permisos usa el texto genérico', () {
    final text = restaurantCourierError(
      'PostgrestException(message: permission denied for function x, code: 42501, details: , hint: null)',
    );
    expect(text, startsWith('No se pudo completar la acción.'));
    expect(text, isNot(contains('permission')));
  });

  test('mensaje demasiado largo usa el texto genérico', () {
    final long = 'Motivo ' * 60;
    expect(
      restaurantCourierError('PostgrestException(message: $long, code: P0001, details: , hint: null)'),
      startsWith('No se pudo completar la acción.'),
    );
  });

  test('excepción que no es de Postgrest usa el texto genérico', () {
    expect(restaurantCourierError(StateError('null check')),
        startsWith('No se pudo completar la acción.'));
  });
}

void countdownTests() {
  test('cuenta regresiva en m:ss y nunca negativa', () {
    expect(courierCountdownText(const Duration(minutes: 3, seconds: 12)), '3:12');
    expect(courierCountdownText(const Duration(seconds: 5)), '0:05');
    expect(courierCountdownText(const Duration(seconds: -4)), '0:00');
  });
}
