import 'dart:async';
import 'dart:io';

import 'package:expressdelivery/road_route.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

void main() {
  const a = LatLng(-20.2150, -70.1480);
  const b = LatLng(-20.2390, -70.1400);
  const lejos = LatLng(-20.2300, -70.1450);
  const calle = [a, lejos, b];

  Future<void> wait(WidgetTester tester, [int seconds = 0]) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(Duration(seconds: seconds));
    await tester.pump();
  }

  testWidgets('falla y luego llega: espera 5, 15, 45 y 60 segundos', (tester) async {
    var calls = 0, changes = 0;
    final route = RoadRoute(
      load: (_, __) async {
        if (++calls < 6) {
          if (calls == 2) throw StateError('sin red');
          return const [];
        }
        return calle;
      },
      onChanged: () => changes++,
    );
    route.request('e', a, b);
    await wait(tester);
    expect(calls, 1);
    for (final (seconds, expected) in [(4, 1), (1, 2), (15, 3), (45, 4), (60, 5), (59, 5), (1, 6)]) {
      route.request('e', a, b); // Redibujar no adelanta el reintento.
      await wait(tester, seconds);
      expect(calls, expected, reason: 'tras $seconds s');
      expect(route.pointsFor('e'), expected < 6 ? isEmpty : calle);
    }
    expect(changes, 1);
    await wait(tester, 600);
    expect(calls, 6);
    route.dispose();
  });

  testWidgets('al cerrar o cambiar de etapa se cancela el reintento', (tester) async {
    final asked = <LatLng>[];
    final route = RoadRoute(
      load: (from, _) async {
        asked.add(from);
        return const [];
      },
      onChanged: () {},
    );
    route.request('uno', a, b);
    await wait(tester);
    route.request('dos', lejos, b);
    await wait(tester);
    expect(asked, [a, lejos]);
    route.dispose();
    await wait(tester, 600);
    expect(asked.length, 2);
    // testWidgets falla si queda un temporizador pendiente.
  });

  testWidgets('la respuesta tardía de otra etapa se descarta y se pide la nueva',
      (tester) async {
    final pending = <Completer<List<LatLng>>>[];
    var changes = 0;
    final route = RoadRoute(
      load: (_, __) => (pending..add(Completer())).last.future,
      onChanged: () => changes++,
    );
    route.request('al_local', a, b);
    await wait(tester);
    route.request('al_cliente', lejos, b);
    await wait(tester);
    expect(pending.length, 1);
    pending.first.complete(calle);
    await wait(tester);
    expect(route.pointsFor('al_cliente'), isEmpty);
    expect(route.pointsFor('al_local'), isEmpty);
    expect(changes, 0);
    expect(pending.length, 2);
    pending.last.complete(const [lejos, b]);
    await wait(tester);
    expect(route.pointsFor('al_cliente'), const [lejos, b]);
    route.dispose();
  });

  testWidgets('un fallo no borra la ruta buena de la misma etapa', (tester) async {
    var result = calle;
    var calls = 0;
    final route = RoadRoute(
      load: (_, __) async {
        calls++;
        return result;
      },
      onChanged: () {},
    );
    route.request('e', a, b);
    await wait(tester);
    route.request('e', a, b);
    await wait(tester);
    expect(calls, 1, reason: 'sin moverse no se vuelve a pedir');
    result = const [];
    route.request('e', lejos, b);
    await wait(tester);
    expect(calls, 2);
    expect(route.pointsFor('e'), calle);
    route.dispose();
  });

  test('los mapas del pasajero no dibujan la recta de respaldo', () {
    final page = File('lib/express_delivery_v2_page.dart').readAsStringSync();
    expect(page, contains('final route = _road.pointsFor(routeStage);'));
    expect(page, contains('_road.dispose();'));
    expect(page, isNot(contains('straight')));
    final account = File('lib/express_account_pages.dart').readAsStringSync();
    expect(account, contains('if (roadRoute.length >= 2)'));
    expect(account, isNot(contains('<LatLng>[pickupPoint, destinationPoint]')));
    final mini = File('lib/delivery_route_mini_map.dart').readAsStringSync();
    expect(mini, isNot(contains('StrokePattern.dotted')));
  });
}
