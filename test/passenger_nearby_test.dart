import 'package:expressdelivery/passenger_nearby.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

Map<String, dynamic> row(double lat, double lng, [String type = 'motorcycle']) =>
    {'latitude': lat, 'longitude': lng, 'vehicle_type': type, 'heading_degrees': 90};

void main() {
  test('nombra los vehículos según los servicios activos', () {
    expect(nearbyVehiclesFor([{'vehicle_type': 'motorcycle'}]), NearbyVehicles.motos);
    expect(nearbyVehiclesFor([{'vehicle_type': 'car'}]), NearbyVehicles.autos);
    expect(
      nearbyVehiclesFor([
        {'vehicle_type': 'motorcycle'},
        {'vehicle_type': 'car'},
      ]),
      NearbyVehicles.mixed,
    );
    expect(
      nearbyVehiclesFor([
        {'vehicle_type': 'motorcycle'},
        {'vehicle_type': 'car', 'coming_soon': true},
      ]),
      NearbyVehicles.motos,
    );
  });

  test('textos de la píldora', () {
    String live(NearbyVehicles k, int n, int m) =>
        nearbyPillText(NearbyStatus.live, k, n, m);
    expect(live(NearbyVehicles.motos, 6, 3), '6 motos cerca · la más cercana a 3 min');
    expect(live(NearbyVehicles.motos, 1, 3), '1 moto cerca · a 3 min');
    expect(live(NearbyVehicles.autos, 2, 1), '2 autos cerca · el más cercano a 1 min');
    expect(live(NearbyVehicles.mixed, 2, 1), '2 conductores cerca · el más cercano a 1 min');
    expect(nearbyPillText(NearbyStatus.empty, NearbyVehicles.motos, 0, 1),
        'Ahora no hay conductores cerca');
    expect(nearbyFallbackMinutes(10), 1);
    expect(nearbyFallbackMinutes(1100), 3);
  });

  test('empareja por cercanía y conserva la posición mostrada', () {
    var id = 0;
    final first = matchNearbyVehicles(const [], [row(0, 0), row(0, .01)], nextId: () => ++id);
    final next = matchNearbyVehicles(first, [row(0, .0101), row(0, .0002)], nextId: () => ++id);
    expect(next.map((v) => v.id), [2, 1]);
    expect(next.last.shown, const LatLng(0, 0));
    // Lejos o de otro tipo: es otro vehículo.
    final other = matchNearbyVehicles(first, [row(0, .5), row(0, 0, 'car')], nextId: () => ++id);
    expect(other.map((v) => v.id), [3, 4]);
  });

  testWidgets('consulta solo a la vista, se desliza y usa la ruta', (t) async {
    var asked = <LatLng>[];
    var rows = [row(0, .001), row(0, .05, 'car')];
    var fail = false;
    final c = NearbyDriversController(
      fetch: (at) async {
        asked.add(at);
        if (fail) throw Exception('sin red');
        return rows;
      },
      routeMinutes: (_, __) async => 4,
    );
    addTearDown(c.dispose);
    c.updatePosition(const LatLng(0, 0));
    await t.pump(const Duration(seconds: 6));
    expect(asked, isEmpty, reason: 'nadie mira el mapa');

    c.attach();
    await t.pump();
    await t.pump();
    expect(c.pill, '1 moto cerca · a 4 min');

    rows = [row(0, .002)];
    await t.pump(const Duration(seconds: 5));
    await t.pump(const Duration(milliseconds: 2500));
    final mid = c.vehicles.single.shown.longitude;
    expect(mid, greaterThan(.001));
    expect(mid, lessThan(.002));

    // Caminar 30 m o más vuelve a buscar desde donde está ahora.
    final before = asked.length;
    c.updatePosition(const LatLng(0, .0004));
    await t.pump();
    expect(asked.length, before + 1);
    expect(asked.last, const LatLng(0, .0004));

    fail = true;
    await t.pump(const Duration(seconds: 5));
    expect(c.status, NearbyStatus.live, reason: 'gracia de 25 s');

    c.detach();
    final stopped = asked.length;
    await t.pump(const Duration(seconds: 20));
    expect(asked.length, stopped);
  });

  testWidgets('sin ubicación lo dice', (t) async {
    final c = NearbyDriversController(fetch: (_) async => const []);
    addTearDown(c.dispose);
    c.updatePosition(null, denied: true);
    expect(c.pill, 'Activa tu ubicación para ver quién está cerca');
    await t.pumpWidget(const SizedBox());
  });
}
