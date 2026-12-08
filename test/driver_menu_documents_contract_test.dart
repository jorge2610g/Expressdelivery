import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('el menú «Vehículo y documentos» abre la pantalla nueva, no el registro', () {
    final src = File('lib/connected_experience.dart').readAsStringSync();
    final start = src.indexOf("title: const Text('Vehículo y documentos')");
    expect(start, greaterThan(0));
    final block = src.substring(start, start + 700);
    expect(block, contains('DriverVehicleDocumentsPage('));
    expect(block, isNot(contains('editExisting: true')));
  });
}
