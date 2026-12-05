import 'package:expressdelivery/driver_navigation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

Map<String, dynamic> _route({double shift = 0}) => {
      'distance': 400.0,
      'duration': 80.0,
      'geometry': {
        'coordinates': [
          [-64.0 + shift, -14.0],
          [-64.0 + shift, -13.998],
          [-63.998 + shift, -13.998],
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
                  [-64.0 + shift, -14.0],
                  [-64.0 + shift, -13.998],
                ],
              },
              'voiceInstructions': [
                {'distanceAlongGeometry': 200.0, 'announcement': 'Sigue recto'},
              ],
            },
            {
              'name': 'Gorriti',
              'distance': 180.0,
              'maneuver': {'type': 'turn', 'modifier': 'right', 'instruction': 'Gira'},
              'geometry': {
                'coordinates': [
                  [-64.0 + shift, -13.998],
                  [-63.998 + shift, -13.998],
                ],
              },
            },
            {
              'name': '',
              'distance': 0.0,
              'maneuver': {'type': 'arrive', 'instruction': 'Llegaste'},
              'geometry': {
                'coordinates': [
                  [-63.998 + shift, -13.998],
                  [-63.998 + shift, -13.998],
                ],
              },
            },
          ],
        },
      ],
    };

const _from = LatLng(-14.0, -64.0);
const _to = LatLng(-13.998, -63.998);

void main() {
  bannerTests();
  test('sin ruta de Mapbox no se activa', () async {
    final c = DriverNavController(
      fetch: (_, __) async => null,
      speak: (_) async {},
      stopSpeaking: () async {},
      keepAwake: false,
    );
    expect(await c.start(_from, _to), isFalse);
    expect(c.active, isFalse);
  });

  test('con ruta se activa, guarda la ruta gris y calcula el avance', () async {
    final c = DriverNavController(
      fetch: (_, __) async => [_route(), _route(shift: .0004)],
      speak: (_) async {},
      stopSpeaking: () async {},
      keepAwake: false,
    );
    expect(await c.start(_from, _to, key: 't1:a'), isTrue);
    expect(c.active, isTrue);
    expect(c.targetKey, 't1:a');
    expect(c.altRoute.length, 3);
    expect(c.progress, isNotNull);
    expect(c.summary, contains('min'));
    c.stop();
    expect(c.active, isFalse);
    expect(c.route, isNull);
  });

  test('la voz se dice una vez y el silencio la apaga', () async {
    final said = <String>[];
    final c = DriverNavController(
      fetch: (_, __) async => [_route()],
      speak: (t) async => said.add(t),
      stopSpeaking: () async {},
      keepAwake: false,
    );
    await c.start(const LatLng(-13.9993, -64.0), _to);
    expect(said, ['Sigue recto']);
    c.onPosition(const LatLng(-13.9992, -64.0));
    expect(said.length, 1);
    c.stop();
  });

  test('vista de toda la ruta vuelve sola a los 15 s', () async {
    var t = DateTime(2026, 12, 5, 12);
    final c = DriverNavController(
      fetch: (_, __) async => [_route()],
      speak: (_) async {},
      stopSpeaking: () async {},
      now: () => t,
      keepAwake: false,
    );
    await c.start(_from, _to);
    c.setOverview(true);
    expect(c.overview, isTrue);
    t = t.add(const Duration(seconds: 5));
    c.onPosition(_from);
    expect(c.overview, isTrue);
    t = t.add(const Duration(seconds: 11));
    c.onPosition(_from);
    expect(c.overview, isFalse);
    c.stop();
  });

  test('vista de toda la ruta vuelve con un giro a menos de 100 m', () async {
    var t = DateTime(2026, 12, 5, 12);
    final c = DriverNavController(
      fetch: (_, __) async => [_route()],
      speak: (_) async {},
      stopSpeaking: () async {},
      now: () => t,
      keepAwake: false,
    );
    await c.start(_from, _to);
    c.setOverview(true);
    t = t.add(const Duration(seconds: 5));
    c.onPosition(const LatLng(-13.9989, -64.0)); // ~120 m del giro
    expect(c.overview, isTrue);
    c.onPosition(const LatLng(-13.9984, -64.0)); // ~180 m... ya cerca del giro
    expect(c.progress!.metersToManeuver, lessThan(100));
    expect(c.overview, isFalse);
    c.stop();
  });

  test('recalcula si se sale de la ruta varias veces', () async {
    var calls = 0;
    var t = DateTime(2026, 12, 5, 12);
    final c = DriverNavController(
      fetch: (_, __) async {
        calls++;
        return [_route()];
      },
      speak: (_) async {},
      stopSpeaking: () async {},
      now: () => t,
      keepAwake: false,
    );
    await c.start(_from, _to);
    t = t.add(const Duration(seconds: 20));
    const off = LatLng(-14.0, -63.995);
    c.onPosition(off);
    c.onPosition(off);
    c.onPosition(off);
    await Future<void>.delayed(Duration.zero);
    expect(calls, 2);
    c.stop();
  });
}

void bannerTests() {
  testWidgets('la franja muestra la calle y los metros al giro', (tester) async {
    final c = DriverNavController(
      fetch: (_, __) async => [_route()],
      speak: (_) async {},
      stopSpeaking: () async {},
      keepAwake: false,
    );
    await c.start(_from, _to);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: DriverNavOverlay(controller: c)),
    ));
    expect(find.text('Gorriti'), findsOneWidget);
    expect(find.textContaining(' m'), findsOneWidget);
    c.stop();
    await tester.pump();
    expect(find.text('Gorriti'), findsNothing);
  });

  testWidgets('el botón Navegar flotante responde al toque', (tester) async {
    var taps = 0;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: DriverNavFloatingButton(onTap: () => taps++)),
    ));
    await tester.tap(find.text('Navegar'));
    expect(taps, 1);
  });
}
