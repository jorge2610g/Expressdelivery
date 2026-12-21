import 'package:expressdelivery/street_corners.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

void main() {
  const origin = LatLng(-14.8333, -64.9);
  const distance = Distance();

  test('se pega a la esquina más cercana dentro de 70 m', () {
    final corner = distance.offset(origin, 40, 90);
    final far = distance.offset(origin, 150, 0);
    final snapped = snapPickupLatLng(
      point: origin,
      anchor: origin,
      corners: [far, corner],
    );
    expect(snapped, corner);
  });

  test('sin esquinas a 70 m el punto queda donde está', () {
    final far = distance.offset(origin, 120, 90);
    expect(
      snapPickupLatLng(point: origin, anchor: origin, corners: [far]),
      origin,
    );
    expect(snapPickupLatLng(point: origin, anchor: origin, corners: const []),
        origin);
  });

  test('nunca queda a más de 200 m del ancla', () {
    final wandered = distance.offset(origin, 500, 45);
    final snapped = snapPickupLatLng(
      point: wandered,
      anchor: origin,
      corners: const [],
    );
    expect(distance(origin, snapped), lessThanOrEqualTo(kPickupLimitMeters));
  });

  test('automático: pega a la esquina cuando hay datos de calles', () async {
    final corner = distance.offset(origin, 30, 180);
    final snapped = await snapPickupAutomatically(
      origin,
      loadCorners: (_) async => [corner],
    );
    expect(snapped, corner);
  });

  test('automático: sin red o con error usa el punto actual', () async {
    expect(
      await snapPickupAutomatically(origin,
          loadCorners: (_) async => throw Exception('sin red')),
      origin,
    );
    expect(
      await snapPickupAutomatically(
        origin,
        loadCorners: (_) => Future.delayed(
            const Duration(seconds: 1), () => [distance.offset(origin, 10, 0)]),
        timeout: const Duration(milliseconds: 10),
      ),
      origin,
    );
  });
}
