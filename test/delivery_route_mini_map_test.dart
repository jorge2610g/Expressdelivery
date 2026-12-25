import 'package:expressdelivery/delivery_route_mini_map.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'http://127.0.0.1:1',
      anonKey: 'prueba',
      authOptions: const FlutterAuthClientOptions(autoRefreshToken: false),
    );
  });

  Future<void> pump(
    WidgetTester tester,
    LatLng store,
    LatLng home,
    List<LatLng> road,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 340,
              child: DeliveryRouteMiniMap(
                store: store,
                home: home,
                loadRoute: (_, __) async => road,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));
  }

  // Cierra el mapa y deja vencer sus temporizadores.
  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 60));
  }

  const store = LatLng(-20.2150, -70.1480);
  final homes = {
    'sur': const LatLng(-20.2390, -70.1400),
    'este': const LatLng(-20.2155, -70.1200),
    'a una cuadra': const LatLng(-20.2158, -70.1485),
    'muy lejos': const LatLng(-20.5000, -70.1700),
  };

  for (final entry in homes.entries) {
    testWidgets('ruta completa y centrada: ${entry.key}', (tester) async {
      final home = entry.value;
      // Ruta con un desvío que sale de la línea recta.
      final road = [
        store,
        LatLng(store.latitude, home.longitude + .004),
        LatLng(home.latitude, home.longitude + .004),
        home,
      ];
      await pump(tester, store, home, road);
      expect(tester.takeException(), isNull);
      final map = tester.getRect(find.byType(FlutterMap));
      final a = tester.getRect(find.bySemanticsLabel('Local'));
      final b = tester.getRect(find.bySemanticsLabel('Entrega'));
      for (final pin in [a, b]) {
        expect(pin.width, DeliveryRouteMiniMap.pin);
        expect(map.contains(pin.topLeft), isTrue, reason: '$pin en $map');
        expect(map.contains(pin.bottomRight), isTrue, reason: '$pin en $map');
      }
      final camera = MapCamera.of(
        tester.element(find.byType(MarkerLayer)),
      );
      final offsets = road.map(camera.latLngToScreenOffset).toList();
      for (final o in offsets) {
        expect(o.dx, inInclusiveRange(10, map.width - 10));
        expect(o.dy, inInclusiveRange(10, map.height - 10));
      }
      double mid(Iterable<double> v) =>
          (v.reduce((a, b) => a < b ? a : b) +
              v.reduce((a, b) => a > b ? a : b)) /
          2;
      expect(mid(offsets.map((o) => o.dx)), closeTo(map.width / 2, 2));
      expect(mid(offsets.map((o) => o.dy)), closeTo(map.height / 2, 2));
      await close(tester);
    });
  }

  testWidgets('sin ruta no se dibuja ninguna línea; reintenta sola hasta tenerla',
      (tester) async {
    final home = homes['sur']!;
    var calls = 0;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SizedBox(
          width: 340,
          child: DeliveryRouteMiniMap(
            store: store,
            home: home,
            loadRoute: (a, b) async => ++calls < 3 ? const [] : [a, b],
          ),
        ),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 100));
    expect(calls, 1);
    expect(find.byType(PolylineLayer), findsNothing);
    expect(find.bySemanticsLabel('Local'), findsOneWidget);
    expect(find.bySemanticsLabel('Entrega'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pump(const Duration(milliseconds: 100));
    expect(calls, 2);
    expect(find.byType(PolylineLayer), findsNothing);
    await tester.pump(const Duration(seconds: 15));
    await tester.pump(const Duration(milliseconds: 100));
    expect(calls, 3);
    expect(find.byType(PolylineLayer), findsOneWidget);
    expect(tester.takeException(), isNull);
    await close(tester);
  });

  testWidgets('local y entrega en el mismo punto', (tester) async {
    await pump(tester, store, store, const []);
    expect(tester.takeException(), isNull);
    await close(tester);
  });
}
