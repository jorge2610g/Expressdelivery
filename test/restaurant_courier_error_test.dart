import 'package:expressdelivery/restaurant_courier_live_map.dart';
import 'package:expressdelivery/restaurant_courier_page.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  countdownTests();
  trackingTests();
  localTimeTests();
  liveMapTests();
  liveCardTests();
  sortTests();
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

void trackingTests() {
  test('seguimiento: pasos según el estado del viaje', () {
    expect(courierTrackStep({'trip_status': null}), isNull);
    expect(courierTrackStep({'trip_status': 'cancelled'}), isNull);
    expect(courierTrackStep({'trip_status': 'accepted'}), 0);
    expect(courierTrackStep({'trip_status': 'driver_waiting'}), 1);
    expect(courierTrackStep({'trip_status': 'in_progress'}), 2);
    expect(courierTrackStep({'trip_status': 'completed'}), 3);
  });
  test('seguimiento: frases del aviso', () {
    expect(courierTrackMessage(1, 'Jorge Luis'), 'Jorge Luis ya llegó al local');
    expect(courierTrackMessage(2, 'Jorge Luis'), 'Jorge Luis ya está en camino');
    expect(courierTrackMessage(3, 'Jorge Luis'), 'Jorge Luis ya entregó el pedido');
    expect(courierDriverName({}), 'El repartidor');
  });
}

void localTimeTests() {
  test('hora: formato sin segundos ni desfase', () {
    expect(courierLocalTime('2026-12-17T04:28:22+00:00', utcOut: true), '2026-12-17 04:28');
    expect(courierLocalTime(null), '');
    expect(courierLocalTime('2026-12-17T04:28:22Z').length, 16);
  });
}

void liveMapTests() {
  test('mapa en vivo: botón solo con el viaje en curso', () {
    expect(courierShowsLiveMap({'ride_request_id': 'x', 'trip_status': 'accepted'}), isTrue);
    expect(courierShowsLiveMap({'ride_request_id': 'x', 'trip_status': 'in_progress'}), isTrue);
    expect(courierShowsLiveMap({'ride_request_id': 'x', 'trip_status': 'completed'}), isFalse);
    expect(courierShowsLiveMap({'ride_request_id': 'x', 'trip_status': 'cancelled'}), isFalse);
    expect(courierShowsLiveMap({'ride_request_id': 'x', 'trip_status': null}), isFalse);
  });
  test('mapa en vivo: tiempo estimado', () {
    expect(courierEtaMinutes(100), 1);
    expect(courierEtaMinutes(1000, routeSeconds: 300), 5);
    expect(courierEtaText(5), 'Llega en 5 min');
  });
}

void liveCardTests() {
  test('mapa en vivo: ficha del repartidor', () {
    expect(courierVehicleLabel('motorcycle'), 'Moto');
    expect(courierVehicleLabel('car'), 'Auto');
    expect(courierVehicleLabel(null), 'Vehículo');
    expect(courierFirstName('Carlos Pérez Díaz'), 'Carlos');
    expect(courierFirstName('  '), 'Repartidor');
    expect(courierQuickReplies.length, 3);
  });
}

void sortTests() {
  test('courierSortedNewestFirst ordena por fecha, sin fecha al final', () {
    final rows = [
      {'id': 'a', 'created_at': '2026-12-17T04:00:00Z'},
      {'id': 'x'},
      {'id': 'c', 'created_at': '2026-12-17T06:00:00Z'},
      {'id': 'b', 'created_at': '2026-12-17T05:00:00Z'},
    ];
    expect(courierSortedNewestFirst(rows).map((r) => r['id']).toList(),
        ['c', 'b', 'a', 'x']);
  });
}
