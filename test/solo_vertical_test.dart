import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('la app arranca y se queda en vertical', () {
    final main = File('lib/mobile_main.dart').readAsStringSync();
    expect(main, contains('[DeviceOrientation.portraitUp]'));
    final branding =
        File('.github/scripts/prepare_android_branding.py').readAsStringSync();
    expect(branding, contains('android:screenOrientation="portrait"'));
    final lock =
        File('.github/scripts/apply_floating_overlay.py').readAsStringSync();
    expect(lock, contains('android:screenOrientation="portrait"'));
  });

  test('al cerrar el video de tutoriales vuelve a vertical', () {
    final src = File('lib/driver_tutorials_page.dart').readAsStringSync();
    expect(src, isNot(contains('setPreferredOrientations(<DeviceOrientation>[])')));
  });
}
