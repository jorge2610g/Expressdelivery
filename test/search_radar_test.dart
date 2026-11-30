import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:expressdelivery/fixed_dispatch_search_card.dart';
import 'package:expressdelivery/search_radar_marker.dart';
import 'package:expressdelivery/services/express_service.dart';

class _FakeService implements ExpressService {
  _FakeService(this.state);
  final Map<String, dynamic> state;
  @override
  Future<Map<String, dynamic>> fixedDispatchState(String rideId) async => state;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('la tarjeta avisa qué conductor decide, con su posición',
      (tester) async {
    String? rideId;
    Map<String, dynamic>? current;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: FixedDispatchSearchCard(
          service: _FakeService({
            'mode': 'sequential',
            'ride_status': 'searching',
            'current': {
              'driver_id': 'd1',
              'full_name': 'Carlos',
              'latitude': -14.84,
              'longitude': -64.9,
              'vehicle_type': 'motorcycle',
              'seconds_left': 20,
              'expires_at': DateTime.now()
                  .toUtc()
                  .add(const Duration(seconds: 20))
                  .toIso8601String(),
            },
          }),
          ride: const {'id': 'r1'},
          onCancel: () {},
          onCurrentChanged: (id, c) {
            rideId = id;
            current = c;
          },
        ),
      ),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(rideId, 'r1');
    expect(current?['driver_id'], 'd1');
    expect(current?['latitude'], -14.84);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('el marcador del radar dice «Pensando…»', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: 190,
            height: 190,
            child: SearchRadarMarker(vehicleType: 'motorcycle'),
          ),
        ),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Pensando…'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
