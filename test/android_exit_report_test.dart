import 'dart:io';

import 'package:expressdelivery/android_exit_report.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('express/floating_offers');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    messenger.setMockMethodCallHandler(channel, null);
  });

  test('en Android pide los cierres una vez y no falla con ninguno', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final calls = <String>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      return [
        {'reason': 'crash_native', 'atMillis': 1, 'stack': 'signal: SIGABRT'},
        {'reason': 'user_requested', 'atMillis': 2, 'stack': null},
      ];
    });
    await reportAndroidExits();
    expect(calls, ['takeLastExits']);
  });

  test('fuera de Android no hace nada', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    messenger.setMockMethodCallHandler(
        channel, (call) async => fail('no debe llamarse'));
    await reportAndroidExits();
  });

  test('lo registran pasajero y conductor, y el teclado se suelta antes de confirmar', () {
    final home = File('lib/video_style_home.dart').readAsStringSync();
    expect('unawaited(reportAndroidExits());'.allMatches(home).length, 2);
    final body = home.indexOf('Future<void> _createServiceBody()');
    final unfocus = home.indexOf('primaryFocus?.unfocus()', body);
    final confirm = home.indexOf('builder: (_) => PickupConfirmationPage(', body);
    expect(unfocus, greaterThan(body));
    expect(unfocus, lessThan(confirm));
  });
}
