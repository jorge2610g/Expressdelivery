import 'dart:io';
import 'dart:ui' as ui;

import 'package:expressdelivery/express_night_map.dart';
import 'package:expressdelivery/express_vector_style.dart';
import 'package:expressdelivery/map_provider.dart';
import 'package:expressdelivery/vector_tiles_layer_native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Color con que sale cada color de tesela clara después del filtro «Noche».
Future<List<Color>> _night(WidgetTester tester, List<Color> colors) async {
  final key = GlobalKey();
  await tester.pumpWidget(
    Directionality(
      textDirection: TextDirection.ltr,
      child: Center(
        child: RepaintBoundary(
          key: key,
          child: SizedBox(
            width: colors.length * 10,
            height: 10,
            child: expressNightTiles(
              Row(
                children: [
                  for (final c in colors)
                    SizedBox(
                      width: 10,
                      height: 10,
                      child: ColoredBox(color: c),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
  late List<Color> out;
  await tester.runAsync(() async {
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final ui.Image image = await boundary.toImage();
    final bytes = (await image.toByteData())!;
    out = [
      for (var i = 0; i < colors.length; i++)
        () {
          final o = (5 * image.width + i * 10 + 5) * 4;
          return Color.fromARGB(
            255,
            bytes.getUint8(o),
            bytes.getUint8(o + 1),
            bytes.getUint8(o + 2),
          );
        }(),
    ];
    image.dispose();
  });
  return out;
}

int _channel(double value) => (value * 255).round();

void _near(Color actual, Color expected, {int tolerance = 4}) {
  for (final (a, e) in [
    (actual.r, expected.r),
    (actual.g, expected.g),
    (actual.b, expected.b),
  ]) {
    expect(_channel(a), closeTo(_channel(e), tolerance), reason: '$actual');
  }
}

void main() {
  // La capa de teselas guarda su conteo con la sesión al desmontarse.
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'http://127.0.0.1:1',
      publishableKey: 'x',
      authOptions: const FlutterAuthClientOptions(
        autoRefreshToken: false,
        detectSessionInUri: false,
      ),
    );
  });

  testWidgets('las teselas claras pasan a los colores de «Noche»', (
    tester,
  ) async {
    final out = await _night(tester, const [
      Color(0xFFF2EFE9), // tierra de OpenStreetMap
      Color(0xFFAAD3DF), // agua de OpenStreetMap
      Color(0xFFFFFFFF), // calle
      Color(0xFF333333), // letras
    ]);
    final [land, water, road, text] = out;
    _near(land, expressNightLand);
    _near(water, expressNightWater);
    // Calle un poco más clara que la tierra y letras legibles.
    expect(road.computeLuminance(), greaterThan(land.computeLuminance() * 1.3));
    expect(text.computeLuminance(), greaterThan(.4));
  });

  testWidgets('entrar y salir de «Noche» no recrea el mapa ni las teselas', (
    tester,
  ) async {
    Widget map(bool night) => MaterialApp(
      home: ExpressNightBasemap(
        night: night,
        child: const FlutterMap(
          options: MapOptions(
            initialCenter: LatLng(-20.23, -70.14),
            initialZoom: 15,
          ),
          children: [ExpressBaseTileLayer()],
        ),
      ),
    );
    final filter = find.byWidgetPredicate(
      (w) =>
          w is ColorFiltered &&
          w.colorFilter ==
              const ColorFilter.mode(Color(0xFFEF0000), BlendMode.difference),
    );

    await tester.pumpWidget(map(false));
    // El oscuro y el claro de siempre no llevan el filtro.
    expect(filter, findsNothing);
    final flutterMap = tester.state(find.byType(FlutterMap));
    final layer = tester.state(find.byType(TileLayer).last);

    await tester.pumpWidget(map(true));
    await tester.pump();
    expect(filter, findsOneWidget);
    expect(tester.state(find.byType(FlutterMap)), same(flutterMap));
    expect(tester.state(find.byType(TileLayer).last), same(layer));

    await tester.pumpWidget(map(false));
    await tester.pump();
    expect(filter, findsNothing);
    expect(tester.state(find.byType(TileLayer).last), same(layer));

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
  });

  test('el fondo mientras carga es la tierra de «Noche»', () {
    expect(
      ExpressMapProvider.mapBackground(true, night: true),
      expressNightLand,
    );
    expect(ExpressMapProvider.mapBackground(true), isNot(expressNightLand));
  });

  test('el vectorial de Android y la web usan los mismos colores', () {
    const p = ExpressVectorPalette.night;
    final web = File('web/index.html').readAsStringSync();
    final native = File(
      'lib/mapbox_native_basemap_native.dart',
    ).readAsStringSync();
    for (final color in [
      p.land,
      p.water,
      p.building,
      p.majorRoad,
      p.midRoad!,
      p.minorRoad,
      p.text,
      p.halo,
    ]) {
      expect(web, contains("'$color'"), reason: color);
      expect(native, contains("'$color'"), reason: color);
    }
    // El oscuro de siempre sigue igual en los dos.
    for (final color in ['#17233a', '#0f1c33', '#5b72a0', '#34476a']) {
      expect(web, contains("'$color'"), reason: color);
      expect(native, contains("'$color'"), reason: color);
    }
    // Las llamadas viejas (sin `night`) siguen sirviendo: va al final.
    expect(web, contains('onLoaded, bearing, onFailed, night)'));
    expect(web, contains('setDark: function (el, dark, night)'));

    final theme = expressVectorTheme(dark: true, night: true);
    final style = expressVectorStyle(dark: true, night: true);
    expect(theme!.layers.length, (style['layers'] as List).length);
    expect(theme, isNot(same(expressVectorTheme(dark: true))));
    expect(
      (expressVectorStyle(dark: true)['layers'] as List).where(
        (l) => (l['id'] as String).startsWith('road-mid'),
      ),
      isEmpty,
    );
  });

  test('solo el Inicio del conductor usa «Noche»', () {
    final users = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.readAsStringSync().contains('ExpressNightBasemap('))
        .map((f) => f.path.split('/').last)
        .toSet();
    expect(users, {'express_night_map.dart', 'video_style_home.dart'});
    final home = File('lib/video_style_home.dart').readAsStringSync();
    expect('ExpressNightBasemap('.allMatches(home).length, 1);
    expect(home, contains('night: night,'));
  });
}
