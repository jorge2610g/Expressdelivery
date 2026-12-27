import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:expressdelivery/location_picker.dart';
import 'package:expressdelivery/street_corners.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vector_tile/raw/raw_vector_tile.dart' as raw;

StreetLine _line(String name, List<(double, double)> points) =>
    StreetLine(name, [for (final (x, y) in points) math.Point(x, y)]);

int _zigzag(int n) => n < 0 ? -n * 2 - 1 : n * 2;

/// Tesela con la capa «road»: (clase, nombre, puntos en unidades de tesela).
Uint8List _tile(List<(String, String, List<(int, int)>)> roads) {
  final layer = raw.VectorTile_Layer(
      name: 'road', extent: 4096, version: 2, keys: ['class', 'name']);
  for (final (kind, name, points) in roads) {
    final base = layer.values.length;
    layer.values.add(raw.VectorTile_Value(stringValue: kind));
    layer.values.add(raw.VectorTile_Value(stringValue: name));
    final geometry = <int>[1 | (1 << 3)];
    var x = 0;
    var y = 0;
    for (var i = 0; i < points.length; i++) {
      if (i == 1) geometry.add(2 | ((points.length - 1) << 3));
      geometry
        ..add(_zigzag(points[i].$1 - x))
        ..add(_zigzag(points[i].$2 - y));
      (x, y) = points[i];
    }
    layer.features.add(raw.VectorTile_Feature(
      tags: [0, base, 1, base + 1],
      type: raw.VectorTile_GeomType.LINESTRING,
      geometry: geometry,
    ));
  }
  return raw.VectorTile(layers: [layer]).writeToBuffer();
}

