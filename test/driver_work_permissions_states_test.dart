import 'dart:io';

import 'package:expressdelivery/driver_work_permissions_page.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Taxi aprobado y servicios habilitados mantienen su estado', () {
    expect(driverServiceStateOf({'status': 'approved', 'enabled': true}),
        DriverServiceState.approved);
    expect(driverServiceStateOf({'status': 'pending', 'enabled': true}),
        DriverServiceState.pending);
    expect(driverServiceStateOf({'status': 'rejected', 'enabled': true}),
        DriverServiceState.rejected);
    expect(driverServiceStateOf({'status': 'not_requested', 'enabled': true}),
        DriverServiceState.notRequested);
  });

  test('un servicio no habilitado sin solicitud previa es No disponible', () {
    expect(driverServiceStateOf({'status': 'not_requested', 'enabled': false}),
        DriverServiceState.unavailable);
    expect(driverServiceStateOf({'status': 'rejected', 'enabled': false}),
        DriverServiceState.unavailable);
  });

  test('permisos ya aprobados o pendientes no se ocultan', () {
    expect(driverServiceStateOf({'status': 'approved', 'enabled': false}),
        DriverServiceState.approved);
    expect(driverServiceStateOf({'status': 'pending', 'enabled': false}),
        DriverServiceState.pending);
  });

  test('respuesta antigua sin campo enabled se trata como habilitada', () {
    expect(driverServiceStateOf({'status': 'not_requested'}),
        DriverServiceState.notRequested);
  });

  test('fecha corta en español', () {
    expect(driverServiceDate('2026-12-06T15:00:00Z'), contains('dic 2026'));
    expect(driverServiceDate(null), '');
  });

  test('la pantalla no explica el sistema ni pide vehículo o documentos', () {
    final page = File('lib/driver_work_permissions_page.dart').readAsStringSync();
    expect(page, isNot(contains('Avísame')));
    expect(page, isNot(contains('Vehículo')));
    expect(page, contains('Volver a solicitar'));
    expect(page, contains('No disponible en'));
  });
}
