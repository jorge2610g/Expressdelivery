import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Chats como WhatsApp: los mensajes empiezan arriba y van bajando; al llenarse la
/// pantalla la lista sigue al último mensaje.
Widget _chat(int count) => MaterialApp(
      home: Scaffold(
        body: SizedBox(
          height: 400,
          child: Align(
            alignment: Alignment.topCenter,
            child: ListView.builder(
              reverse: true,
              shrinkWrap: true,
              itemCount: count,
              itemBuilder: (_, i) {
                final n = count - 1 - i;
                return SizedBox(height: 50, child: Text('m$n'));
              },
            ),
          ),
        ),
      ),
    );

void main() {
  testWidgets('few messages start at the top and go down in order', (tester) async {
    await tester.pumpWidget(_chat(3));
    final y0 = tester.getTopLeft(find.text('m0')).dy;
    final y1 = tester.getTopLeft(find.text('m1')).dy;
    final y2 = tester.getTopLeft(find.text('m2')).dy;
    expect(y0, lessThan(60));
    expect(y1, greaterThan(y0));
    expect(y2, greaterThan(y1));
  });

  testWidgets('a long chat shows the newest message at the bottom', (tester) async {
    await tester.pumpWidget(_chat(30));
    expect(find.text('m29'), findsOneWidget);
    expect(tester.getTopLeft(find.text('m29')).dy, greaterThan(300));
  });

  test('both chat lists use the top-down pattern', () {
    final src = File('lib/connected_center.dart').readAsStringSync();
    expect('alignment: Alignment.topCenter,'.allMatches(src).length, greaterThanOrEqualTo(2));
    expect('shrinkWrap: true,'.allMatches(src).length, greaterThanOrEqualTo(2));
    expect('final row = rows[rows.length - 1 - index];'.allMatches(src).length, 2);
  });

  test('chat streams ask for oldest-first (the stream default is newest-first)', () {
    final src = File('lib/connected_center.dart').readAsStringSync();
    expect(".order('created_at', ascending: true);".allMatches(src).length, 2);
    expect(src, isNot(contains(".order('created_at');")));
  });
}
