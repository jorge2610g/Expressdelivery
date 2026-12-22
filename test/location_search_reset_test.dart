import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Al elegir una sugerencia se cierra la hoja (o pasa al otro campo con la
/// búsqueda en blanco): la siguiente búsqueda no se mezcla con la anterior.
void main() {
  test('elegir una sugerencia limpia la búsqueda', () {
    final picker = File('lib/location_picker.dart').readAsStringSync();
    final start = picker.indexOf('void _finishOrContinue() {');
    expect(start, greaterThan(0));
    final body = picker.substring(start, picker.indexOf('void _close(', start));
    expect(body, contains('_resetResults();'));
    expect(body, contains('_fillTexts();'));
  });
}
