import 'dart:io';

import 'package:expressdelivery/live_rows.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('un mensaje que llega dos veces se muestra una', () {
    final rows = uniqueLiveRows([
      {'id': 'a', 'body': 'hola'},
      {'id': 'b', 'body': 'hola'},
      {'id': 'b', 'body': 'hola'},
      {'id': 'c', 'body': 'ya voy'},
    ]);
    // Dos «hola» distintos se conservan: son dos mensajes enviados.
    expect(rows.map((row) => row['id']), ['a', 'b', 'c']);
  });

  test('todas las listas en vivo quitan las repetidas', () {
    for (final (file, lists) in [
      ('connected_center.dart', 2),
      ('passenger_support_pages.dart', 1),
      ('restaurant_courier_live_map.dart', 1),
      ('services/express_service.dart', 1),
    ]) {
      final source = File('lib/$file').readAsStringSync();
      expect('.stream(primaryKey'.allMatches(source).length, lists,
          reason: file);
      expect('uniqueLiveRows'.allMatches(source).length, lists, reason: file);
    }
  });
}
