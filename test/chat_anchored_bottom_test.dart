import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Los chats se anclan abajo: el mensaje nuevo aparece al final, a la vista.
void main() {
  test('support and trip chats are bottom-anchored with the newest message last', () {
    final src = File('lib/connected_center.dart').readAsStringSync();
    expect('reverse: true,'.allMatches(src).length, greaterThanOrEqualTo(2));
    expect('final row = rows[rows.length - 1 - index];'.allMatches(src).length, 2);
  });
}
