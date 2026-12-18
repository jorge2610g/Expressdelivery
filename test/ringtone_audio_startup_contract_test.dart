import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('el timbre de llamadas no cambia el audio del teléfono al iniciar', () {
    final src = File(
      'third_party/zego_uikit_prebuilt_call/lib/src/invitation/notification/notification_ring.dart',
    ).readAsStringSync();
    final start = src.indexOf('  void init({');
    final end = src.indexOf('  bool isZero(', start);
    expect(start, greaterThan(0));
    expect(end, greaterThan(start));
    final init = src.substring(start, end);
    expect(init, isNot(contains('_setGlobalAudioContext')));
    expect(init, isNot(contains('AudioPlayer.global')));
    // El timbre sigue fijando su contexto al sonar.
    final ring = src.substring(src.indexOf('Future<void> startRing('));
    expect(ring, contains('_setAudioPlayerContext(targetContext, targetType)'));
  });
}
