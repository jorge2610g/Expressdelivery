import 'package:expressdelivery/driver_battery_notice.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('el aviso explica los pasos y ofrece abrir los ajustes', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () => showDriverBatteryNoticeDialog(context),
          child: const Text('abrir'),
        ),
      ),
    ));
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    expect(find.text('Que tu ubicación no se congele'), findsOneWidget);
    expect(find.textContaining('Sin restricciones'), findsOneWidget);
    expect(find.textContaining('Permitir siempre'), findsOneWidget);
    expect(find.text('Abrir ajustes de Express'), findsOneWidget);
    expect(find.text('Más tarde'), findsOneWidget);
  });
}
