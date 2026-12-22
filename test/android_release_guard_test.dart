import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// El control de build-android.yml solo corre al compilar. Esta prueba lo
/// ejecuta en cada PR, para que mover un texto no detenga la candidata.
void main() {
  test('el control de la candidata Android encuentra sus textos en lib', () {
    final workflow =
        File('.github/workflows/build-android.yml').readAsStringSync();
    final start = workflow.indexOf('          checks = {');
    final end = workflow.indexOf('          missing = []', start);
    expect(start, greaterThan(0));
    expect(end, greaterThan(start));

    String? path;
    var markers = 0;
    final entry = RegExp(r'^\s*"(lib/[^"]+)": \[(?:"([^"]+)"\],)?$');
    final item = RegExp(r'^\s*"(.+)",$');
    for (final line in workflow.substring(start, end).split('\n')) {
      final file = entry.firstMatch(line);
      final marker = file?.group(2) ?? item.firstMatch(line)?.group(1);
      if (file != null) path = file.group(1);
      if (marker == null) continue;
      markers++;
      expect(File(path!).readAsStringSync(), contains(marker), reason: path);
    }
    expect(markers, 9);
  });
}
