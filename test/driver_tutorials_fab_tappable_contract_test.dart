import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final source = File('lib/video_style_home.dart').readAsStringSync();

  test('la caja superior del conductor contiene el botón Tutoriales para que reciba toques', () {
    expect(source, contains('final showTutorialsFab =\n                          !hasActiveDriverService && driverPopupJob == null;'));
    expect(source, contains('showTutorialsFab ? 124.0 : 0.0'));
    expect(source, contains('if (showTutorialsFab)\n                              Positioned(\n                                right: 0,\n                                top: 64,\n                                child: DriverTutorialsFab('));
    expect(source, isNot(contains('height: showMotoMode ? 108 : 72,')));
  });
}
