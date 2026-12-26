import 'package:expressdelivery/driver_page_kit.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('el título de una pestaña conserva su margen al volver', (
    tester,
  ) async {
    final revision = ValueNotifier(0);
    await tester.pumpWidget(
      MaterialApp(
        home: ValueListenableBuilder(
          valueListenable: revision,
          builder: (_, n, __) =>
              DriverPage(title: 'Billetera', children: [Text('$n')]),
        ),
      ),
    );
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    navigator.push(MaterialPageRoute<void>(builder: (_) => const Scaffold()));
    await tester.pumpAndSettle();
    // La billetera se actualiza mientras hay otra página encima.
    revision.value++;
    await tester.pump();
    navigator.pop();
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('Billetera')).dx, 18);
  });
}
