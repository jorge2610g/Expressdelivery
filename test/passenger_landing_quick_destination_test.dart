import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('quick destination entry is consumed only once', () {
    final shell = File('lib/connected_experience.dart').readAsStringSync();
    expect(shell, contains('openDestinationPickerOnStart: quickDestinationOnEntry'));
    expect(shell, contains('quickDestinationOnEntry = false;'));
  });

  test('both quick actions reuse the actual passenger destination picker', () {
    final home = File('lib/video_style_home.dart').readAsStringSync();
    expect(home, contains('openDestinationPickerOnStart'));
    expect(home, contains('unawaited(_pickDestination())'));
    expect(home, contains("title: serviceType == 'delivery'"));
    expect(home, contains("'Dirección de entrega'"));
    expect(home, contains("'¿A dónde vas?'"));
    // Do not create a parallel ride or delivery request from the landing.
    expect(home, contains('destination = result;'));
  });
}
