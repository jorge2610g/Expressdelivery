import 'dart:async';

import 'package:expressdelivery/driver_refresh.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Reutiliza las celdas solo si conservan orden y valores', () {
    final a = {'latitude': 1, 'multiplier': 2};
    final b = {'latitude': 2, 'multiplier': 4};
    expect(
      sameHeatCells(
        [a, b],
        [
          {...a},
          {...b},
        ],
      ),
      isTrue,
    );
    expect(sameHeatCells([a, b], [b, a]), isFalse);
    expect(
      sameHeatCells(
        [a],
        [
          {...a, 'multiplier': 3},
        ],
      ),
      isFalse,
    );
    expect(sameHeatCells([a], []), isFalse);
  });

  test(
    'Inicia ambas consultas antes de recibir la primera respuesta',
    () async {
      final pending = Completer<List<Map<String, dynamic>>>();
      final calls = <String>[];
      final result = loadDriverOffers(
        approved: {'parcel'},
        loadRides: () {
          calls.add('ride');
          return pending.future;
        },
        loadDeliveries: () async {
          calls.add('delivery');
          return [
            {'id': 2},
          ];
        },
      );
      expect(calls, ['ride', 'delivery']);
      pending.complete([
        {'id': 1},
      ]);
      final offers = await result;
      expect(offers.rides.single['id'], 1);
      expect(offers.deliveries.single['id'], 2);
    },
  );

  test('Consulta únicamente los servicios habilitados', () async {
    for (final approved in [
      <String>{},
      {'ride'},
      {'market'},
      {'ride', 'market'},
    ]) {
      final calls = <String>{};
      final offers = await loadDriverOffers(
        approved: approved,
        loadRides: () async {
          calls.add('ride');
          return [
            {'id': 1},
          ];
        },
        loadDeliveries: () async {
          calls.add('market');
          return [
            {'id': 2},
          ];
        },
      );
      expect(calls, approved);
      expect(offers.rides.isNotEmpty, approved.contains('ride'));
      expect(offers.deliveries.isNotEmpty, approved.contains('market'));
    }
  });

  test('Una falla conserva el error para el manejo de reconexión', () async {
    await expectLater(
      loadDriverOffers(
        approved: {'parcel'},
        loadRides: () async => [],
        loadDeliveries: () async => throw StateError('offline'),
      ),
      throwsStateError,
    );
  });

  for (final active in [true, false]) {
    test(
      'GPS mantiene umbrales y evita cálculos innecesarios con activo=$active',
      () {
        final min = active ? 3 : 10;
        final max = active ? 12 : 20;
        final meters = active ? 5.0 : 20.0;
        final degrees = active ? 15.0 : 35.0;
        var reads = 0;
        bool sync(
          int? seconds, {
          bool busy = false,
          double heading = 1,
          double distance = 0,
        }) => shouldSyncDriverLocation(
          inFlight: busy,
          active: active,
          elapsed: seconds == null ? null : Duration(seconds: seconds),
          heading: heading,
          previousHeading: 359,
          distanceMeters: () {
            reads++;
            return distance;
          },
        );
        expect(sync(null), isTrue);
        expect(sync(max, busy: true), isFalse);
        expect(sync(min - 1, distance: 100), isFalse);
        expect(sync(max), isTrue);
        expect(sync(min, heading: degrees - 1), isTrue);
        expect(reads, 0);
        expect(sync(min, distance: meters), isTrue);
        expect(sync(max - 1, distance: meters - 0.1), isFalse);
        expect(reads, 2);
      },
    );
  }
}