void main() {
  const center = LatLng(-20.2307, -70.1357);

  test('una cuadra tiene 8 puntos con su dirección', () {
    // Manzana de 100 m: dos calles en cada sentido.
    final points = StreetCorners.pointsFrom([
      _line('Prat', [(-90, 0), (200, 0)]),
      _line('Bolívar', [(-90, 100), (200, 100)]),
      _line('Thompson', [(0, -90), (0, 200)]),
      _line('Tarapacá', [(100, -90), (100, 200)]),
    ], center);
    expect(points.where((p) => p.corner).length, 4);
    expect(points.where((p) => !p.corner).length, 4);
    expect(points.map((p) => p.address),
        containsAll(['Prat con Thompson', 'Prat, entre Thompson y Tarapacá']));
    expect(points.first.kind, 'Esquina');
    // Ninguno queda a más de 200 m.
    for (final p in points) {
      expect(const Distance()(center, p.point), lessThanOrEqualTo(201));
    }
  });

  test('una calle que termina en otra también es esquina', () {
    final points = StreetCorners.pointsFrom([
      _line('Prat', [(-90, 0), (90, 0)]),
      _line('Serrano', [(0, 1), (0, 80)]),
    ], center);
    expect(points.single.address, 'Prat con Serrano');
  });

  test('avenida de dos calzadas: una sola esquina y un solo medio', () {
    final points = StreetCorners.pointsFrom([
      _line('Balmaceda', [(-90, 0), (190, 0)]),
      _line('Balmaceda', [(-90, 12), (190, 12)]),
      _line('Orella', [(0, -50), (0, 60)]),
      _line('Riquelme', [(100, -50), (100, 60)]),
    ], center);
    expect(points.where((p) => p.corner).length, 2);
    expect(points.where((p) => !p.corner).length, 1);
  });

  test('tramos partidos de la misma calle se unen; cuadra corta sin medio', () {
    final points = StreetCorners.pointsFrom([
      _line('Prat', [(50, 0), (120, 0)]),
      _line('Prat', [(-20, 0), (50, 0)]),
      _line('Uno', [(0, -30), (0, 30)]),
      _line('Dos', [(100, -30), (100, 30)]),
      _line('Tres', [(115, -30), (115, 30)]),
    ], center, radius: 200);
    final middle = points.where((p) => !p.corner).toList();
    expect(middle.single.address, 'Prat, entre Uno y Dos');
  });

  test('el punto más cercano no tiene tope; sin puntos, null', () {
    const a = StreetPoint(LatLng(-20.001, -70), corner: true);
    const b = StreetPoint(LatLng(-20.01, -70), corner: false);
    expect(StreetCorners.nearest(const LatLng(-20.004, -70), [a, b]), a);
    expect(StreetCorners.nearest(const LatLng(-20, -70), const []), isNull);
  });

  test('lee las teselas de Mapbox: solo calles, sin pasajes', () async {
    final asked = <Uri>[];
    final n = 1 << 16;
    // Centro exacto de una tesela, para que el cruce quede en el medio.
    final x = ((center.longitude + 180) / 360 * n).floor();
    final rad = center.latitude * math.pi / 180;
    final y = ((1 - math.log(math.tan(rad) + 1 / math.cos(rad)) / math.pi) /
            2 *
            n)
        .floor();
    double lat(double ty) {
      final v = math.pi * (1 - 2 * ty / n);
      return math.atan((math.exp(v) - math.exp(-v)) / 2) * 180 / math.pi;
    }

    final middle = LatLng(lat(y + .5), (x + .5) / n * 360 - 180);
    final points = await StreetCorners.around(
      middle,
      token: 'pk.prueba',
      client: MockClient((request) async {
        asked.add(request.url);
        final own = request.url.path.endsWith('/$x/$y.mvt');
        return http.Response.bytes(
          _tile(own
              ? [
                  ('street', 'Prat', [(-80, 2048), (4176, 2048)]),
                  ('street', 'Bolívar', [(2048, 0), (2048, 4096)]),
                  ('path', 'Paseo', [(2400, 0), (2400, 4096)]),
                ]
              : const []),
          200,
        );
      }),
    );
    expect(asked.first.host, 'api.mapbox.com');
    expect(points.single.address, 'Prat con Bolívar');
    expect(const Distance()(middle, points.single.point), lessThan(1.5));
  });

  testWidgets('«Pedir sin destino» muestra los puntos y salta al más cercano',
      (t) async {
    SharedPreferences.setMockInitialValues({});
    await t.runAsync(() => Supabase.initialize(
          url: 'http://127.0.0.1:1',
          anonKey: 'prueba',
          httpClient: MockClient((_) => Completer<http.Response>().future),
          authOptions: const FlutterAuthClientOptions(autoRefreshToken: false),
        ));
    t.view.physicalSize = const Size(390, 760);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    const here = LatLng(-20.2401, -70.1301);
    // Queda guardado: la pantalla usa estos mismos puntos.
    final points = (await t.runAsync(() => StreetCorners.around(
          here,
          token: 'pk.prueba',
          client: MockClient((_) async => http.Response.bytes(
              _tile([
                // Una cuadra cada 130 m: siempre hay esquinas cerca.
                for (var i = 512; i < 4096; i += 1024) ...[
                  ('street', 'Calle $i', [(-80, i), (4176, i)]),
                  ('street', 'Pasaje $i', [(i, -80), (i, 4176)]),
                ],
              ]),
              200)),
        )))!;
    expect(points, isNotEmpty);
    await t.pumpWidget(MaterialApp(
      home: PickupConfirmationPage(
        initial: PickedLocation(
            label: 'Mi ubicación actual',
            latitude: here.latitude,
            longitude: here.longitude),
        fromDevice: true,
        extra: const SizedBox(height: 150, child: Text('Destino y precio')),
        confirmText: 'Pedir ahora',
      ),
    ));
    await t.pump();
    await t.pump(const Duration(milliseconds: 500));
    expect(find.byKey(const ValueKey('pickup-point-0')), findsOneWidget);
    expect(find.textContaining('Inicio de viaje · '), findsOneWidget);
    expect(find.text('Destino y precio'), findsOneWidget);
    expect(find.text('Confirma el inicio de viaje'), findsNothing);
    final button = t.widget<FilledButton>(find.byKey(const ValueKey('pickup-confirm')));
    expect(button.onPressed, isNotNull);
    expect(find.text('Pedir ahora'), findsOneWidget);
    // La hoja, más alta con los servicios, no tapa la punta del marcador.
    expect(t.getCenter(find.byType(FlutterMap)).dy,
        lessThan(t.getTopLeft(find.byKey(const ValueKey('pickup-search'))).dy - 10));
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 6));
    // El logo del mapa viene de internet, que en las pruebas no hay.
    expect(t.takeException(), anyOf(isNull, isA<NetworkImageLoadException>()));
  });

  test('sin red o sin token no hay puntos: se elige a mano', () async {
    expect(
        await StreetCorners.around(const LatLng(-14.83, -64.9),
            token: 'pk.prueba',
            client: MockClient((_) async => http.Response('', 500))),
        isEmpty);
    expect(await StreetCorners.around(const LatLng(-14.83, -64.9)), isEmpty);
  });
}
