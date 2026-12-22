import 'dart:io';

import 'package:expressdelivery/benefits_service.dart';
import 'package:expressdelivery/driver_benefits_pages.dart';
import 'package:expressdelivery/driver_permissions_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _reto(String id, String name,
        {bool enrolled = false, int done = 0, String audience = 'drivers'}) =>
    {
      'id': id,
      'type': 'driver_challenge',
      'name': name,
      'description': 'Descripción de $name',
      'currency': 'CLP',
      'config': {
        'audience': audience,
        'exclusive': true,
        'period': 'weekly',
        'trip_goal': 25,
        'value': 6000,
        'reward_type': 'wallet',
      },
      'challenge': {'goal': 25, 'enrolled': enrolled, 'completed_trips': done},
    };

class _Fake extends BenefitsService {
  _Fake(this.items, {this.referral = const {}, this.history = const []});
  final List<Map<String, dynamic>> items;
  final Map<String, dynamic> referral;
  final List<Map<String, dynamic>> history;
  String? joined;
  String? applied;

  @override
  Future<Map<String, dynamic>> overview({String? role}) async => {
        'currency': 'CLP',
        'history': history,
        'items': [
          for (final item in items)
            item['id'] == joined
                ? {
                    ...item,
                    'challenge': {
                      'goal': 25,
                      'enrolled': true,
                      'completed_trips': 0,
                    },
                  }
                : item,
        ],
      };

  @override
  Future<Map<String, dynamic>> joinDriverChallenge(String programId) async {
    joined = programId;
    return {};
  }

  @override
  Future<Map<String, dynamic>> driverReferralStatus() async => referral;

  @override
  Future<Map<String, dynamic>> applyDriverReferralCode(String code) async {
    applied = code;
    return {};
  }
}

Future<void> _open(WidgetTester tester, Widget page) async {
  tester.view.physicalSize = const Size(420, 1200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(home: page));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('el reto explica todo antes de inscribirse', (tester) async {
    final service = _Fake([
      _reto('a', 'Reto A'),
      _reto('p', 'Solo pasajeros', audience: 'passengers'),
    ]);
    await _open(tester, DriverChallengesPage(service: service));
    expect(find.text('Solo pasajeros'), findsNothing);

    await tester.tap(find.text('Reto A'));
    await tester.pumpAndSettle();
    expect(service.joined, isNull);
    for (final text in [
      'Descripción de Reto A',
      '25 viajes',
      'Semanal',
      r'Bono $ 6.000',
      'Solo cuentan los viajes con precio fijo',
    ]) {
      expect(find.text(text), findsWidgets, reason: text);
    }

    await tester.tap(find.text('Inscribirme'));
    await tester.pumpAndSettle();
    expect(service.joined, 'a');
    expect(find.text('Inscrito'), findsOneWidget);
    expect(find.text('0 de 25 viajes'), findsOneWidget);
  });

  testWidgets('con un reto exclusivo en curso no deja entrar en otro',
      (tester) async {
    final service = _Fake([
      _reto('a', 'Reto A', enrolled: true, done: 12),
      _reto('b', 'Reto B'),
    ]);
    await _open(tester, DriverChallengesPage(service: service));
    await tester.tap(find.text('Reto B'));
    await tester.pumpAndSettle();
    expect(find.text('Ya estás inscrito en otro reto'), findsOneWidget);
    await tester.tap(find.text('Inscribirme'));
    await tester.pumpAndSettle();
    expect(service.joined, isNull);

    await tester.tap(find.text('Ahora no'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mis retos'));
    await tester.pumpAndSettle();
    expect(find.text('12 de 25 viajes'), findsOneWidget);
    expect(find.text('Faltan 13 viajes para completar.'), findsOneWidget);
  });

  testWidgets('referidos: código, invitador e historial en español',
      (tester) async {
    final service = _Fake(const [], referral: const {
      'eligible': true,
      'program_active': true,
      'program_type': 'referral',
      'min_paid_trips': 10,
      'code': 'DIEGO4',
      'referrals': 3,
      'credited_total': 9000,
      'currency': 'CLP',
    }, history: const [
      {'benefit_type': 'ride_coupon', 'state': 'pending_review', 'amount': 500},
    ]);
    await _open(tester, DriverReferralsPage(service: service));
    expect(find.text('DIEGO4'), findsOneWidget);
    expect(find.textContaining('complete 10 viajes pagados'), findsOneWidget);
    expect(find.text('Cupón de un viaje'), findsOneWidget);
    expect(find.text('En revisión'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'ana1');
    await tester.tap(find.text('Registrar invitador'));
    await tester.pumpAndSettle();
    expect(service.applied, 'ana1');
  });

  testWidgets('sin programa no se muestra código ni invitador', (tester) async {
    await _open(
      tester,
      DriverReferralsPage(
        service: _Fake(const [], referral: const {
          'eligible': true,
          'program_active': false,
          'code': 'DIEGO4',
        }),
      ),
    );
    expect(find.text('DIEGO4'), findsNothing);
    expect(find.text('Registrar invitador'), findsNothing);
  });

  testWidgets('la prueba del teléfono guarda la respuesta', (tester) async {
    final calls = <(String, Map<String, dynamic>?)>[];
    await _open(
      tester,
      Scaffold(
        body: DriverPhoneTest(call: (fn, params) async {
          calls.add((fn, params));
          return {'test_id': 't1'};
        }),
      ),
    );
    await tester.tap(find.text('Enviar aviso de prueba'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('No me llegó o no sonó'));
    await tester.pumpAndSettle();
    expect(calls.map((c) => c.$1),
        ['driver_phone_test_start_v1', 'driver_phone_test_answer_v1']);
    expect(calls.last.$2, {'p_test_id': 't1', 'p_heard': false});
    expect(find.textContaining('ahorro de batería'), findsOneWidget);
  });

  test('Centro Express conserva avisos, chat y calificaciones', () {
    final src = File('lib/connected_center.dart').readAsStringSync();
    for (final part in [
      "(0, 'Avisos')",
      "(1, 'Chat')",
      "(2, 'Calificaciones')",
      'showDriverRatingSheet(',
      'openId: _opened ? null : widget.openAvisoId',
    ]) {
      expect(src, contains(part));
    }
  });
}
