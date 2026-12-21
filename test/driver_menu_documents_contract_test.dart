import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('el menú «Vehículo y documentos» abre la pantalla nueva, no el registro', () {
    // El menú real de la cuenta vive en express_account_pages.dart; la página de
    // perfil antigua de connected_experience.dart se borró porque nada la abría.
    final src = File('lib/express_account_pages.dart').readAsStringSync();
    final start = src.indexOf("title: 'Vehículo y documentos'");
    expect(start, greaterThan(0));
    final block = src.substring(start, start + 700);
    expect(block, contains('DriverVehicleDocumentsPage('));
    expect(block, isNot(contains('editExisting: true')));
  });
}
