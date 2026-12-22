import 'package:expressdelivery/driver_home_pieces.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _app(Widget child, {bool still = false}) => MaterialApp(
  home: MediaQuery(
    data: MediaQueryData(disableAnimations: still),
    child: Scaffold(
      body: Center(child: SizedBox(width: 366, child: child)),
    ),
  ),
);

void main() {
  testWidgets('se mueve sin cambiar de tamaño y abre las solicitudes', (
    tester,
  ) async {
    var taps = 0;
    await tester.pumpWidget(_app(DriverSearchingCard(onTap: () => taps++)));
    final size = tester.getSize(find.byType(DriverSearchingCard));
    expect(size.height, inInclusiveRange(56, 72));
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 170));
      expect(tester.getSize(find.byType(DriverSearchingCard)), size);
    }
    expect(tester.hasRunningAnimations, isTrue);
    expect(find.bySemanticsLabel(RegExp('Buscando viajes')), findsOneWidget);
    await tester.tap(find.byType(DriverSearchingCard));
    expect(taps, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('con «reducir movimiento» queda quieta', (tester) async {
    await tester.pumpWidget(_app(const DriverSearchingCard(), still: true));
    await tester.pumpAndSettle();
    expect(tester.hasRunningAnimations, isFalse);
  });
}
