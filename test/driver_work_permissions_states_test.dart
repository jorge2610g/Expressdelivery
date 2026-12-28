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

  test('solo se listan los servicios activos en la ciudad', () {
    final rows = driverVisibleServices([
      {'service_key': 'ride', 'status': 'approved', 'enabled': true},
      {'service_key': 'parcel', 'status': 'approved', 'enabled': false},
      {'service_key': 'market', 'status': 'not_requested', 'enabled': false},
      {'service_key': 'otro', 'enabled': true},
    ]);
    expect(rows.map((r) => r['service_key']), ['ride']);
    expect(driverVisibleServices([{'service_key': 'parcel'}]), hasLength(1));
  });

  test('respuesta antigua sin campo enabled se trata como habilitada', () {
    expect(driverServiceStateOf({'status': 'not_requested'}),
        DriverServiceState.notRequested);
  });

  test('apagado por el conductor no recibe; sin el campo, sí', () {
    expect(driverServiceReceives({'status': 'approved', 'on': false}), isFalse);
    expect(driverServiceReceives({'status': 'approved', 'on': true}), isTrue);
    expect(driverServiceReceives({'status': 'approved'}), isTrue);
    expect(driverServiceReceives({'status': 'pending', 'on': true}), isFalse);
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
    expect(page, isNot(contains('No disponible')));
  });
}
