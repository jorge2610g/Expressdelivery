import 'dart:io';

import 'package:expressdelivery/driver_document_cards.dart';
import 'package:expressdelivery/driver_documents_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _wrap(Widget child) => MaterialApp(
      home: Scaffold(body: SingleChildScrollView(child: child)),
    );

Map<String, dynamic> _req(String id, String label, String description) =>
    {'id': id, 'label': label, 'description': description};

DriverDocumentFormSlot _slot(String slot, String label,
        {String? path,
        String status = 'Falta cargar',
        String? reason,
        VoidCallback? onAction,
        String? action}) =>
    DriverDocumentFormSlot(
      slot: slot,
      label: label,
      icon: Icons.credit_card_rounded,
      path: path,
      statusLabel: status,
      statusColor: Colors.grey,
      reason: reason,
      actionLabel: action ?? (path == null ? 'Subir foto' : 'Reemplazar'),
      primaryAction: path == null,
      onAction: onAction,
      onView: path == null ? null : () {},
    );

Widget _identityForm(List<DriverDocumentFormSlot> slots) => DriverDocumentForm(
      title: 'Carné de identidad',
      description: '',
      required: true,
      statusLabel: 'Falta enviar',
      statusColor: Colors.orange,
      icon: Icons.badge_outlined,
      slots: slots,
      numberController: TextEditingController(),
      showExpiry: true,
    );

