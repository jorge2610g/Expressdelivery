// `vector_tile` subió de 2.0.1 a 4.0.0 (lo exige `stream_video` por protobuf 6).
// El mapa vectorial de Producción debe seguir leyendo y dibujando igual. Los
// valores esperados son los mismos que daba la 2.0.1 con esta tesela.
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:expressdelivery/express_vector_style.dart';
import 'package:expressdelivery/vector_tiles_layer_native.dart';
import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vector_tile/raw/raw_vector_tile.dart' as raw;
import 'package:vector_tile_renderer/vector_tile_renderer.dart';

int _zigzag(int n) => n < 0 ? -n * 2 - 1 : n * 2;

/// Geometría MVT: MoveTo, LineTo y, en los polígonos, ClosePath.
List<int> _path(List<(int, int)> points, {bool close = false}) {
  final out = <int>[];
  var x = 0, y = 0;
  for (var i = 0; i < points.length; i++) {
    if (i == 0) out.add(1 | (1 << 3));
    if (i == 1) out.add(2 | ((points.length - 1) << 3));
    out
      ..add(_zigzag(points[i].$1 - x))
      ..add(_zigzag(points[i].$2 - y));
    (x, y) = points[i];
  }
  if (close) out.add(7 | (1 << 3));
  return out;
}

raw.VectorTile_Layer _layer(
  String name,
  raw.VectorTile_GeomType type,
  List<int> geometry, {
  Map<String, raw.VectorTile_Value> properties = const {},
}) {
  final layer = raw.VectorTile_Layer(name: name, extent: 4096, version: 2);
  layer.keys.addAll(properties.keys);
  layer.values.addAll(properties.values);
  layer.features.add(
    raw.VectorTile_Feature(
      type: type,
      geometry: geometry,
      tags: [
        for (var i = 0; i < properties.length; i++) ...[i, i],
      ],
    ),
  );
  return layer;
}

Uint8List _bytes() => raw.VectorTile(
  layers: [
    _layer(
      'water',
      raw.VectorTile_GeomType.POLYGON,
      _path([(0, 0), (2048, 0), (2048, 2048), (0, 2048)], close: true),
    ),
    _layer(
      'building',
      raw.VectorTile_GeomType.POLYGON,
      _path([
        (2400, 2400),
        (3600, 2400),
        (3600, 3600),
        (2400, 3600),
      ], close: true),
    ),
    _layer(
      'road',
      raw.VectorTile_GeomType.LINESTRING,
      _path([(0, 3072), (4096, 3072)]),
      properties: {
        'class': raw.VectorTile_Value(stringValue: 'primary'),
        'name': raw.VectorTile_Value(stringValue: 'Prat'),
        'lanes': raw.VectorTile_Value(intValue: Int64(2)),
        'oneway': raw.VectorTile_Value(boolValue: true),
        'width': raw.VectorTile_Value(doubleValue: 7.5),
      },
    ),
  ],
).writeToBuffer();

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('la tesela MVT se lee con los mismos valores', () {
    final tile = VectorTileReader().read(_bytes());
    expect(tile.layers.map((l) => l.name), ['water', 'building', 'road']);
    final road = tile.layers.last.features.single;
    expect(road.geometryList, _path([(0, 3072), (4096, 3072)]));
    final values = road.decodeProperties().map(
      (k, v) => MapEntry(k, v.value.toString()),
    );
    expect(values, {
      'class': 'primary',
      'name': 'Prat',
      'lanes': '2',
      'oneway': 'true',
      'width': '7.5',
    });
  });

  test('la tesela se dibuja con el estilo de Express', () async {
    final theme = expressVectorTheme(dark: true)!;
    final tile = TileFactory(
      theme,
      const Logger.noop(),
    ).create(VectorTileReader().read(_bytes()));
    final image = await ImageRenderer(theme: theme, scale: 1).render(
      TileSource(tileset: Tileset({expressVectorSourceId: tile})),
      zoom: 16,
    );
    final data = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
    String color(int x, int y) {
      final i = (y * image.width + x) * 4;
      return '#${[0, 1, 2].map((c) => data.getUint8(i + c).toRadixString(16).padLeft(2, '0')).join()}';
    }

    expect([image.width, image.height], [256, 256]);
    expect(color(60, 60), '#1e304e', reason: 'agua');
    expect(color(188, 160), '#1a2430', reason: 'edificio');
    expect(color(20, 192), '#607284', reason: 'calle principal');
    expect(color(200, 40), '#202a36', reason: 'fondo');
  });
}
