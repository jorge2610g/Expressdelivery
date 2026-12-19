import 'dart:io';

import 'package:expressdelivery/driver_nav_target.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Map<String, dynamic> trip(String status) => {
        'id': 't1',
        'status': status,
        'ride_requests': {
          'pickup_latitude': -14.83,
          'pickup_longitude': -64.9,
          'destination_latitude': -14.84,
          'destination_longitude': -64.91,
        },
      };

  Map<String, dynamic> delivery(String status, {bool restaurant = true}) => {
        'id': 'd1',
        'status': status,
        if (restaurant) 'marketplace_order_id': 'm1',
        'pickup_latitude': -14.81,
        'pickup_longitude': -64.88,
        'dropoff_latitude': -14.85,
        'dropoff_longitude': -64.92,
      };

  group('viaje', () {
    test('va a recoger: navega al punto A', () {
      for (final s in ['driver_assigned', 'driver_arriving']) {
        final job = driverTripNavJob(trip(s))!;
        expect(job.target.latitude, -14.83);
        expect(job.key, 't1:-14.83000,-64.90000');
      }
    });

    test('en viaje: navega al punto B', () {
      final job = driverTripNavJob(trip('in_progress'))!;
      expect(job.target.latitude, -14.84);
    });

    test('esperando al pasajero o terminado: sin botón', () {
      expect(driverTripNavJob(trip('driver_waiting')), isNull);
      expect(driverTripNavJob(trip('completed')), isNull);
      expect(driverTripNavJob(null), isNull);
    });
  });

  group('pedido de restaurante', () {
    test('paso 1, hacia el local', () {
      final job = driverDeliveryNavJob(delivery('accepted'), restaurantStep: 1)!;
      expect(job.target.latitude, -14.81);
      expect(job.key, startsWith('delivery:d1:'));
    });

    test('paso 2, ya en el local: sin botón', () {
      expect(driverDeliveryNavJob(delivery('accepted'), restaurantStep: 2),
          isNull);
    });

    test('paso 3, del local al cliente', () {
      for (final s in ['picked_up', 'in_transit']) {
        final job = driverDeliveryNavJob(delivery(s), restaurantStep: 3)!;
        expect(job.target.latitude, -14.85);
      }
    });

    test('paso 4, con el cliente: sin botón', () {
      expect(driverDeliveryNavJob(delivery('in_transit'), restaurantStep: 4),
          isNull);
    });

    test('al cambiar de tramo cambia la clave y Navegar se cierra', () {
      final toLocal = driverDeliveryNavJob(delivery('accepted'), restaurantStep: 1)!;
      final toCustomer =
          driverDeliveryNavJob(delivery('in_transit'), restaurantStep: 3)!;
      expect(toLocal.key, isNot(toCustomer.key));
    });

    test('entregado o cancelado: sin botón', () {
      expect(driverDeliveryNavJob(delivery('delivered')), isNull);
      expect(driverDeliveryNavJob(delivery('cancelled')), isNull);
    });
  });

  test('envío normal: retiro y después entrega', () {
    final pickup = driverDeliveryNavJob(delivery('accepted', restaurant: false))!;
    final dropoff =
        driverDeliveryNavJob(delivery('picked_up', restaurant: false))!;
    expect(pickup.target.latitude, -14.81);
    expect(dropoff.target.latitude, -14.85);
  });

  test('sin coordenadas: sin botón', () {
    expect(
      driverDeliveryNavJob({'id': 'x', 'status': 'accepted'}),
      isNull,
    );
  });

  test('la pantalla del conductor usa el tramo del pedido para Navegar', () {
    final src = File('lib/video_style_home.dart').readAsStringSync();
    expect(src, contains('DriverNavJob? _driverNavJob(_DriverStateData? data)'));
    expect(src, contains('driverDeliveryNavJob('));
    expect(src, contains('final navJob = _driverNavJob(data);'));
    expect(src, contains('final navKey = _driverNavJob(data)?.key;'));
  });
}
