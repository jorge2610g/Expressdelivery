import 'package:expressdelivery/driver_navigation_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

Map<String, dynamic> _route() => {
      'distance': 400.0,
      'duration': 80.0,
      'geometry': {
        'coordinates': [
          [-64.0, -14.0],
          [-64.0, -13.998],
          [-63.998, -13.998],
        ],
      },
      'legs': [
        {
          'steps': [
            {
              'name': 'Fresia',
              'distance': 220.0,
              'maneuver': {'type': 'depart', 'instruction': 'Sal'},
              'geometry': {
                'coordinates': [
                  [-64.0, -14.0],
                  [-64.0, -13.998],
                ],
              },
              'voiceInstructions': [
                {'distanceAlongGeometry': 200.0, 'announcement': 'Sigue recto'},
                {'distanceAlongGeometry': 50.0, 'announcement': 'Gira a la derecha'},
              ],
            },
            {
              'name': 'Gorriti',
              'distance': 180.0,
              'maneuver': {'type': 'turn', 'modifier': 'right', 'instruction': 'Gira'},
              'geometry': {
                'coordinates': [
                  [-64.0, -13.998],
                  [-63.998, -13.998],
                ],
              },
            },
            {
              'name': '',
              'distance': 0.0,
              'maneuver': {'type': 'arrive', 'instruction': 'Llegaste'},
              'geometry': {
                'coordinates': [
                  [-63.998, -13.998],
                  [-63.998, -13.998],
                ],
              },
            },
          ],
        },
      ],
    };

void main() {
  test('lee pasos, calles y avisos de voz de Mapbox', () {
    final route = NavRoute.fromMapbox(_route())!;
    expect(route.steps.length, 3);
    expect(route.steps[1].maneuverModifier, 'right');
    expect(route.steps.first.voice.first.atMeters, 200);
    expect(NavRoute.fromMapbox({'geometry': {}, 'legs': []}), isNull);
  });

  test('la franja muestra la siguiente maniobra y la distancia al giro', () {
    final route = NavRoute.fromMapbox(_route())!;
    final p = navProgress(route, const LatLng(-14.0, -64.0))!;
    expect(p.stepIndex, 0);
    expect(p.offRouteMeters, lessThan(5));
    expect(p.metersToManeuver, closeTo(222, 15));
    expect(navBannerTitle(route, 0), 'Gorriti');
    final m = navBannerManeuver(route, 0);
    expect(m.type, 'turn');
    expect(m.modifier, 'right');
  });

  test('detecta que se salió de la ruta', () {
    final route = NavRoute.fromMapbox(_route())!;
    final p = navProgress(route, const LatLng(-14.0, -63.995))!;
    expect(p.offRouteMeters, greaterThan(40));
  });

  test('llegada cerca del final', () {
    final route = NavRoute.fromMapbox(_route())!;
    final p = navProgress(route, const LatLng(-13.998, -63.99802), fromStep: 1)!;
    expect(p.arrived, isTrue);
  });

  test('cada aviso de voz se dice una sola vez', () {
    final route = NavRoute.fromMapbox(_route())!;
    final spoken = <String>{};
    final far = navProgress(route, const LatLng(-13.9993, -64.0))!;
    expect(nextVoice(route, far, spoken), 'Sigue recto');
    expect(nextVoice(route, far, spoken), isNull);
    final near = navProgress(route, const LatLng(-13.9984, -64.0))!;
    expect(nextVoice(route, near, spoken), 'Gira a la derecha');
    expect(nextVoice(route, near, spoken), isNull);
  });

  test('formatea distancias', () {
    expect(navFormatDistance(48), '50 m');
    expect(navFormatDistance(1234), '1,2 km');
  });

  group('routeAhead', () {
    final pts = [
      LatLng(-14.0, -64.0),
      LatLng(-14.002, -64.0),
      LatLng(-14.004, -64.0),
      LatLng(-14.006, -64.0),
    ];

    test('quita la franja ya recorrida y empieza en el conductor', () {
      final r = routeAhead(pts, LatLng(-14.003, -64.0));
      expect(r.index, 1);
      expect(r.points.length, 3);
      expect(r.points.first.latitude, closeTo(-14.003, 1e-6));
      expect(r.points.last, pts.last);
    });

    test('no vuelve a un tramo anterior', () {
      final r = routeAhead(pts, LatLng(-14.005, -64.0), fromIndex: 2);
      expect(r.index, 2);
      expect(r.points.length, 2);
      expect(r.points.first.latitude, closeTo(-14.005, 1e-6));
    });

    test('si está lejos de la ruta devuelve la ruta completa', () {
      final r = routeAhead(pts, LatLng(-14.003, -63.99));
      expect(r.points, pts);
    });
  });
}
