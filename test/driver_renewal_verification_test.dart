import 'dart:io';

import 'package:expressdelivery/driver_photo_verification.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('el aviso del servicio en curso se muestra tal cual', () {
    expect(
      driverRenewalRejection(
          'PostgrestException(message: Termina tu servicio antes de cambiar tu foto., code: P0001)'),
      'Termina tu servicio antes de cambiar tu foto.',
    );
    expect(driverRenewalRejection('otro error'), isNull);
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

  testWidgets('renovación: sigue trabajando y muestra el resultado',
      (tester) async {
    for (final (result, title) in [
      ('approved', 'Aprobada'),
      ('retry', 'Súbela de nuevo'),
      ('manual', 'En revisión'),
    ]) {
      var status = 'open';
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: DriverVerificationStatus(
            key: ValueKey(result),
            message: driverPhotoVerifyingText,
            renewal: DriverRenewalKind.photo,
            loadStatus: () async => status,
          ),
        ),
      ));
      expect(find.textContaining('Puedes seguir trabajando con tu foto actual.'),
          findsOneWidget);
      status = result;
      await tester.pump(const Duration(seconds: 3));
      await tester.pump();
      expect(find.text(title), findsOneWidget);
    }
  });

  test('el nombre y la foto del Perfil pasan por la verificación', () {
    final service =
        File('lib/services/express_service.dart').readAsStringSync();
    expect(service, contains("body: {'name_change': (row as Map)['id']}"));
    expect(service, contains("'start_my_driver_photo_renewal_v1'"));
    final edge = File('supabase/functions/document-review-run/index.ts')
        .readAsStringSync();
    expect(edge, contains('driver_name_change_candidate_v1'));
    expect(edge, contains("nameFingerprints(nameTokens(name, '')"));
  });

  test('contrato: la renovación no afloja la aprobación', () {
    final sql = File(
      'supabase/migrations/20261226050000_driver_renewal_auto_verification.sql',
    ).readAsStringSync();
    expect(sql, contains('Termina tu servicio antes de cambiar tu foto.'));
    expect(sql, contains("new.approval_status := 'suspended'"));
    expect(sql, contains('if v_prof.manual_review_required then'));
    expect(sql, contains("driver_auto_approval_mode_v1(p_driver) is distinct from 'real'"));
    expect(sql, isNot(contains('feature_switch_scoped_keys_v1')));
    expect(sql, isNot(contains('update public.app_settings')));
    expect(sql, contains('enable row level security'));
    expect(sql,
        contains('revoke all on table public.driver_renewals from public, anon, authenticated;'));
    expect(sql, contains('perform public.driver_renewal_expire_v1();'));
    final apply = sql.substring(
        sql.indexOf('function public.driver_renewal_apply_v1'),
        sql.indexOf('function public.driver_renewal_retry_v1'));
    expect(apply, isNot(contains('set approval_status')));
    final setup = File('lib/driver_setup.dart').readAsStringSync();
    expect(setup, contains('driverPhotoVerifyingText'));
    // Registro, documentos corregidos y foto de perfil: los tres envíos piden la revisión.
    expect('kickDocumentReview();'.allMatches(setup).length, 3);
  });
}
