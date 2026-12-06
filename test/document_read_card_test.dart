import 'dart:typed_data';

import 'package:expressdelivery/document_read_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _app(DocumentReadInvoker invoker) => MaterialApp(
  home: Scaffold(
    body: SingleChildScrollView(
      child: DocumentReadCard(
        invoker: invoker,
        picker: () async => Uint8List.fromList([0xff, 0xd8, 0xff, 1]),
      ),
    ),
  ),
);

const _okResponse = {
  'ok': true,
  'is_identity_document': true,
  'country': 'BO',
  'document_type': 'cedula_identidad',
  'confidence': {'number': 0.95, 'surnames': 0.4},
  'read': {
    'number': '1234567',
    'complement': '1A',
    'surnames': 'PEREZ',
    'given_names': 'JUAN',
    'birth_date': '1990-01-02',
    'issue_date': null,
    'expiry_date': '2030-01-02',
  },
  'matches_typed': 'coincide',
  'number_exists_elsewhere': true,
  'other_accounts_count': 2,
};

void main() {
  test('el resultado muestra datos, marca lo poco seguro y las banderas', () {
    final o = DocumentReadOutcome.fromResponse(_okResponse);
    expect(o.error, isNull);
    final byLabel = {for (final l in o.lines) l.label: l};
    expect(byLabel['País']!.value, 'Bolivia');
    expect(byLabel['Documento']!.value, 'Cédula de identidad');
    expect(byLabel['Número']!.value, '1234567');
    expect(byLabel['Número']!.unsure, isFalse);
    expect(byLabel['Apellidos']!.unsure, isTrue);
    expect(byLabel['Emisión']!.value, 'No se pudo leer');
    expect(o.matchesTyped, 'coincide');
    expect(o.numberExistsElsewhere, isTrue);
    expect(o.otherAccounts, 2);
  });

  test('errores y foto que no es carnet', () {
    expect(
      DocumentReadOutcome.fromResponse({'ok': false, 'error': 'daily_limit'}).error,
      contains('demasiadas'),
    );
    expect(DocumentReadOutcome.fromResponse(<String, dynamic>{}).error, isNotNull);
    expect(
      DocumentReadOutcome.fromResponse({'ok': true, 'is_identity_document': false})
          .notDocument,
      isTrue,
    );
    expect(documentReadMatchText('revisar'), 'hay que revisarlo');
    expect(documentReadMatchText('no_coincide'), 'no');
    expect(documentReadMatchText('sin_tecleado'), contains('no escribiste'));
  });

  testWidgets('leer el carnet guardado no manda foto y muestra el resultado', (
    tester,
  ) async {
    Map<String, dynamic>? sent;
    await tester.pumpWidget(
      _app((body) async {
        sent = body;
        return _okResponse;
      }),
    );
    await tester.tap(find.byKey(const ValueKey('document-read-stored')));
    await tester.pumpAndSettle();
    expect(sent, isEmpty);
    expect(find.text('Número: 1234567'), findsOneWidget);
    expect(find.text('Apellidos: PEREZ (poco seguro)'), findsOneWidget);
    expect(find.text('Coincide con lo que escribiste: sí'), findsOneWidget);
    expect(
      find.text('Este número ya existe en otra cuenta: sí'),
      findsOneWidget,
    );
    expect(find.text('Es solo una prueba del equipo.'), findsOneWidget);
  });

  testWidgets('foto subida va en base64 y un error se muestra simple', (
    tester,
  ) async {
    Map<String, dynamic>? sent;
    await tester.pumpWidget(
      _app((body) async {
        sent = body;
        return {'ok': false, 'error': 'not_configured'};
      }),
    );
    await tester.tap(find.byKey(const ValueKey('document-read-upload')));
    await tester.pumpAndSettle();
    expect(sent!['image_base64'], isA<String>());
    expect(
      find.text('La prueba todavía no está lista.'),
      findsOneWidget,
    );
  });
}
