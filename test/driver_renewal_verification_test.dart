import 'dart:io';

import 'package:expressdelivery/driver_photo_verification.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('el aviso del servicio en curso se muestra tal cual', () {
    expect(
      driverActiveServiceMessage(
          'PostgrestException(message: Termina tu servicio antes de cambiar tu foto., code: P0001)'),
      'Termina tu servicio antes de cambiar tu foto.',
    );
    expect(driverActiveServiceMessage('otro error'), isNull);
    expect(driverAutoVerification({'auto_verification': true}), isTrue);
    expect(driverAutoVerification({'ok': true}), isFalse);
  });

  testWidgets('se refresca sola y avisa al aprobarse', (tester) async {
    var status = 'pending';
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: DriverVerificationStatus(
          message: driverPhotoVerifyingText,
          loadStatus: () async => status,
        ),
      ),
    ));
    expect(
        find.text(
            'Estamos verificando tu foto. Suele tardar menos de un minuto.'),
        findsOneWidget);
    status = 'approved';
    await tester.pump(const Duration(seconds: 3));
    await tester.pump();
    expect(find.text('Ya puedes ponerte en línea.'), findsOneWidget);
  });

  testWidgets('si tarda, dice que sigue en revisión', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: DriverVerificationStatus(
          message: driverPhotoVerifyingText,
          loadStatus: () async => 'pending',
          limit: const Duration(seconds: 6),
        ),
      ),
    ));
    await tester.pump(const Duration(seconds: 3));
    await tester.pump(const Duration(seconds: 3));
    await tester.pump();
    expect(find.text('Sigue en revisión'), findsOneWidget);
  });

  test('contrato: la renovación no afloja la aprobación', () {
    final sql = File(
      'supabase/migrations/20261226020000_driver_renewal_auto_verification.sql',
    ).readAsStringSync();
    expect(sql, contains('Termina tu servicio antes de cambiar tu foto.'));
    expect(sql, contains("new.approval_status := 'suspended'"));
    expect(sql, contains('if v_prof.manual_review_required then'));
    expect(sql, contains("driver_auto_approval_mode_v1(p_driver) is distinct from 'real'"));
    expect(sql, isNot(contains('feature_switch_scoped_keys_v1')));
    expect(sql, isNot(contains('update public.app_settings')));
    final setup = File('lib/driver_setup.dart').readAsStringSync();
    expect(setup, contains('driverPhotoVerifyingText'));
    expect('kickDocumentReview();'.allMatches(setup).length, 4);
  });
}
