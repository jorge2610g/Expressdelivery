import 'dart:async';
import 'dart:io';

import 'package:expressdelivery/driver_service_sheets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late BuildContext context;

  Future<void> pump(WidgetTester tester) => tester.pumpWidget(MaterialApp(
        home: Builder(builder: (c) {
          context = c;
          return const Scaffold();
        }),
      ));

  const texts = {
    DriverArrival.ride: (
      '¿Ya estás en la ubicación del pasajero?',
      'Le avisaremos que llegaste.',
      'Avisar'
    ),
    DriverArrival.parcelPickup: (
      '¿Ya estás en el punto de recogida?',
      'Avisaremos que llegaste.',
      'Avisar'
    ),
    DriverArrival.store: (
      '¿Ya estás en el local?',
      'Pasarás a retirar el pedido. No se avisa a nadie.',
      'Sí, llegué'
    ),
    DriverArrival.customer: (
      '¿Ya estás en la ubicación del cliente?',
      'Le avisaremos que llegaste.',
      'Avisar'
    ),
  };

  for (final arrival in DriverArrival.values) {
    final (title, message, ok) = texts[arrival]!;
    testWidgets('llegada ${arrival.name}: cancelar o cerrar no envía; confirmar una vez',
        (tester) async {
      await pump(tester);
      final gate = DriverArrivalGate();
      var sends = 0;
      Future<void> tap() => gate.run(context, arrival,
          stillValid: () => true, send: () async => sends++);

      for (final close in [
        () => tester.tap(find.text('Cancelar')),
        () => tester.tapAt(const Offset(10, 10)),
      ]) {
        unawaited(tap());
        await tester.pumpAndSettle();
        expect(find.text(title), findsOneWidget);
        expect(find.text(message), findsOneWidget);
        expect(sends, 0, reason: 'nada se envía antes de confirmar');
        await close();
        await tester.pumpAndSettle();
        expect(find.text(title), findsNothing);
        expect(sends, 0);
      }

      unawaited(tap());
      await tester.pumpAndSettle();
      await tester.tap(find.text(ok));
      await tester.pumpAndSettle();
      expect(sends, 1);
    });
  }

  testWidgets('doble toque: una sola hoja y un solo envío, también mientras envía',
      (tester) async {
    await pump(tester);
    final gate = DriverArrivalGate();
    final sending = Completer<void>();
    var sends = 0;
    Future<void> tap() => gate.run(context, DriverArrival.customer,
        stillValid: () => true,
        send: () {
          sends++;
          return sending.future;
        });

    unawaited(tap());
    unawaited(tap());
    await tester.pumpAndSettle();
    expect(find.text('Avisar'), findsOneWidget);
    await tester.tap(find.text('Avisar'));
    await tester.pumpAndSettle();
    unawaited(tap());
    await tester.pumpAndSettle();
    expect(find.text('Avisar'), findsNothing);
    expect(sends, 1);
    sending.complete();
    await tester.pump();
  });

  testWidgets('si el servicio cambió con la hoja abierta, no envía', (tester) async {
    await pump(tester);
    var valid = true, sends = 0;
    unawaited(DriverArrivalGate().run(context, DriverArrival.ride,
        stillValid: () => valid, send: () async => sends++));
    await tester.pumpAndSettle();
    valid = false;
    await tester.tap(find.text('Avisar'));
    await tester.pumpAndSettle();
    expect(sends, 0);
  });

  test('los cuatro botones preguntan antes de tocar el servidor', () {
    final home = File('lib/video_style_home.dart').readAsStringSync();
    final trip = home.substring(home.indexOf('Future<void> _advanceTrip('),
        home.indexOf('Future<String?> _askBoardingPin('));
    final ask = trip.indexOf('await arrivalGate.run(');
    expect(ask, greaterThan(0));
    expect(ask, lessThan(trip.indexOf("'Confirmando llegada…'")));
    expect(ask, lessThan(trip.indexOf("advanceTrip(trip['id'].toString(), next)")));
    expect(trip, contains('isParcel ? DriverArrival.parcelPickup : DriverArrival.ride'));

    final step = home.substring(home.indexOf('Future<void> _restaurantMarkStep('),
        home.indexOf('Future<bool> _restaurantPickedUp('));
    expect(step.indexOf('arrivalGate.run('),
        lessThan(step.indexOf('.deliveryArrivalBlock(')),
        reason: 'la comprobación de «Llegué con el cliente» ya envía el aviso');
    expect(step, contains("step == 'local' ? DriverArrival.store : DriverArrival.customer"));
    expect('.deliveryArrivalBlock('.allMatches(home).length, 1);
  });
}
