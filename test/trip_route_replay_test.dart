import 'package:flutter_test/flutter_test.dart';
import 'package:expressdelivery/express_account_pages.dart';
import 'package:expressdelivery/video_style_home.dart';

void main() {
  final route = <String, dynamic>{
    'pickup_latitude': -20.2,
    'pickup_longitude': -70.1,
    'pickup_address': 'Origen',
    'destination_latitude': -20.3,
    'destination_longitude': -70.2,
    'destination_address': 'Destino',
    'proposed_fare': 1421,
  };

  test('repetir viaje conserva origen y destino', () {
    final r = tripRouteForReplay(route, reverse: false);
    expect(r['pickup_address'], 'Origen');
    expect(r['destination_address'], 'Destino');
    expect(r['pickup_latitude'], -20.2);
    expect(r['destination_longitude'], -70.2);
  });

  test('ruta de regreso invierte origen y destino sin mutar el original', () {
    final r = tripRouteForReplay(route, reverse: true);
    expect(r['pickup_address'], 'Destino');
    expect(r['destination_address'], 'Origen');
    expect(r['pickup_latitude'], -20.3);
    expect(r['pickup_longitude'], -70.2);
    expect(r['destination_latitude'], -20.2);
    expect(r['destination_longitude'], -70.1);
    expect(route['pickup_address'], 'Origen');
  });

  test('volver atrás descarta el origen precargado de Repetir viaje', () {
    final replay = Object();
    expect(
      shouldKeepPickupOnBack(
          pickupFromGps: false, pickup: replay, replayPickup: replay),
      isFalse,
    );
  });

  test('volver atrás conserva un origen elegido a mano', () {
    final manual = Object();
    expect(
      shouldKeepPickupOnBack(
          pickupFromGps: false, pickup: manual, replayPickup: Object()),
      isTrue,
    );
    expect(
      shouldKeepPickupOnBack(
          pickupFromGps: false, pickup: manual, replayPickup: null),
      isTrue,
    );
    expect(
      shouldKeepPickupOnBack(
          pickupFromGps: true, pickup: manual, replayPickup: null),
      isFalse,
    );
  });
}
