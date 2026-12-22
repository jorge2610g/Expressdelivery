import 'package:expressdelivery/video_style_home.dart';
import 'package:expressdelivery/widgets/express_trip_card.dart';
import 'package:expressdelivery/widgets/express_trip_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('cada uno califica a la otra persona', () {
    const order = {'kind': 'delivery'};
    const parcel = {'kind': 'trip', 'service_mode': 'parcel'};
    const ride = {'kind': 'trip', 'service_mode': 'ride'};
    expect([
      for (final row in [order, parcel, ride])
        ratingCounterpart(row, asDriver: true),
    ], ['cliente', 'cliente del envío', 'pasajero']);
    expect([
      for (final row in [order, parcel, ride])
        ratingCounterpart(row, asDriver: false),
    ], ['repartidor', 'repartidor', 'conductor']);
  });

  testWidgets('el panel avisa su alto al abrir y al cerrar la tarjeta',
      (tester) async {
    final heights = <double>[];
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Stack(children: [
          ExpressTripPanel(
            maxHeight: 560,
            color: Colors.white,
            onHeight: heights.add,
            builder: (context, scroll) => [
              ExpressTripCard(
                scrollController: scroll,
                leading: const SizedBox.square(dimension: 40),
                title: 'Repartidor camino al local',
                subtitle: 'Moto',
                details: const SizedBox(height: 200, child: Text('Detalle')),
              ),
            ],
          ),
        ]),
      ),
    ));
    await tester.pumpAndSettle();
    final closed = heights.last;
    await tester.fling(
        find.text('Repartidor camino al local'), const Offset(0, -120), 900);
    await tester.pumpAndSettle();
    expect(heights.last, closeTo(closed + 200, 1));
    expect(heights.last,
        tester.getSize(find.byType(SingleChildScrollView)).height);
    await tester.fling(
        find.text('Repartidor camino al local'), const Offset(0, 120), 900);
    await tester.pumpAndSettle();
    expect(heights.last, closeTo(closed, 1));
  });
}
