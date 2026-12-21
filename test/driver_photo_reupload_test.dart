import 'dart:io';

import 'package:expressdelivery/driver_photo_reupload_banner.dart';
import 'package:expressdelivery/services/express_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Conductores con foto de perfil reemplazada deben volver a cargarla.
void main() {
  late String banner;
  late String account;
  late String migration;

  setUpAll(() {
    banner = File('lib/driver_photo_reupload_banner.dart').readAsStringSync();
    account = File('lib/express_account_pages.dart').readAsStringSync();
    migration = File(
      'supabase/migrations/20261118110000_driver_profile_photo_reupload_flag.sql',
    ).readAsStringSync();
  });

  test('el aviso lee la marca con la RPC y abre el paso de foto de perfil', () {
    expect(banner, contains("'my_driver_profile_photo_reupload_required'"));
    expect(banner, contains("focusSection: 'profile'"));
    expect(banner, contains('editExisting: true'));
    expect(banner, contains('Tu foto de perfil fue rechazada'));
    expect(banner, contains('El administrador la revisará antes de que puedas volver a ponerte en línea.'));
    expect(banner, contains('if (!_required) return const SizedBox.shrink();'));
  });

  test('el aviso aparece en Cuenta solo para conductores', () {
    // La cuenta real del conductor es ExpressProfileHubPage
    // (express_account_pages.dart). La página de perfil antigua de
    // connected_experience.dart nunca se abría y se borró.
    expect(account, contains("import 'driver_photo_reupload_banner.dart';"));
    expect(
      account,
      contains('if (widget.driver)\n                DriverPhotoReuploadBanner(\n'
          "                  key: ValueKey('photo-rejected-\$refresh'),\n"
          '                  service: widget.service,'),
    );
  });

  test('el aviso lee el rechazo que guarda el panel, no solo la marca antigua', () {
    expect(banner, contains("'driver_kyc_bolivia_review_state'"));
    expect(banner, contains("'my_driver_onboarding_state'"));
    expect(banner, contains('driverFaceReviewState('));
  });

  group('driverPhotoRejectionFrom', () {
    const path = 'drivers/u1/profile/foto.jpg';

    test('rechazo de la foto facial desde el panel muestra el aviso y el motivo', () {
      final r = driverPhotoRejectionFrom(
        manualKyc: {
          'review_parts': {
            'selfie': {'path': 'x', 'status': 'rejected', 'reason': 'Foto borrosa'},
          },
        },
        currentProfilePath: path,
      );
      expect(r.rejected, isTrue);
      expect(r.reason, 'Foto borrosa');
    });

    test('rechazo de la foto de perfil actual muestra el aviso', () {
      final r = driverPhotoRejectionFrom(
        manualKyc: {
          'review_parts': {
            'selfie': {'path': 'x', 'status': 'approved'},
            'profile': {'path': path, 'status': 'rejected', 'reason': 'Con lentes'},
          },
        },
        currentProfilePath: path,
      );
      expect(r.rejected, isTrue);
      expect(r.reason, 'Con lentes');
    });

    test('un rechazo de una foto anterior no cuenta si ya subió otra', () {
      final r = driverPhotoRejectionFrom(
        manualKyc: {
          'review_parts': {
            'selfie': {'path': 'x', 'status': 'pending'},
            'profile': {'path': 'drivers/u1/profile/vieja.jpg', 'status': 'rejected'},
          },
        },
        currentProfilePath: path,
      );
      expect(r.rejected, isFalse);
    });

    test('foto en revisión o aprobada no muestra aviso', () {
      for (final status in ['pending', 'approved']) {
        final r = driverPhotoRejectionFrom(
          manualKyc: {
            'review_parts': {
              'selfie': {'path': 'x', 'status': status},
              'profile': {'path': path, 'status': status},
            },
          },
          currentProfilePath: path,
        );
        expect(r.rejected, isFalse, reason: status);
      }
    });

    test('sin datos de revisión solo cuenta la marca antigua', () {
      expect(driverPhotoRejectionFrom().rejected, isFalse);
      expect(driverPhotoRejectionFrom(legacyFlag: true).rejected, isTrue);
    });
  });

  testWidgets('el aviso se ve con el motivo cuando la foto está rechazada', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: DriverPhotoReuploadBanner(
          service: ExpressService(),
          loader: () async =>
              const DriverPhotoRejection(rejected: true, reason: 'Foto borrosa'),
        ),
      ),
    ));
    await tester.pump();
    expect(find.text('Tu foto de perfil fue rechazada'), findsOneWidget);
    expect(find.text('Motivo: Foto borrosa'), findsOneWidget);
    expect(find.text('Subir foto'), findsOneWidget);
  });

  testWidgets('sin rechazo el aviso no ocupa espacio', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: DriverPhotoReuploadBanner(
          service: ExpressService(),
          loader: () async => const DriverPhotoRejection(),
        ),
      ),
    ));
    await tester.pump();
    expect(find.byKey(const Key('driver-photo-rejected-banner')), findsNothing);
  });

  test('la base marca a los afectados y limpia la marca al subir una foto nueva', () {
    expect(migration, contains('add column if not exists profile_photo_reupload_required'));
    expect(migration, contains("where profile_photo_path like '%/documents/%'"));
    expect(migration, contains('driver_profile_photo_reupload_clear'));
    expect(migration, contains("new.profile_photo_path not like '%/documents/%'"));
    expect(migration, contains('revoke execute on function public.my_driver_profile_photo_reupload_required() from public, anon;'));
    expect(migration, isNot(contains('drop table')));
  });
}
