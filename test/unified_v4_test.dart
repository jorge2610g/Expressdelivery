import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_test/flutter_test.dart';
import 'package:expressdelivery/startup_profile.dart';
import 'package:expressdelivery/driver_refresh.dart';
import 'package:expressdelivery/express_ad_live_updates.dart';

void main() {
  test('El respaldo publicitario solo consulta con la pantalla visible', () {
    expect(allowAdRefresh(AppLifecycleState.paused), isFalse);
    expect(allowAdRefresh(AppLifecycleState.hidden), isFalse);
    expect(allowAdRefresh(AppLifecycleState.detached), isFalse);
    expect(allowAdRefresh(AppLifecycleState.resumed), isTrue);
    expect(allowAdRefresh(AppLifecycleState.inactive), isTrue);
  });
  test('El perfil inicial requiere misma sesión, cuenta y vigencia', () {
    final now = DateTime.utc(2026);
    var current = true;
    final p = StartupProfile({'id': 'a', 'phone': '123'}, () => current, now);
    final row = p.forAccount('a', now)!;
    row['phone'] = 'changed';
    expect(p.row['phone'], '123');
    expect(p.forAccount('b', now), isNull);
    expect(p.forAccount('a', now.add(const Duration(seconds: 30))), isNull);
    expect(p.forAccount('a', now.subtract(const Duration(seconds: 1))), isNull);
    current = false;
    expect(p.forAccount('a', now), isNull);
  });
  test(
    'Dos anuncios comparten la conexión y el último libera los recursos',
    () {
      int starts = 0, stops = 0, empty = 0, a = 0, b = 0;
      late void Function() notify;
      final hub = AdRevisionHub(
        (signal) {
          starts++;
          notify = signal;
          return () {
            stops++;
          };
        },
        () {
          empty++;
        },
      );
      final first = hub.listen(() => a++);
      final second = hub.listen(() => b++);
      notify();
      expect([starts, a, b], [1, 1, 1]);
      first();
      first();
      notify();
      expect([a, b, stops, empty], [1, 2, 0, 0]);
      second();
      second();
      notify();
      expect([a, b, stops, empty], [1, 2, 1, 1]);
    },
  );
  test(
    'Orden por distancia y antigüedad con ubicaciones desconocidas al final',
    () {
      final DriverRows rows = [
        {'id': 1},
        {'id': 2, 'm': 2.0, 'created_at': '2026-03-01'},
        {'id': 3, 'm': 2.0, 'created_at': '2026-02-01'},
        {'id': 4, 'm': 1.0},
      ];
      int calls = 0;
      sortDriverRides(rows, (r) {
        calls++;
        return r['m'] as double?;
      });
      expect(calls, 4);
      expect(rows.map((r) => r['id']), [4, 3, 2, 1]);
    },
  );
  test('Una distancia por oferta en una cola de 1000', () {
    final DriverRows rows = List.generate(
      1000,
      (i) => {'id': (i * 317) % 1000},
    );
    int calls = 0;
    sortDriverRides(rows, (r) {
      calls++;
      return (r['id'] as int).toDouble();
    });
    expect(calls, 1000);
    expect(rows.map((r) => r['id']), List.generate(1000, (i) => i));
  });
}
