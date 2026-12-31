import 'dart:io';

import 'package:expressdelivery/cancellation_fee_confirmation.dart';
import 'package:expressdelivery/services/express_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _QuotedCancellationService extends ExpressService {
  _QuotedCancellationService(this.quote);

  final Map<String, dynamic> quote;

  @override
  Future<Map<String, dynamic>> cancellationFeeQuoteForRideRequest(
    String rideRequestId,
  ) async =>
      quote;

  @override
  Future<Map<String, dynamic>> cancellationFeeQuote(String tripId) async =>
      quote;
}

Future<num?> _openPassengerCancellationQuote(
  WidgetTester tester,
  Map<String, dynamic> quote,
) async {
  num? result;
  final service = _QuotedCancellationService(quote);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => FilledButton(
            onPressed: () async {
              result = await confirmRideRequestCancellationFee(
                context,
                service,
                'ride-request-test',
              );
            },
            child: const Text('Cancelar viaje'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Cancelar viaje'));
  await tester.pumpAndSettle();
  return result;
}

Future<num?> _openDriverCancellationQuote(
  WidgetTester tester,
  Map<String, dynamic> quote,
) async {
  num? result;
  final service = _QuotedCancellationService(quote);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => FilledButton(
            onPressed: () async {
              result = await confirmTripCancellationFee(
                context,
                service,
                'trip-test',
              );
            },
            child: const Text('Cancelar viaje'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Cancelar viaje'));
  await tester.pumpAndSettle();
  return result;
}

void main() {
  testWidgets('antes de 5 minutos el pasajero ve el cobro y cuánto falta para cancelar gratis',
      (tester) async {
    await _openPassengerCancellationQuote(tester, {
      'fee': 2,
      'currency': 'BOB',
      'role': 'passenger',
      'grace_seconds': 211,
    });

    expect(find.text('Cancelar con cobro'), findsOneWidget);
    expect(
      find.text(
        'El conductor ya aceptó el viaje. Se registrará una deuda de BOB 2. '
        'Si esperas 3:31 más, puedes cancelar gratis. ¿Quieres continuar?',
      ),
      findsOneWidget,
    );
    expect(find.text('Seguir esperando'), findsOneWidget);
    expect(find.text('Cancelar y aceptar el cobro'), findsOneWidget);
  });

  testWidgets('pasados los 5 minutos, o sin tarifa, cancela gratis sin aviso',
      (tester) async {
    final result = await _openPassengerCancellationQuote(tester, {
      'fee': 0,
      'currency': 'BOB',
      'role': 'passenger',
      'grace_seconds': 0,
    });
    expect(result, 0);
    expect(find.byType(AlertDialog), findsNothing);
  });

  test('se cobra antes de los 5 minutos, no después', () {
    final sql = File(
      'supabase/migrations/20270228000000_cancelar_gratis_despues_de_5_minutos.sql',
    ).readAsStringSync();
    expect(sql, contains('now() < public.passenger_cancellation_free_at_v1('));
    expect(sql, contains("interval '5 minutes'"));
    expect(sql, contains('from public, anon, authenticated'));
  });

  testWidgets('driver sees their five-minute grace countdown', (tester) async {
    await _openDriverCancellationQuote(tester, {
      'fee': 500,
      'currency': 'CLP',
      'role': 'driver',
      'grace_seconds': 120,
    });

    expect(find.text('Cancelar con cobro'), findsOneWidget);
    expect(find.textContaining('Quedan 2:00'), findsOneWidget);
    expect(find.textContaining('El conductor ya aceptó el viaje.'), findsNothing);
  });
}
