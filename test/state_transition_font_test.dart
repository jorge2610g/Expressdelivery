import 'dart:async';

import 'package:expressdelivery/video_style_home.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('el aviso «Aceptando tarifa…» usa la letra de la app', (tester) async {
    late BuildContext context;
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(fontFamily: 'LetraExpress'),
      home: Scaffold(body: Builder(builder: (c) {
        context = c;
        return const SizedBox();
      })),
    ));
    final server = Completer<void>();
    final done = runExpressStateTransition<void>(
      context,
      processingTitle: 'Aceptando tarifa…',
      processingSubtitle: 'Enviando tu confirmación al pasajero.',
      successTitle: 'Tarifa aceptada',
      eventName: 'TEST',
      action: () => server.future,
    );
    await tester.pump(const Duration(milliseconds: 300));
    for (final text in [
      'Aceptando tarifa…',
      'Enviando tu confirmación al pasajero.',
    ]) {
      final style = tester
          .widget<RichText>(find.descendant(
              of: find.text(text), matching: find.byType(RichText)))
          .text
          .style!;
      expect(style.fontFamily, 'LetraExpress', reason: text);
      expect(style.decoration, isNot(TextDecoration.underline), reason: text);
    }
    server.complete();
    await tester.pump(const Duration(milliseconds: 300));
    await done;
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Tarifa aceptada'), findsNothing);
  });
}
