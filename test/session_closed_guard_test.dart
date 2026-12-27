import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:expressdelivery/core/session_closed_guard.dart';
import 'package:expressdelivery/voice_call_error_message.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const _closedBody = '{"code":"PT401","message":"session_closed"}';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  String? token;
  var signOuts = 0;
  var pings = 0;

  setUp(() {
    token = 'token-1';
    signOuts = 0;
    pings = 0;
  });

  SessionClosedGuard guard({
    Future<void> Function()? ping,
    Future<void> Function()? onSignOut,
    Stream<void>? replaced,
  }) =>
      SessionClosedGuard(
        currentToken: () => token,
        localSignOut: () async {
          signOuts++;
          token = null;
          await onSignOut?.call();
        },
        ping: () async {
          pings++;
          await ping?.call();
        },
        expired: () => const Stream<void>.empty(),
        replaced: () => replaced ?? const Stream<void>.empty(),
      );

  http.Client client(SessionClosedGuard guard, int status, String body) =>
      SessionClosedHttpClient(
        MockClient((_) async => http.Response(body, status)),
        guard: guard,
      );

  Future<http.Response> get(
    http.Client client, {
    String path = '/rest/v1/rpc/x',
    String bearer = 'token-1',
  }) =>
      client.get(
        Uri.parse('https://example.supabase.co$path'),
        headers: {'Authorization': 'Bearer $bearer'},
      );

  test('401 session_closed cierra una sola vez con 5 respuestas a la vez',
      () async {
    final api = client(guard(), 401, _closedBody);
    final responses = await Future.wait(List.generate(5, (_) => get(api)));
    expect(signOuts, 1);
    expect(responses.map((r) => r.body), everyElement(_closedBody));
    expect(responses.map((r) => r.statusCode), everyElement(401));
  });

  test('la función responde code session_closed y también cierra', () async {
    await get(
      client(guard(), 401, jsonEncode({'ok': false, 'code': 'session_closed'})),
      path: '/functions/v1/zego-call',
    );
    expect(signOuts, 1);
  });

  test('un 401 normal, otra ruta, 200 y 500 no cierran y pasan intactos',
      () async {
    for (final (status, body, path) in [
      (401, '{"message":"JWT expired"}', '/rest/v1/x'),
      (401, 'no es json', '/rest/v1/x'),
      (401, _closedBody, '/auth/v1/user'),
      (200, _closedBody, '/rest/v1/x'),
      (500, _closedBody, '/rest/v1/x'),
    ]) {
      final response = await get(client(guard(), status, body), path: path);
      expect(response.statusCode, status);
      expect(response.body, body);
    }
    expect(signOuts, 0);
  });

  test('un cuerpo 401 más largo que el límite llega completo', () async {
    final api = SessionClosedHttpClient(
      MockClient.streaming((_, __) async => http.StreamedResponse(
            Stream.fromIterable(
              [for (var i = 0; i < 20; i++) utf8.encode('x' * 10000)],
            ),
            401,
          )),
      guard: guard(),
    );
    expect((await get(api)).body, 'x' * 200000);
    expect(signOuts, 0);
  });

  test('una respuesta que no es 401 no se lee (streaming)', () async {
    var listened = false;
    final source = StreamController<List<int>>(onListen: () => listened = true);
    final api = SessionClosedHttpClient(
      MockClient.streaming(
        (_, __) async => http.StreamedResponse(source.stream, 200),
      ),
      guard: guard(),
    );
    final response = await api.send(
      http.Request('GET', Uri.parse('https://example.supabase.co/rest/v1/x')),
    );
    expect(response.statusCode, 200);
    expect(listened, isFalse);
  });

  test('un token de antes de volver a entrar no cierra', () async {
    token = 'token-2';
    await get(client(guard(), 401, _closedBody), bearer: 'token-1');
    expect(signOuts, 0);
  });

  testWidgets('sale enseguida aunque un paso previo falle o se cuelgue, cierra '
      'el diálogo y avisa', (tester) async {
    final navigatorKey = GlobalKey<NavigatorState>();
    final messengerKey = GlobalKey<ScaffoldMessengerState>();
    final subject = guard();
    var after = 0;
    var repeated = 0;
    await tester.pumpWidget(MaterialApp(
      navigatorKey: navigatorKey,
      scaffoldMessengerKey: messengerKey,
      home: const Scaffold(body: Text('entrada')),
    ));
    subject.attach(
      navigatorKey: navigatorKey,
      messengerKey: messengerKey,
      beforeSignOut: [
        () => throw StateError('sin push'),
        () => Completer<void>().future,
        () async {
          repeated++;
          await subject.report('token-1');
        },
      ],
      afterSignOut: [() async => after++],
    );
    addTearDown(subject.detach);
    navigatorKey.currentState!.push(MaterialPageRoute<void>(
      builder: (_) => const Scaffold(body: Text('viaje')),
    ));
    await tester.pumpAndSettle();
    showDialog<void>(
      context: navigatorKey.currentContext!,
      barrierDismissible: false,
      builder: (_) => const AlertDialog(title: Text('diálogo')),
    );
    await tester.pumpAndSettle();

    unawaited(subject.report('token-1'));
    // Sin esperar a los pasos colgados.
    expect(signOuts, 1);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));

    expect(after, 1);
    expect(repeated, 1);
    expect(find.text('diálogo'), findsNothing);
    expect(find.text('viaje'), findsNothing);
    expect(find.text('entrada'), findsOneWidget);
    expect(find.text(kSessionClosedNotice), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    subject.detach();
  });

  testWidgets('las peticiones que fallan no dejan avisos ni diálogos de error',
      (tester) async {
    final navigatorKey = GlobalKey<NavigatorState>();
    final messengerKey = GlobalKey<ScaffoldMessengerState>();
    final signedIn = ValueNotifier<bool>(true);
    final subject = guard(onSignOut: () async => signedIn.value = false);
    final api = client(subject, 401, _closedBody);
    late BuildContext homeContext;
    await tester.pumpWidget(MaterialApp(
      navigatorKey: navigatorKey,
      scaffoldMessengerKey: messengerKey,
      home: ValueListenableBuilder<bool>(
        valueListenable: signedIn,
        builder: (_, value, __) => Scaffold(
          body: value
              ? Builder(builder: (context) {
                  homeContext = context;
                  return const Text('dentro');
                })
              : const Text('iniciar sesión'),
        ),
      ),
    ));
    subject.attach(navigatorKey: navigatorKey, messengerKey: messengerKey);
    addTearDown(subject.detach);
    messengerKey.currentState!
        .showSnackBar(const SnackBar(content: Text('error viejo')));
    await tester.pump();

    // Una pantalla que respeta `mounted` y otra que avisa igual.
    Future<void> screenRequest() async {
      await get(api);
      if (!homeContext.mounted) return;
      showDialog<void>(
        context: homeContext,
        builder: (_) => const AlertDialog(title: Text('diálogo de error')),
      );
    }

    Future<void> blindRequest() async {
      await get(api);
      messengerKey.currentState!
          .showSnackBar(const SnackBar(content: Text('error de red')));
      showDialog<void>(
        context: navigatorKey.currentContext!,
        builder: (_) => const AlertDialog(title: Text('diálogo ciego')),
      );
    }

    unawaited(screenRequest());
    unawaited(blindRequest());
    void expectNoErrors() {
      expect(find.text('error viejo'), findsNothing);
      expect(find.text('error de red'), findsNothing);
      expect(find.text('diálogo de error'), findsNothing);
    }

    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      expectNoErrors();
    }
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('diálogo ciego'), findsNothing);
    expect(find.text('iniciar sesión'), findsOneWidget);
    expect(find.text(kSessionClosedNotice), findsOneWidget);
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      expectNoErrors();
    }
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsNothing);
    subject.detach();
  });

  testWidgets('pregunta al arrancar, al volver y cada 30 s, solo con sesión y '
      'en primer plano', (tester) async {
    // Una respuesta que no llega y luego un 404 no bloquean ni rompen nada.
    final slow = Completer<void>();
    final subject = guard(ping: () => pings == 1 ? slow.future : throw 404);
    subject.attach(
      navigatorKey: GlobalKey<NavigatorState>(),
      messengerKey: GlobalKey<ScaffoldMessengerState>(),
    );
    addTearDown(subject.detach);
    expect(pings, 1, reason: 'al arrancar');
    await tester.pump(const Duration(seconds: 30));
    expect(pings, 2);
    subject.didChangeAppLifecycleState(AppLifecycleState.paused);
    await tester.pump(const Duration(seconds: 60));
    expect(pings, 2);
    subject.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await tester.pump();
    expect(pings, 3, reason: 'al volver');
    token = null;
    await tester.pump(const Duration(seconds: 30));
    expect(pings, 3);
    expect(signOuts, 0);
    subject.detach();
  });

  testWidgets('sin sesión guardada no pregunta al arrancar', (tester) async {
    token = null;
    final subject = guard();
    subject.attach(
      navigatorKey: GlobalKey<NavigatorState>(),
      messengerKey: GlobalKey<ScaffoldMessengerState>(),
    );
    expect(pings, 0);
    subject.detach();
  });

  testWidgets('si Supabase sale solo por sesión vencida, también avisa',
      (tester) async {
    token = null;
    final expired = StreamController<void>();
    final messengerKey = GlobalKey<ScaffoldMessengerState>();
    final subject = SessionClosedGuard(
      currentToken: () => null,
      localSignOut: () async {},
      ping: () async {},
      expired: () => expired.stream,
      replaced: () => const Stream<void>.empty(),
    );
    await tester.pumpWidget(MaterialApp(
      scaffoldMessengerKey: messengerKey,
      home: const Scaffold(),
    ));
    subject.attach(
      navigatorKey: GlobalKey<NavigatorState>(),
      messengerKey: messengerKey,
    );
    expired.add(null);
    await tester.pumpAndSettle();
    expect(find.text(kSessionClosedNotice), findsOneWidget);
    subject.detach();
  });

  testWidgets('la cuenta entra en otro teléfono: sale al instante y lo dice',
      (tester) async {
    final replaced = StreamController<void>();
    final navigatorKey = GlobalKey<NavigatorState>();
    final messengerKey = GlobalKey<ScaffoldMessengerState>();
    late SessionClosedGuard subject;
    var open = true;
    subject = guard(
      replaced: replaced.stream,
      ping: () async {
        if (open) return;
        await get(client(subject, 401,
            '{"code":"PT401","message":"session_closed","hint":"other_device"}'));
      },
    );
    await tester.pumpWidget(MaterialApp(
      navigatorKey: navigatorKey,
      scaffoldMessengerKey: messengerKey,
      home: const Scaffold(body: Text('inicio')),
    ));
    subject.attach(navigatorKey: navigatorKey, messengerKey: messengerKey);
    navigatorKey.currentState!.push(MaterialPageRoute<void>(
      builder: (_) => const Scaffold(body: Text('dentro')),
    ));
    await tester.pumpAndSettle();
    expect(find.text('dentro'), findsOneWidget);
    expect(signOuts, 0);

    open = false;
    replaced.add(null); // sin esperar los 30 s
    await tester.pumpAndSettle();
    expect(signOuts, 1);
    expect(find.text('dentro'), findsNothing);
    expect(find.text('inicio'), findsOneWidget);
    expect(find.text(kSessionReplacedNotice), findsOneWidget);
    subject.detach();
    await tester.pump(const Duration(seconds: 5));
  });

  test('lee la sesión del permiso y tolera uno dañado', () {
    final body = base64Url.encode(utf8.encode('{"session_id":"abc"}'));
    expect(sessionIdOfToken('x.${body.replaceAll('=', '')}.y'), 'abc');
    expect(sessionIdOfToken('dañado'), isNull);
    expect(sessionIdOfToken(null), isNull);
  });

  test('el error de llamada por sesión cerrada tiene su texto', () {
    expect(
      expressVoiceCallMessage(
        StateError('FunctionException(status: 401, details: '
            '{ok: false, code: session_closed})'),
      ),
      kSessionClosedCallNotice,
    );
  });

  test('los tres arranques usan el cliente que reconoce la sesión cerrada', () {
    for (final path in [
      'lib/core/express_supabase_bootstrap.dart',
      'lib/web_main.dart',
      'lib/restaurant_portal_web.dart',
    ]) {
      expect(
        File(path).readAsStringSync(),
        contains('httpClient: SessionClosedHttpClient(http.Client())'),
        reason: path,
      );
    }
  });
}
