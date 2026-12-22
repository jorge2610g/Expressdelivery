import 'package:expressdelivery/express_account_pages.dart';
import 'package:flutter_test/flutter_test.dart';

PassengerHistoryRow _row(String svc, DateTime d) =>
    PassengerHistoryRow(service: svc, sortDate: d, payload: d.toIso8601String());

/// Fuente simulada: filas ya ordenadas; entrega [size] por página desde el cursor.
PassengerHistorySource _source(
  List<DateTime> dates,
  String svc, {
  required List<int> calls,
  int size = 10,
  bool Function()? failOn,
}) {
  return PassengerHistorySource(
    (before) async {
      calls.add(1);
      if (failOn != null && failOn()) throw StateError('falla');
      final older = dates.where((d) => before == null || d.isBefore(before));
      final raw = older.take(size).toList();
      return PassengerHistoryPage(
        rows: [for (final d in raw) _row(svc, d)],
        rawCount: raw.length,
        oldest: raw.isEmpty ? null : raw.last,
      );
    },
    pageSize: size,
  );
}

void main() {
  final base = DateTime(2026, 12, 20, 12);
  List<DateTime> days(int n, {int offset = 0, int step = 2}) => [
        for (var i = 0; i < n; i++) base.subtract(Duration(hours: offset + i * step)),
      ];

  test('entrega de 10 en 10, en orden y sin repetir ni saltar filas', () async {
    final calls = <int>[];
    final a = days(25, offset: 0, step: 2);
    final b = days(25, offset: 1, step: 2);
    final merger = PassengerHistoryMerger([
      _source(a, 'ride', calls: calls),
      _source(b, 'restaurants', calls: calls),
    ]);
    final all = <PassengerHistoryRow>[];
    while (!merger.done) {
      final batch = await merger.next(10);
      expect(batch.length, lessThanOrEqualTo(10));
      all.addAll(batch);
    }
    expect(all.length, 50);
    for (var i = 1; i < all.length; i++) {
      expect(all[i - 1].sortDate.isAfter(all[i].sortDate), isTrue);
    }
    expect(all.map((r) => r.sortDate).toSet().length, 50);
  });

  test('la primera tanda trae solo 10', () async {
    final merger = PassengerHistoryMerger([
      _source(days(40), 'ride', calls: <int>[]),
    ]);
    expect((await merger.next(10)).length, 10);
    expect(merger.done, isFalse);
  });

  test('al terminar marca done y no vuelve a preguntar', () async {
    final calls = <int>[];
    final merger = PassengerHistoryMerger([
      _source(days(4), 'ride', calls: calls),
    ]);
    expect((await merger.next(10)).length, 4);
    expect(merger.done, isTrue);
    final before = calls.length;
    expect(await merger.next(10), isEmpty);
    expect(calls.length, before);
  });

  test('si falla al bajar se conserva lo cargado y se puede reintentar', () async {
    var fail = false;
    final merger = PassengerHistoryMerger([
      _source(days(30), 'ride', calls: <int>[], failOn: () => fail),
    ]);
    final first = await merger.next(10);
    expect(first.length, 10);
    fail = true;
    await expectLater(merger.next(10), throwsStateError);
    fail = false;
    final retry = await merger.next(10);
    expect(retry.length, 10);
    expect(retry.first.sortDate.isBefore(first.last.sortDate), isTrue);
  });

  test('títulos de grupo y fechas', () {
    final now = DateTime(2026, 12, 21, 10);
    expect(passengerHistoryGroupTitle(DateTime(2026, 12, 21, 8), now), 'Hoy');
    expect(passengerHistoryGroupTitle(DateTime(2026, 12, 3), now), 'Este mes');
    expect(passengerHistoryGroupTitle(DateTime(2026, 11, 30), now), 'Noviembre');
    expect(passengerHistoryGroupTitle(DateTime(2025, 11, 30), now), 'Noviembre 2025');
    expect(passengerHistoryWhen(DateTime(2026, 12, 21, 20, 5), now), 'Hoy 20:05');
    expect(passengerHistoryWhen(DateTime(2026, 12, 22, 7), now), 'Mañana 07:00');
    expect(passengerHistoryWhen(DateTime(2026, 12, 19, 18, 10), now), '19/12 18:10');
  });
}
