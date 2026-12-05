import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:expressdelivery/whatsapp_verification_gate.dart';

Widget _app(Future<WhatsAppVerificationStatus> Function() loader) =>
    MaterialApp(
      home: WhatsAppVerificationGate(
        statusLoader: loader,
        interval: const Duration(hours: 1),
        child: const Scaffold(body: Text('app')),
      ),
    );

void main() {
  testWidgets('no pide nada cuando el panel no lo exige', (tester) async {
    await tester.pumpWidget(
      _app(
        () async => const WhatsAppVerificationStatus(
          required: false,
          verified: false,
          phone: '+56912345678',
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Verifica tu WhatsApp'), findsNothing);
    expect(find.text('app'), findsOneWidget);
  });

  testWidgets('muestra la pantalla de verificación cuando es obligatoria', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        () async => const WhatsAppVerificationStatus(
          required: true,
          verified: false,
          phone: '+56912345678',
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Verifica tu WhatsApp'), findsOneWidget);
    expect(find.text('Enviar código por WhatsApp'), findsOneWidget);
    expect(find.textContaining('+56912345678'), findsOneWidget);
  });

  testWidgets('si no se puede consultar, no bloquea la app', (tester) async {
    await tester.pumpWidget(_app(() async => throw Exception('sin red')));
    await tester.pumpAndSettle();
    expect(find.text('Verifica tu WhatsApp'), findsNothing);
  });

  test('solo acepta de portapapeles un código de exactamente 6 dígitos', () {
    expect(whatsAppCodeFromClipboard('188669'), '188669');
    expect(whatsAppCodeFromClipboard(' 188669\n'), '188669');
    expect(whatsAppCodeFromClipboard('1886691'), isNull);
    expect(whatsAppCodeFromClipboard('hola 188669'), isNull);
    expect(whatsAppCodeFromClipboard(null), isNull);
  });

  test('mensajes de error en español', () {
    expect(
      whatsAppVerificationErrorText('wrong_code'),
      contains('no es correcto'),
    );
    expect(whatsAppVerificationErrorText('expired'), contains('venció'));
    expect(whatsAppVerificationErrorText(null), contains('Inténtalo'));
  });

  testWidgets('la etiqueta del perfil muestra verificado o sin verificar', (
    tester,
  ) async {
    Future<void> pump(bool verified) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: WhatsAppStatusChip(
              key: ValueKey(verified),
              statusLoader: () async => WhatsAppVerificationStatus(
                required: !verified,
                verified: verified,
                phone: '+59157657165',
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    await pump(true);
    expect(find.text('WhatsApp verificado'), findsOneWidget);
    await pump(false);
    expect(find.textContaining('WhatsApp sin verificar'), findsOneWidget);
  });
}