void main() {
  testWidgets('la lista muestra una tarjeta con el nombre de cada documento de la zona',
      (tester) async {
    final opened = <String>[];
    await tester.pumpWidget(_wrap(DriverZoneDocumentRows(
      requirements: [
        _req('a', 'Licencia de conducir', 'Licencia vigente.'),
        _req('b', 'SOA (seguro obligatorio)', 'Seguro vigente del vehículo.'),
        _req('c', 'Certificado de antecedentes', 'Certificado vigente.'),
      ],
      documentsByRequirement: {
        'c': {'status': 'pending'},
        'a': {'status': 'rejected'},
      },
      onOpen: (r) => opened.add(r['id'] as String),
    )));
    expect(find.text('Licencia de conducir'), findsOneWidget);
    expect(find.text('SOA (seguro obligatorio)'), findsOneWidget);
    expect(find.text('Certificado de antecedentes'), findsOneWidget);
    expect(find.text('En revisión'), findsOneWidget);
    expect(find.text('Subir'), findsOneWidget);
    expect(find.text('Subir de nuevo'), findsOneWidget);
    expect(find.textContaining('adicionales'), findsNothing);
    await tester.tap(find.text('Subir'));
    expect(opened, ['b']);
  });

  testWidgets('una zona que solo pide licencia no muestra SOA ni antecedentes',
      (tester) async {
    await tester.pumpWidget(_wrap(DriverZoneDocumentRows(
      requirements: [_req('a', 'Licencia de conducir', 'Licencia vigente.')],
      documentsByRequirement: {
        'a': {'status': 'verified'},
      },
      onOpen: (_) {},
    )));
    expect(find.text('Licencia de conducir'), findsOneWidget);
    expect(find.text('Aprobado'), findsOneWidget);
    expect(find.textContaining('SOA'), findsNothing);
    expect(find.textContaining('antecedentes'), findsNothing);
    expect(find.textContaining('adicionales'), findsNothing);
  });

  test('en Chile el número de la licencia se pide como RUT; lo demás no cambia', () {
    expect(driverDocNumberLabel('driver_license', 'CL'), 'Número de la licencia (RUT)');
    expect(driverDocNumberLabel('driver_license', 'BO'), 'Número del documento');
    expect(driverDocNumberLabel('identity_card', 'CL'), 'Número del documento');
    expect(driverDocNumberLabel('soap_insurance', 'CL'), 'Número de póliza');
    expect(driverDocNumberLabel('driver_license', null), 'Número del documento');
  });

  testWidgets('el documento de identidad tiene exactamente tres filas', (tester) async {
    await tester.pumpWidget(_wrap(_identityForm([
      _slot('front', 'Frente'),
      _slot('back', 'Reverso'),
      _slot('selfie', 'Foto de perfil'),
    ])));
    expect(find.text('Número del documento'), findsOneWidget);
    expect(find.text('Seleccionar vencimiento'), findsOneWidget);
    expect(find.text('Frente'), findsOneWidget);
    expect(find.text('Reverso'), findsOneWidget);
    expect(find.text('Foto de perfil'), findsOneWidget);
    expect(find.text('Fotografía facial'), findsNothing);
    expect(find.text('Subir foto'), findsNWidgets(3));
    expect(find.text('Falta cargar'), findsNWidgets(3));
    expect(find.byType(DriverDocumentForm), findsOneWidget);
  });

  testWidgets('foto de perfil rechazada: Subir de nuevo y el motivo debajo; lo aprobado queda apagado',
      (tester) async {
    var retaken = 0;
    await tester.pumpWidget(_wrap(_identityForm([
      _slot('front', 'Frente', path: 'u/f.jpg', status: 'Aprobado'),
      _slot('back', 'Reverso', path: 'u/b.jpg', status: 'Aprobado'),
      _slot('selfie', 'Foto de perfil',
          path: 'u/s.jpg',
          status: 'Rechazado',
          reason: 'La foto salió borrosa.',
          action: 'Subir de nuevo',
          onAction: () => retaken++),
    ])));
    expect(find.text('Subir de nuevo'), findsOneWidget);
    expect(find.text('Motivo: La foto salió borrosa.'), findsOneWidget);
    // Frente y reverso: Reemplazar apagado.
    final replace = tester
        .widgetList<OutlinedButton>(find.byType(OutlinedButton))
        .where((b) => b.child is Text && (b.child as Text).data == 'Reemplazar')
        .toList();
    expect(replace.length, 2);
    expect(replace.every((b) => b.onPressed == null), isTrue);
    await tester.tap(find.text('Subir de nuevo'));
    expect(retaken, 1);
  });

  group('estado único de la foto de perfil', () {
    test('rechazada si cualquiera de las dos lo está', () {
      expect(
          driverFaceReviewState(
              selfieStatus: 'approved',
              profilePart: {'path': 'p', 'status': 'rejected'},
              currentProfilePath: 'p'),
          DriverDocState.rejected);
      expect(
          driverFaceReviewState(selfieStatus: 'rejected'),
          DriverDocState.rejected);
    });
    test('aprobada solo si ambas lo están; si falta la parte de perfil sigue a la facial', () {
      expect(
          driverFaceReviewState(
              selfieStatus: 'approved',
              profilePart: {'path': 'p', 'status': 'approved'},
              currentProfilePath: 'p'),
          DriverDocState.approved);
      expect(driverFaceReviewState(selfieStatus: 'approved'),
          DriverDocState.approved);
      expect(
          driverFaceReviewState(
              selfieStatus: 'approved',
              profilePart: {'path': 'p', 'status': 'pending'},
              currentProfilePath: 'p'),
          DriverDocState.pending);
    });
    test('una parte de perfil de una foto anterior se ignora', () {
      expect(
          driverFaceReviewState(
              selfieStatus: 'pending',
              profilePart: {'path': 'vieja', 'status': 'rejected'},
              currentProfilePath: 'nueva'),
          DriverDocState.pending);
    });
    test('se ve la foto de perfil actual, no la selfie de un registro anterior', () {
      expect(
          driverFaceShownPath(
              selfiePath: 'vieja', savedSelfiePath: 'vieja', profilePath: 'nueva'),
          'nueva');
      expect(
          driverFaceShownPath(selfiePath: 'vieja', savedSelfiePath: 'vieja'),
          'vieja');
      // Recién tomada, todavía sin guardar: se ve esa.
      expect(
          driverFaceShownPath(
              selfiePath: 'tomada', savedSelfiePath: 'vieja', profilePath: 'actual'),
          'tomada');
      expect(driverFaceShownPath(profilePath: 'actual'), isNull);
      // Selfie de Socure rechazada como foto de perfil: se ve la foto buena, también antes de enviar.
      expect(
          driverFaceShownPath(
              selfiePath: 'u/documents/socure-1/selfie.jpg', profilePath: 'buena'),
          'buena');
      // La lista, el visor y el registro usan esa foto.
      final source = File('lib/driver_setup.dart').readAsStringSync();
      expect(RegExp(r'_shownSlotPath\(requirement, draft').allMatches(source).length, 3);
    });
    test('sin foto está faltando y el motivo viene de la parte rechazada', () {
      expect(driverFaceReviewState(selfieStatus: 'missing'),
          DriverDocState.missing);
      expect(
          driverFaceRejectionReason(
              selfieStatus: 'approved',
              profilePart: {
                'path': 'p',
                'status': 'rejected',
                'reason': 'Foto borrosa'
              },
              currentProfilePath: 'p'),
          'Foto borrosa');
    });
  });

  test('estado de cada documento', () {
    expect(driverDocStateLabel(driverRequirementState(null)), 'Falta enviar');
    expect(driverDocStateLabel(driverRequirementState({'status': 'pending'})),
        'En revisión');
    expect(driverDocStateLabel(driverRequirementState({'status': 'rejected'})),
        'Rechazado');
    expect(driverDocStateLabel(driverRequirementState({'status': 'verified'})),
        'Aprobado');
  });

  test('el código de la app no contiene «Documentos adicionales» ni el selector de carnet', () {
    for (final path in [
      'lib/driver_setup.dart',
      'lib/driver_document_cards.dart',
      'lib/driver_document_preview.dart',
      'lib/driver_manual_identity_capture.dart',
      'lib/connected_experience.dart',
    ]) {
      final source = File(path).readAsStringSync().toLowerCase();
      expect(source.contains('documentos adicionales'), isFalse, reason: path);
      expect(source.contains('carnet nuevo'), isFalse, reason: path);
      expect(source.contains('carnet antiguo'), isFalse, reason: path);
    }
  });

  testWidgets('número que no coincide: la fila pide corregirlo y el formulario lo explica',
      (tester) async {
    const why = 'El número no coincide con el de la licencia que subiste.';
    await tester.pumpWidget(_wrap(Column(children: [
      DriverZoneDocumentRows(
        requirements: [_req('a', 'Licencia de conducir', 'Licencia vigente.')],
        documentsByRequirement: const {
          'a': {
            'status': 'rejected',
            'rejection_reason': 'Frente: $why',
            'review_parts': {
              'front': {'status': 'rejected', 'fix': 'number', 'reason': why},
            },
          },
        },
        onOpen: (_) {},
      ),
      DriverDocumentForm(
        title: 'Licencia',
        description: '',
        required: true,
        statusLabel: 'Rechazado',
        statusColor: Colors.red,
        icon: Icons.badge_outlined,
        slots: [_slot('front', 'Frente', path: 'x', status: 'En revisión')],
        numberController: TextEditingController(text: '123'),
        numberError: why,
      ),
    ])));
    expect(find.text('Corregir'), findsOneWidget);
    expect(find.text('Subir de nuevo'), findsNothing);
    expect(find.text(why), findsNWidgets(2));
  });

  test('carnet: si solo falla el número no se dice que el frente está mal', () {
    final (state, parts) = driverIdentityState(
      documents: const [
        {'document_type': 'identity_card', 'verification_method': 'manual', 'status': 'rejected'},
      ],
      reviewParts: const {
        'front': {'status': 'rejected', 'fix': 'number'},
        'back': {'status': 'pending'},
      },
      profilePhotoPath: '',
    );
    expect(state, DriverDocState.rejected);
    expect(parts, ['número']);
  });
}
