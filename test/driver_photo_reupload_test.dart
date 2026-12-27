import 'dart:io';

import 'package:expressdelivery/driver_photo_reupload_banner.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';

/// Pedir otra foto (perfil, documento o vehículo) deja al conductor sin
/// solicitudes hasta que la mande, y la app lo lleva a subirla.
void main() {
  const profile = DriverPhotoRequest(
      kind: 'profile', label: 'Foto de perfil', reason: 'No se ve tu cara');
  const vehicle = DriverPhotoRequest(kind: 'vehicle', label: 'Foto del vehículo');

  setUp(DriverPhotoReuploadBanner.reset);

  test('el texto lista todo lo pendiente y dice que no llegan solicitudes', () {
    expect(driverPhotoRequestText(const [profile]),
        'Necesitamos que vuelvas a subir: Foto de perfil\n'
        'Motivo: No se ve tu cara\n'
        'Mientras tanto no puedes recibir solicitudes.');
    final both = driverPhotoRequestText(const [profile, vehicle]);
    expect(both, contains('• Foto de perfil (No se ve tu cara)'));
    expect(both, contains('• Foto del vehículo'));
  });

  test('una línea por documento y el motivo no se repite', () {
    DriverPhotoRequest doc(String label, String reason) =>
        DriverPhotoRequest(kind: 'document', label: label, reason: reason);
    expect(
        driverPhotoRequestText([
          doc('Carnet, frente', 'Borrosa'),
          doc('Carnet, reverso', 'Borrosa'),
          doc('Carnet, selfie', 'Borrosa'),
          doc('Licencia, frente', 'Borrosa'),
        ]),
        'Necesitamos que vuelvas a subir: \n'
        '• Carnet: frente, reverso y selfie\n'
        '• Licencia: frente\n'
        'Motivo: Borrosa\n'
        'Mientras tanto no puedes recibir solicitudes.');
    final distinct = driverPhotoRequestText([
      doc('Carnet, frente', 'Borrosa'),
      doc('Carnet, reverso', 'Cortada'),
    ]);
    expect(distinct, contains('• Carnet: frente (Borrosa)'));
    expect(distinct, contains('• Carnet: reverso (Cortada)'));
  });

  test('lee la respuesta del servidor y reconoce el documento de identidad', () {
    final items = DriverPhotoRequest.listFrom([
      {'kind': 'document', 'label': 'Carnet, frente', 'slot': 'front',
        'requirement_id': 'r1', 'requirement_code': 'identity_card'},
    ]);
    expect(items.single.identity, isTrue);
    expect(items.single.requirementId, 'r1');
    expect(DriverPhotoRequest.listFrom(null), isEmpty);
  });

  testWidgets('sale la ventana sin tarjeta fija y «Subir foto» va a la primera; al mandarla avisa',
      (tester) async {
    var pending = <DriverPhotoRequest>[profile, vehicle];
    final opened = <String>[];
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: DriverPhotoReuploadBanner(
          load: () async => pending,
          approved: () async => true,
          open: (item) async {
            opened.add(item.kind);
            pending = const [];
          },
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Tienes algo pendiente'), findsOneWidget); // solo la ventana
    await tester.tap(find.text('Subir foto'));
    await tester.pumpAndSettle();
    expect(opened, ['profile']);
    expect(find.text('Tienes algo pendiente'), findsNothing);
    expect(find.text('Foto enviada. Ya puedes conectarte.'), findsOneWidget);
  });

  testWidgets('«Ahora no» cierra la ventana y no queda ninguna tarjeta', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: DriverPhotoReuploadBanner(
            load: () async => const [profile], approved: () async => false, open: (_) async {}),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ahora no'));
    await tester.pumpAndSettle();
    expect(find.text('Tienes algo pendiente'), findsNothing);
    expect(find.text('Subir foto'), findsNothing);
  });

  testWidgets('si la foto queda en revisión de una persona no promete conectarse', (tester) async {
    var pending = <DriverPhotoRequest>[profile];
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: DriverPhotoReuploadBanner(
          load: () async => pending,
          approved: () async => false,
          open: (_) async => pending = const [],
        ),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Subir foto'));
    await tester.pumpAndSettle();
    expect(find.text('Foto enviada. Ya puedes conectarte.'), findsNothing);
  });

  testWidgets('la foto del vehículo se manda sin tocar los datos', (tester) async {
    var sent = 0;
    await tester.pumpWidget(MaterialApp(
      home: DriverVehiclePhotoPage(
        reason: 'Foto borrosa',
        load: () async => {'brand': 'Honda', 'model': 'CB125', 'color': 'Negro', 'plate': 'PXKT-41', 'year': 2022},
        pick: () async => XFile('foto.jpg'),
        send: (_) async => sent++,
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Motivo: Foto borrosa'), findsOneWidget);
    expect(find.text('PXKT-41'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    await tester.tap(find.text('Tomar foto'));
    await tester.pumpAndSettle();
    expect(sent, 1);
    expect(find.text('Foto enviada.'), findsOneWidget);
  });

  test('una sola pieza en Inicio, Perfil y Documentos, y al tocar conectarse', () {
    for (final file in ['video_style_home', 'driver_profile_part', 'driver_setup', 'connected_experience']) {
      expect(File('lib/$file.dart').readAsStringSync(), contains('DriverPhotoReuploadBanner('), reason: file);
    }
    final home = File('lib/video_style_home.dart').readAsStringSync();
    expect(home, contains("e.hint == 'driver_photo_requested'"));
    expect(home, contains('await fetchDriverPhotoRequests()'));
    expect(File('lib/driver_vehicle_photo_banner.dart').existsSync(), isFalse);
  });

  test('la base desconecta, bloquea y no toca datos ni aprobación', () {
    final sql = File('supabase/migrations/20261226090000_foto_vehiculo_revision.sql').readAsStringSync();
    expect(sql, contains('create trigger a3_driver_pending_photo_guard'));
    expect(sql, contains("hint = 'driver_photo_requested'"));
    expect(sql, contains('driver_has_active_service_v1'));
    expect(sql, contains('deferrable initially deferred'));
    expect(sql, isNot(contains('set approval_status')));
    expect(sql, isNot(contains('Puedes seguir trabajando')));
    expect(sql, contains('revoke all on function public.driver_pending_photo_requests_v1(uuid) from public, anon, authenticated;'));
    expect(sql, contains("and key not like 'photo:%'"));
    final rollback = File('supabase/rollbacks/20261226090000_foto_vehiculo_revision_rollback.sql').readAsStringSync();
    expect(rollback, contains('drop trigger if exists a3_driver_pending_photo_guard'));
  });
}
