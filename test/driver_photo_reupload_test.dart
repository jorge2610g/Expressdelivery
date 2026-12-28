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

  List<(String, List<String>)> rows(List<DriverPhotoRequest> items) =>
      [for (final g in DriverPhotoRequestGroup.listFrom(items)) (g.title, g.lines)];
  DriverPhotoRequest doc(String label, String reason) =>
      DriverPhotoRequest(kind: 'document', label: label, reason: reason);

  test('una fila por documento, con sus partes y el motivo una sola vez', () {
    final list = rows([
      profile,
      doc('Carnet, frente', 'Borrosa'),
      doc('Carnet, reverso', 'Borrosa'),
      doc('Carnet, selfie', 'Borrosa'),
      doc('Licencia, frente', ''),
      vehicle,
    ]);
    expect(list.map((r) => r.$1),
        ['Foto de perfil', 'Carnet', 'Licencia', 'Foto del vehículo']);
    expect(list.map((r) => r.$2), [
      ['No se ve tu cara'],
      ['Frente, reverso y selfie', 'Borrosa'],
      ['Frente'],
      <String>[],
    ]);
  });

  test('si cada parte tiene su motivo, va junto a su parte', () {
    final list =
        rows([doc('Carnet, frente', 'Borrosa'), doc('Carnet, reverso', 'Cortada')]);
    expect(list.single.$2, ['Frente: Borrosa', 'Reverso: Cortada']);
  });

  testWidgets('en un teléfono angosto con letra grande no se desborda y cada fila abre lo suyo',
      (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final opened = <String>[];
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData.dark(),
      builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(1.4)),
          child: child!),
      home: Scaffold(
        body: DriverPhotoReuploadBanner(
          load: () async => [
            profile,
            doc('Cédula de identidad, frente', 'Vuelve a cargar este documento'),
            doc('Cédula de identidad, reverso', 'Vuelve a cargar este documento'),
            doc('Licencia de conducir, frente', 'La foto está borrosa'),
          ],
          approved: () async => false,
          open: (item) async => opened.add(item.label),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Tienes 3 cosas pendientes'), findsOneWidget);
    expect(find.text('Corregir ahora', skipOffstage: false), findsOneWidget);
    await tester.ensureVisible(find.text('Licencia de conducir'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Licencia de conducir'));
    await tester.pumpAndSettle();
    expect(opened, ['Licencia de conducir, frente']);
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
    expect(find.text('Tienes 2 cosas pendientes'), findsOneWidget); // solo la ventana
    await tester.tap(find.text('Corregir ahora'));
    await tester.pumpAndSettle();
    expect(opened, ['profile']);
    expect(find.text('Tienes 2 cosas pendientes'), findsNothing);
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
