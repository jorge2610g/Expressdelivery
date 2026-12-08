import 'dart:io';

import 'package:expressdelivery/passenger_identity.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _Fake implements PassengerIdentityActions {
  _Fake(this.states, {this.submit = PassengerIdentitySubmitStatus.sent});
  final List<PassengerIdentityState> states;
  final PassengerIdentitySubmitStatus submit;
  int fetched = 0;
  int submitted = 0;

  @override
  Future<PassengerIdentityState> fetchState() async {
    final i = fetched < states.length ? fetched : states.length - 1;
    fetched++;
    return states[i];
  }

  @override
  Future<PassengerIdentitySubmitResult> submitIdentity(
    BuildContext context,
  ) async {
    submitted++;
    return PassengerIdentitySubmitResult(submit);
  }

  @override
  Future<bool?> submitSelfie(BuildContext context) async => true;
}

PassengerIdentityState _s(Map<String, dynamic> json) =>
    PassengerIdentityState.fromJson({'enabled': true, ...json});

Future<bool?> _open(
  WidgetTester tester,
  _Fake fake,
  PassengerIdentityState initial, {
  Duration poll = const Duration(milliseconds: 100),
}) async {
  bool? result;
  var closed = false;
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              result = await showModalBottomSheet<bool>(
                context: context,
                isScrollControlled: true,
                builder: (_) => PassengerIdentityGateSheet(
                  service: fake,
                  initial: initial,
                  pollInterval: poll,
                  now: () => DateTime(2026, 12, 7, 12),
                ),
              );
              closed = true;
            },
            child: const Text('abrir'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('abrir'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  addTearDown(() => closed);
  return result;
}

void main() {
  test('el servidor informa motivo, intentos y bloqueo', () {
    final state = _s({
      'status': 'retry',
      'needs_identity': true,
      'reasons': ['not_bolivian'],
      'attempts_left': 2,
      'max_attempts': 3,
      'locked_until': '2026-12-08T22:20:00Z',
    });
    expect(state.attemptsLeft, 2);
    expect(state.maxAttempts, 3);
    expect(state.lockedUntil, isNotNull);
    expect(
      passengerIdentityReasonText(state.reasons),
      'El carnet no es boliviano',
    );
    expect(passengerIdentityReasonText(['expired']), 'El carnet está vencido');
    expect(
      passengerIdentityReasonText(['otra']),
      'No pudimos leer bien tu documento',
    );
    // Un servidor viejo no manda los campos nuevos y no rompe nada.
    final old = PassengerIdentityState.fromJson({
      'enabled': true,
      'needs_identity': true,
    });
    expect(old.attemptsLeft, isNull);
    expect(old.status, 'none');
  });

  test('texto de la hora del bloqueo', () {
    final now = DateTime(2026, 12, 7, 12);
    expect(
      passengerIdentityLockText(DateTime(2026, 12, 8, 18, 20), now),
      'Podrás volver a probar mañana a las 18:20.',
    );
    expect(
      passengerIdentityLockText(DateTime(2026, 12, 7, 18, 5), now),
      'Podrás volver a probar hoy a las 18:05.',
    );
  });

  testWidgets('verificando y luego verificado: continúa al viaje', (
    tester,
  ) async {
    final fake = _Fake([
      _s({'status': 'pending', 'needs_identity': false, 'check_pending': true}),
      _s({'status': 'approved', 'verified': true}),
    ])..fetched = 1;
    await _open(
      tester,
      fake,
      fake.states.first,
      poll: const Duration(seconds: 1),
    );
    expect(find.text('Estamos verificando tu documento'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1100));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Documento verificado exitosamente'), findsOneWidget);
    expect(
      find.byKey(const Key('passenger-identity-continue')),
      findsOneWidget,
    );
  });

  testWidgets('falla: muestra el motivo y los intentos que quedan', (
    tester,
  ) async {
    final fake = _Fake([
      _s({
        'status': 'retry',
        'needs_identity': true,
        'reasons': ['not_bolivian'],
        'attempts_left': 2,
        'max_attempts': 3,
      }),
    ]);
    await _open(tester, fake, fake.states.first);
    expect(find.text('No pudimos verificar tu documento'), findsOneWidget);
    expect(find.text('Motivo: El carnet no es boliviano'), findsOneWidget);
    expect(find.text('Te quedan 2 de 3 intentos'), findsOneWidget);
    expect(find.byKey(const Key('passenger-identity-retry')), findsOneWidget);
  });

  testWidgets('sin intentos: pide esperar 24 horas', (tester) async {
    final fake = _Fake([
      _s({
        'status': 'retry',
        'needs_identity': true,
        'attempts_left': 0,
        'max_attempts': 3,
        'locked_until': DateTime(2026, 12, 8, 18, 20).toUtc().toIso8601String(),
      }),
    ]);
    await _open(tester, fake, fake.states.first);
    expect(find.text('Llegaste al límite de intentos'), findsOneWidget);
    expect(find.text('Intenta de nuevo en 24 horas.'), findsOneWidget);
    expect(find.byKey(const Key('passenger-identity-retry')), findsNothing);
  });

  testWidgets(
    'no hay revisión de administrador: un caso dudoso es un intento fallido',
    (tester) async {
      final fake = _Fake([
        _s({
          'status': 'manual_review',
          'needs_identity': false,
          'reasons': ['face_mismatch'],
          'attempts_left': 2,
          'max_attempts': 3,
        }),
      ]);
      await _open(tester, fake, fake.states.first);
      expect(find.text('Tu documento está en revisión'), findsNothing);
      expect(find.text('No pudimos verificar tu documento'), findsOneWidget);
      expect(
        find.text('Motivo: La cara de tu selfie no coincide con el carnet'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('passenger-identity-retry')), findsOneWidget);
    },
  );

  testWidgets('primera vez: pide aceptar y al enviar queda verificando', (
    tester,
  ) async {
    final fake = _Fake([
      _s({'status': 'none', 'needs_identity': true}),
      _s({'status': 'pending', 'check_pending': true}),
    ])..fetched = 1;
    await _open(
      tester,
      fake,
      fake.states.first,
      poll: const Duration(seconds: 30),
    );
    expect(find.byKey(const Key('passenger-identity-consent')), findsOneWidget);
    await tester.tap(find.text('Aceptar y continuar'));
    await tester.pump();
    expect(fake.submitted, 1);
    expect(find.text('Estamos verificando tu documento'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  test(
    'el candado del servidor y los 3 intentos están en la migración nueva',
    () {
      final sql = File(
        'supabase/migrations/20261207230000_passenger_identity_blocking.sql',
      ).readAsStringSync();
      expect(sql, contains("v_max constant integer := 3"));
      expect(sql, contains("interval '24 hours'"));
      expect(sql, contains("hint = 'passenger_identity_required'"));
      expect(sql, contains('create trigger a2_passenger_identity_guard'));
      expect(sql, contains('coalesce(new.merchant_courier, false)'));
      final noReview = File(
        'supabase/migrations/20261207240000_passenger_identity_no_manual_review.sql',
      ).readAsStringSync();
      expect(noReview, contains("new.status := 'retry'"));
      expect(
        noReview,
        contains('create trigger a0_passenger_identity_no_manual_review'),
      );
      expect(
        sql,
        contains('passenger_identity_enabled_for_v1(new.passenger_id)'),
      );
      expect(
        RegExp(r'add column.*enabled', caseSensitive: false).hasMatch(sql),
        isFalse,
      );
    },
  );

  test('mensaje claro cuando no se ve la cara del carnet', () {
    expect(
      passengerIdentityReasonText(['face_unavailable']),
      contains('buena luz'),
    );
  });
}
