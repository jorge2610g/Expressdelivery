import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:expressdelivery/street_corners.dart';

void main() {
  test('detecta cruces: nodos compartidos por dos calles', () {
    final corners = StreetCorners.parseCorners({
      'elements': [
        {'type': 'way', 'id': 1, 'nodes': [10, 11, 12]},
        {'type': 'way', 'id': 2, 'nodes': [20, 11, 21]},
        {'type': 'node', 'id': 10, 'lat': -20.0, 'lon': -70.0},
        {'type': 'node', 'id': 11, 'lat': -20.001, 'lon': -70.0},
        {'type': 'node', 'id': 12, 'lat': -20.002, 'lon': -70.0},
        {'type': 'node', 'id': 20, 'lat': -20.001, 'lon': -70.001},
        {'type': 'node', 'id': 21, 'lat': -20.001, 'lon': -69.999},
      ],
    });
    expect(corners, [const LatLng(-20.001, -70.0)]);
  });

  test('la esquina más cercana respeta el máximo', () {
    const corners = [LatLng(-20.001, -70.0), LatLng(-20.01, -70.0)];
    expect(StreetCorners.nearest(const LatLng(-20.0012, -70.0), corners),
        corners.first);
    expect(StreetCorners.nearest(const LatLng(-20.005, -70.0), corners), isNull);
  });
}
