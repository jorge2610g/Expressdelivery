import 'dart:convert';

import 'package:expressdelivery/trip_receipt.dart';
import 'package:flutter_test/flutter_test.dart';

TripReceiptData _data({String? driver = 'Conductor Prueba'}) =>
    buildTripReceiptData(
      code: '1F6FE713',
      passengerName: 'Pasajero prueba',
      dateText: '05/12/2026 · 21:59',
      serviceLabel: 'Viaje Express',
      driverName: driver,
      origin: 'Arturo Pérez Canto 2063, Iquique',
      destination: 'Obispo Labbé 961, Iquique',
      distanceKm: 2.62,
      durationMinutes: 9,
      fareText: 'CLP 1.421',
      paymentMethod: 'Efectivo',
      totalText: 'CLP 1.421',
      accountEmail: 'pasajero@example.com',
    );

void main() {
  test('arma los datos del recibo sin inventar nada', () {
    final d = _data();
    expect(d.dateText, '05/12/2026 21:59');
    expect(d.distanceAndDuration, '2,6 km · 9 min');
    expect(d.fileName, 'Recibo-Express-1F6FE713.pdf');
    expect(d.accountEmail, 'pasajero@example.com');
    expect(d.summaryText, contains('Monto total: CLP 1.421'));

    final sparse = buildTripReceiptData(
      code: 'ABC',
      passengerName: '  ',
      dateText: '—',
      serviceLabel: 'Viaje Express',
      driverName: null,
      origin: 'A',
      destination: 'B',
      distanceKm: null,
      durationMinutes: null,
      fareText: 'Bs 10',
      paymentMethod: 'Efectivo',
      totalText: 'Bs 10',
      accountEmail: null,
    );
    expect(sparse.passengerName, 'Pasajero Express');
    expect(sparse.driverName, isNull);
    expect(sparse.distanceAndDuration, isNull);
    expect(sparse.accountEmail, isNull);
    expect(sparse.summaryText, isNot(contains('Conductor:')));
  });

  test('genera un PDF válido', () async {
    final bytes = await buildTripReceiptPdf(_data());
    expect(ascii.decode(bytes.sublist(0, 4)), '%PDF');
    expect(bytes.length, greaterThan(1000));
    final sinConductor = await buildTripReceiptPdf(_data(driver: null));
    expect(ascii.decode(sinConductor.sublist(0, 4)), '%PDF');
  });
}
