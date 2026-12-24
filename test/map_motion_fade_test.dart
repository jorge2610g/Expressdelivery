import 'package:expressdelivery/map_motion_fade.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

const _start = LatLng(-14.8333, -64.9);

void main() {
  Future<MapController> pumpMap(
    WidgetTester tester, {
    bool? active,
    VoidCallback? onTap,
  }) async {
    final controller = MapController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(MaterialApp(
      home: FlutterMap(
        mapController: controller,
        options: const MapOptions(initialCenter: _start, initialZoom: 15),
        children: [
          MapMotionFade(
            active: active,
            child: MarkerLayer(markers: [
              Marker(
                point: _start,
                width: 48,
                height: 48,
                child: GestureDetector(
                  onTap: onTap,
                  child: Semantics(
                    label: 'moto',
                    child: const ColoredBox(color: Colors.red),
                  ),
                ),
              ),
            ]),
          ),
        ],
      ),
    ));
    await tester.pump();
    return controller;
  }

  double opacity(WidgetTester tester) => tester
      .widget<FadeTransition>(find.descendant(
        of: find.byType(MapMotionFade),
        matching: find.byType(FadeTransition),
      ))
      .opacity
      .value;

  testWidgets('el primer cuadro no cuenta como movimiento', (tester) async {
    await pumpMap(tester, active: true);
    expect(opacity(tester), 1);
    await tester.pump(MapMotionFade.fadeOut);
    expect(opacity(tester), 1);
  });

  testWidgets('se esconde al mover, sin toques, y vuelve al quedarse quieto',
      (tester) async {
    var taps = 0;
    final semantics = tester.ensureSemantics();
    final map = await pumpMap(tester, active: true, onTap: () => taps++);

    map.move(const LatLng(-14.8334, -64.9), 15);
    await tester.pump();
    await tester.pump(MapMotionFade.fadeOut);
    expect(opacity(tester), 0);
    expect(find.bySemanticsLabel('moto'), findsOneWidget);
    await tester.tapAt(tester.getCenter(find.byType(FlutterMap)));
    // El mapa espera un posible doble toque.
    await tester.pump(const Duration(milliseconds: 100));
    expect(taps, 0);

    await tester.pump(MapMotionFade.settle);
    await tester.pump(MapMotionFade.fadeIn);
    expect(opacity(tester), 1);
    await tester.tap(find.bySemanticsLabel('moto'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(taps, 1);
    semantics.dispose();
  });

  testWidgets('el zoom también cuenta como movimiento', (tester) async {
    final map = await pumpMap(tester, active: true);
    map.move(_start, 16);
    await tester.pump();
    await tester.pump(MapMotionFade.fadeOut);
    expect(opacity(tester), 0);
    await tester.pump(MapMotionFade.settle);
  });

  testWidgets('un movimiento continuo no lo muestra a medias', (tester) async {
    final map = await pumpMap(tester, active: true);
    for (var i = 1; i <= 20; i++) {
      map.move(LatLng(_start.latitude - i * .00001, _start.longitude), 15);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(opacity(tester), 0, reason: 'paso $i');
    }
    await tester.pump(MapMotionFade.settle);
    await tester.pump(MapMotionFade.fadeIn);
    expect(opacity(tester), 1);
  });

  testWidgets('sin mapa nativo visible el hijo se ve siempre', (tester) async {
    // Sin forzar: el mapa vectorial está apagado, así que son teselas normales.
    for (final active in [null, false]) {
      final map = await pumpMap(tester, active: active);
      map.move(const LatLng(-14.84, -64.9), 16);
      await tester.pump();
      await tester.pump(MapMotionFade.fadeOut);
      expect(opacity(tester), 1);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('al quitarlo escondido no deja timers', (tester) async {
    final map = await pumpMap(tester, active: true);
    map.move(const LatLng(-14.84, -64.9), 15);
    await tester.pump();
    // La prueba falla sola si queda un Timer pendiente.
    await tester.pumpWidget(const SizedBox());
  });
}
