import 'package:expressdelivery/challenge_join_message.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('friendlyChallengeJoinError', () {
    test('reto exclusivo muestra frase clara sin error técnico', () {
      final text = friendlyChallengeJoinError(
        'PostgrestException(message: Este reto es exclusivo y no se puede '
        'combinar con otros retos, code: P0001, details: Bad Request, hint: null)',
      );
      expect(text, contains('Ya estás inscrito en otro reto'));
      expect(text, isNot(contains('Postgrest')));
      expect(text, isNot(contains('P0001')));
    });

    test('error desconocido no expone detalles', () {
      final text = friendlyChallengeJoinError(Exception('socket closed 500'));
      expect(text, contains('No se pudo inscribir'));
      expect(text, isNot(contains('socket')));
    });
  });

  group('challengeBlockedBy', () {
    Map<String, dynamic> reto(String id, String name,
            {bool exclusive = false, bool enrolled = false, List<String> compat = const []}) =>
        {
          'id': id,
          'name': name,
          'config': {'exclusive': exclusive, 'compatible_programs': compat},
          'challenge': {'enrolled': enrolled},
        };

    test('exclusivo bloquea cuando ya hay otro inscrito', () {
      final a = reto('a', 'Reto 75', exclusive: true, enrolled: true);
      final b = reto('b', 'Reto 50', exclusive: true);
      expect(challengeBlockedBy(b, [a, b]), 'Reto 75');
    });

    test('sin inscripción previa no bloquea', () {
      final a = reto('a', 'Reto 25', exclusive: true);
      final b = reto('b', 'Reto 50', exclusive: true);
      expect(challengeBlockedBy(b, [a, b]), isNull);
    });

    test('no exclusivos y compatibles no bloquean', () {
      final a = reto('a', 'Reto 25', enrolled: true);
      final b = reto('b', 'Reto 50', compat: ['a']);
      expect(challengeBlockedBy(b, [a, b]), isNull);
    });

    test('no exclusivos y no compatibles bloquean', () {
      final a = reto('a', 'Reto 25', enrolled: true);
      final b = reto('b', 'Reto 50');
      expect(challengeBlockedBy(b, [a, b]), 'Reto 25');
    });
  });
}
