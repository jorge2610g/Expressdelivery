import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:expressdelivery/fixed_dispatch_search_card.dart';
import 'package:expressdelivery/queued_trip_ui.dart';
import 'package:expressdelivery/services/express_service.dart';

class _FakeService implements ExpressService {
  _FakeService({this.queuedOffer = const {}, this.state = const {}});
  Map<String, dynamic> queuedOffer;
  final Map<String, dynamic> state;
  final accepted = <String>[];
  final declined = <String>[];

  @override
  Future<Map<String, dynamic>> driverQueuedOffer({bool viewing = false}) async =>
      queuedOffer;
  @override
  Future<void> acceptQueuedDispatch(String id) async => accepted.add(id);
  @override
  Future<void> declineFixedDispatch(String id) async => declined.add(id);
  @override
  Future<Map<String, dynamic>> fixedDispatchState(String rideId) async => state;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Widget _wrap(Widget child) => MaterialApp(home: Scaffold(body: child));

void main() {
  testWidgets('conductor: sin oferta ni reserva no muestra nada', (t) async {
    await t.pumpWidget(_wrap(DriverQueuedTripPanel(service: _FakeService())));
    await t.pump();
        expect(find.byKey(const ValueKey('queued-next')), findsNothing);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('conductor: con reserva muestra el siguiente viaje', (t) async {
    final svc = _FakeService(queuedOffer: {
      'queued': {
        'ride_request_id': 'r2',
        'proposed_fare': 12,
        'currency': 'BOB',
        'passenger_first_name': 'Ana',
      },
    });
    await t.pumpWidget(_wrap(DriverQueuedTripPanel(service: svc)));
    await t.pump();
    expect(find.text(
            'Siguiente viaje · Ana. Bs 12 · empieza al terminar este viaje'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('pasajero: la búsqueda muestra que el conductor está ocupado',
      (t) async {
    final svc = _FakeService(state: {
      'mode': 'sequential',
      'ride_status': 'searching',
      'queued': {
        'full_name': 'Conductor Prueba',
        'vehicle_plate': '1234ABC',
        'eta_minutes': 6,
      },
    });
    await t.pumpWidget(_wrap(FixedDispatchSearchCard(
      service: svc,
      ride: const {'id': 'r2'},
      onCancel: () {},
    )));
    await t.pump();
    await t.pump(const Duration(milliseconds: 100));
    expect(find.text('Tu conductor está dejando a otro pasajero'), findsOneWidget);
    expect(find.text('Llega en ~6 min'), findsOneWidget);
    expect(find.text('Cancelar viaje'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('pasajero: con queuedBuilder se muestra la vista de viaje normal',
      (t) async {
    final svc = _FakeService(state: {
      'mode': 'sequential',
      'ride_status': 'searching',
      'queued': {'full_name': 'Conductor Prueba', 'eta_minutes': 6},
    });
    Map<String, dynamic>? notified;
    await t.pumpWidget(_wrap(FixedDispatchSearchCard(
      service: svc,
      ride: const {'id': 'r2'},
      onCancel: () {},
      onQueuedChanged: (q) => notified = q,
      queuedBuilder: (q) => Text('vista ${q['full_name']}'),
    )));
    await t.pump();
    await t.pump(const Duration(milliseconds: 100));
    expect(find.text('vista Conductor Prueba'), findsOneWidget);
    expect(notified?['eta_minutes'], 6);
    await t.pumpWidget(const SizedBox());
  });
}
