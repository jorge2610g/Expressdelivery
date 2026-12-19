import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:expressdelivery/whatsapp_verification_gate.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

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

  testWidgets(
    'en MaterialApp.builder el campo del código se toca y se escribe sin error',
    (tester) async {
      // Igual que mobile_main.dart: la compuerta va en builder, encima del Navigator.
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => WhatsAppVerificationGate(
            statusLoader: () async => const WhatsAppVerificationStatus(
              required: true,
              verified: false,
              phone: '+56912345678',
            ),
            interval: const Duration(hours: 1),
            invoker: (body) async => <String, dynamic>{
              'ok': true,
              'resend_in': 45,
            },
            child: child ?? const SizedBox.shrink(),
          ),
          home: const Scaffold(body: Text('app')),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Enviar código por WhatsApp'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      final field = find.byType(TextField);
      expect(field, findsOneWidget);
      await tester.tap(field);
      await tester.pump();
      await tester.enterText(field, '123456');
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.text('123456'), findsOneWidget);
      // Detiene el contador de reenvío antes de terminar la prueba.
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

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

  testWidgets('con la verificación apagada no aparece «sin verificar»', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: WhatsAppStatusChip(
            statusLoader: () async => const WhatsAppVerificationStatus(
              required: false,
              verified: false,
              phone: '+59157657165',
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('WhatsApp sin verificar'), findsNothing);
    expect(find.byKey(const ValueKey('whatsapp-status-chip')), findsNothing);
  });

  group('al pedir viaje / ponerse en línea', () {
    testWidgets('no pide nada si no se exige o no se puede consultar', (
      tester,
    ) async {
      late BuildContext ctx;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (c) {
              ctx = c;
              return const SizedBox();
            },
          ),
        ),
      );
      var opened = 0;
      Future<bool> verifier(BuildContext c, String p) async {
        opened++;
        return true;
      }

      expect(
        await ensureWhatsAppForAction(
          ctx,
          accountLoader: () async => const WhatsAppAccountState(
            enabled: true,
            verified: true,
            phone: '+56911112222',
          ),
          verifier: verifier,
        ),
        isTrue,
      );
      expect(
        await ensureWhatsAppForAction(
          ctx,
          accountLoader: () async => null,
          verifier: verifier,
        ),
        isTrue,
      );
      expect(opened, 0);
    });

    testWidgets('abre la verificación y devuelve su resultado', (tester) async {
      late BuildContext ctx;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (c) {
              ctx = c;
              return const SizedBox();
            },
          ),
        ),
      );
      const account = WhatsAppAccountState(
        enabled: true,
        verified: false,
        phone: '+56911112222',
        requirement: 'unverified',
      );
      String? shown;
      expect(
        await ensureWhatsAppForAction(
          ctx,
          accountLoader: () async => account,
          verifier: (c, p) async {
            shown = p;
            return true;
          },
        ),
        isTrue,
      );
      expect(shown, '+56911112222');
      expect(
        await ensureWhatsAppForAction(
          ctx,
          accountLoader: () async => account,
          verifier: (c, p) async => false,
        ),
        isFalse,
      );
    });

    testWidgets('sin teléfono guardado pide primero el número', (tester) async {
      late BuildContext ctx;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (c) {
              ctx = c;
              return const SizedBox();
            },
          ),
        ),
      );
      String? shown;
      final ok = await ensureWhatsAppForAction(
        ctx,
        accountLoader: () async => const WhatsAppAccountState(
          enabled: true,
          verified: false,
          requirement: 'no_phone',
        ),
        phoneAsker: (c) async => '+59171234567',
        verifier: (c, p) async {
          shown = p;
          return true;
        },
      );
      expect(ok, isTrue);
      expect(shown, '+59171234567');
    });

    testWidgets(
      'reintenta la acción tras verificar cuando el servidor lo pide',
      (tester) async {
        late BuildContext ctx;
        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (c) {
                ctx = c;
                return const SizedBox();
              },
            ),
          ),
        );
        var calls = 0;
        final value = await runWithWhatsAppVerification<String>(ctx, () async {
          calls++;
          if (calls == 1) {
            throw const PostgrestException(
              message: 'Verifica tu número de WhatsApp para continuar.',
              hint: 'whatsapp_verification_required',
            );
          }
          return 'creado';
        }, ensure: (c) async => true);
        expect(value, 'creado');
        expect(calls, 2);
        // Si la persona cierra sin verificar, el error original sigue.
        calls = 0;
        await expectLater(
          runWithWhatsAppVerification<String>(ctx, () async {
            calls++;
            throw const PostgrestException(
              message: 'x',
              hint: 'whatsapp_verification_required',
            );
          }, ensure: (c) async => false),
          throwsA(isA<PostgrestException>()),
        );
        expect(calls, 1);
        // Otros errores no abren la verificación.
        await expectLater(
          runWithWhatsAppVerification<String>(
            ctx,
            () async => throw StateError('otro'),
            ensure: (c) async => fail('no debe abrirse'),
          ),
          throwsA(isA<StateError>()),
        );
      },
    );

    test('reconoce el código estable del servidor', () {
      expect(
        whatsAppRequiredCode(
          const PostgrestException(
            message: 'm',
            hint: 'whatsapp_verification_required',
          ),
        ),
        'whatsapp_verification_required',
      );
      expect(
        whatsAppRequiredCode(
          const PostgrestException(
            message: 'm',
            details: 'whatsapp_phone_required',
          ),
        ),
        'whatsapp_phone_required',
      );
      expect(whatsAppRequiredCode(StateError('x')), isNull);
    });
  });

  group('cambio de número', () {
    testWidgets('envía el código al número NUEVO y lo confirma', (
      tester,
    ) async {
      final calls = <Map<String, dynamic>>[];
      var verified = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: WhatsAppVerificationPage(
            phone: '+56911112222',
            newPhone: '+56933334444',
            onVerified: () async => verified++,
            onNotConfigured: () {},
            onClose: () {},
            invoker: (body) async {
              calls.add(body);
              return {'ok': true, 'resend_in': 45};
            },
          ),
        ),
      );
      expect(find.text('Verifica tu nuevo número'), findsOneWidget);
      expect(find.textContaining('+56933334444'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('whatsapp-verify-close')),
        findsOneWidget,
      );
      await tester.tap(find.text('Enviar código por WhatsApp'));
      await tester.pumpAndSettle();
      expect(calls.single, {'action': 'send_change', 'phone': '+56933334444'});
      await tester.enterText(find.byType(TextField), '123456');
      await tester.pumpAndSettle();
      expect(calls.last, {
        'action': 'confirm_change',
        'phone': '+56933334444',
        'code': '123456',
      });
      expect(verified, 1);
    });

    testWidgets('muestra el error claro si el número ya es de otra cuenta', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: WhatsAppVerificationPage(
            phone: '+56911112222',
            newPhone: '+56933334444',
            onVerified: () async {},
            onNotConfigured: () {},
            invoker: (body) async => {'ok': false, 'error': 'phone_in_use'},
          ),
        ),
      );
      await tester.tap(find.text('Enviar código por WhatsApp'));
      await tester.pumpAndSettle();
      expect(
        find.text('Ese número ya está registrado en otra cuenta.'),
        findsOneWidget,
      );
    });
  });
}
