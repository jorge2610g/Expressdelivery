import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:expressdelivery/trip_payment_qr.dart';

final Uint8List _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
);

void main() {
  test('detecta el tipo de archivo del QR', () {
    expect(tripQrFileType(_png).ext, 'png');
    expect(tripQrFileType(Uint8List.fromList([0xFF, 0xD8, 1])).ext, 'jpg');
  });

  testWidgets('hoja del QR amplía, reduce y descarga', (tester) async {
    var downloaded = 0;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: TripPaymentQrSheet(
          bytes: _png,
          driverName: 'Conductor Prueba',
          vehicleLine: 'Toyota · 123ABC',
          amountText: 'Bs 20',
          onDownload: (_, __) async => downloaded++,
        ),
      ),
    ));
    expect(find.text('Pagar a'), findsOneWidget);
    expect(find.text('Ampliar QR'), findsOneWidget);
    await tester.tap(find.text('Ampliar QR'));
    await tester.pump();
    expect(find.text('Reducir'), findsOneWidget);
    expect(find.text('Pagar a'), findsNothing);
    // En la hoja ampliada el contenido se desplaza: se baja hasta el botón.
    await tester.ensureVisible(find.text('Descargar'));
    await tester.pump();
    await tester.tap(find.text('Descargar'));
    await tester.pump();
    expect(downloaded, 1);
  });
}
