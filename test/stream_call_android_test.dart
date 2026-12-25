// El puente con Android: aviso fijo, pantalla sobre el bloqueo y «Colgar».
import 'dart:async';

import 'package:expressdelivery/express_call_page.dart';
import 'package:expressdelivery/stream_call_android.dart';
import 'package:expressdelivery/stream_call_session.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakeEngine implements StreamCallEngine {
  final controller = StreamController<StreamCallSignal>.broadcast(sync: true);
  bool failConnect = false;

  @override
  Stream<StreamCallSignal> get signals => controller.stream;
  @override
  Future<void> connect() async {
    if (failConnect) throw StateError('stream_unavailable');
  }

  @override
  Future<void> reject(String reason) async {}
  @override
  Future<void> hangUp() async {}
  @override
  Future<void> leave() async {}
  @override
  Future<bool> setMuted(bool muted) async => true;
  @override
  Future<bool> setSpeaker(bool on) async => true;
  @override
  void dispose() {}
}

void main() {
  const calls = MethodChannel('express/call_actions');
  const floating = MethodChannel('express/floating_offers');
  final sent = <MethodCall>[];
  final opened = <String>[];
  late FakeEngine engine;
  late Object? Function(MethodCall) answer;
  var fullScreen = false;

  setUp(() {
    sent.clear();
    opened.clear();
    engine = FakeEngine();
    fullScreen = false;
    answer = (call) => call.method == 'isDeviceLocked' ? false : true;
    final messenger =
        TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(calls, (call) async {
      sent.add(call);
      return answer(call);
    });
    messenger.setMockMethodCallHandler(floating, (call) async {
      opened.add(call.method);
      return call.method == 'canShowOnLockScreen' ? fullScreen : null;
    });
    SharedPreferences.setMockInitialValues({});
  });

  StreamCallSession session({bool incoming = false}) => StreamCallSession(
    callID: 'c_1',
    name: 'Ana',
    incoming: incoming,
    engine: engine,
    report: (_, __) {},
  );

  List<String> methods() => sent.map((c) => c.method).toList();
  Map<Object?, Object?> args(MethodCall call) =>
      call.arguments as Map<Object?, Object?>;

  testWidgets('saliente: aviso al empezar y cronómetro al conectar', (
    tester,
  ) async {
    final call = session();
    StreamCallAndroid().watch(call);
    await call.start();
    await tester.pump();
    expect(methods(), ['callOngoing']);
    expect(args(sent.single), {
      'callId': 'c_1',
      'name': 'Ana',
      'status': 'Llamando…',
      'connectedAtMillis': 0,
      'maxSeconds': 300,
    });

    engine.controller.add(StreamCallSignal.peerJoined);
    await tester.pump(const Duration(seconds: 3));
    expect(methods(), ['callOngoing', 'callOngoing']);
    expect(args(sent.last)['status'], 'En llamada');
    expect(args(sent.last)['connectedAtMillis'], greaterThan(0));

    await call.hangUp();
    await tester.pump();
    expect(sent.last.method, 'callEnded');
    expect(args(sent.last), {'callId': 'c_1'});
  });

  testWidgets('entrante: el servicio arranca solo al aceptar', (tester) async {
    final call = session(incoming: true);
    StreamCallAndroid().watch(call);
    await tester.pump(const Duration(seconds: 2));
    expect(sent, isEmpty);
    await call.accept();
    await tester.pump();
    expect(args(sent.single)['status'], 'Conectando…');
    await call.hangUp();
    await tester.pump();
    expect(sent.last.method, 'callEnded');
  });

  testWidgets('cada final detiene el servicio y quita el bloqueo', (
    tester,
  ) async {
    final ends = <Future<void> Function(StreamCallSession)>[
      (call) => call.decline(),
      (call) => call.cancel(),
      (_) async => engine.controller.add(StreamCallSignal.declined),
      (_) async => engine.controller.add(StreamCallSignal.ended),
      (_) async => engine.controller.add(StreamCallSignal.answeredElsewhere),
      (_) => tester.pump(const Duration(seconds: 40)),
      (call) async {
        engine.failConnect = true;
        await call.start().catchError((_) {});
      },
    ];
    for (final end in ends) {
      engine = FakeEngine();
      sent.clear();
      final call = session();
      StreamCallAndroid().watch(call);
      await end(call);
      await tester.pump();
      expect(call.closed, isTrue);
      expect(methods().where((m) => m == 'callEnded'), hasLength(1));
      expect(sent.last.method, 'callEnded');
    }
  });

  testWidgets('«Colgar» del aviso termina solo esa llamada', (tester) async {
    final android = StreamCallAndroid();
    final call = session();
    android.watch(call);
    await android.hangUp('otra');
    expect(call.closed, isFalse);
    await android.hangUp('c_1');
    await tester.pump();
    expect(call.closed, isTrue);
    expect(sent.last.method, 'callEnded');
  });

  testWidgets('si no se pudo arrancar, reintenta al volver a la app', (
    tester,
  ) async {
    answer = (_) => false;
    final call = session();
    StreamCallAndroid().watch(call);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(methods().where((m) => m == 'callOngoing'), hasLength(2));
    await call.cancel();
  });

  testWidgets('un error del canal no corta la llamada', (tester) async {
    answer = (_) => throw PlatformException(code: 'boom');
    final android = StreamCallAndroid();
    final call = session();
    android.watch(call);
    await call.start();
    engine.controller.add(StreamCallSignal.peerJoined);
    android.screenShown(call);
    await tester.pump();
    expect(call.connected, isTrue);
    await call.hangUp();
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('pantalla puesta y «Contestar» fallido', (tester) async {
    answer = (_) => false; // teléfono desbloqueado
    final android = StreamCallAndroid();
    await android.failed();
    expect(methods(), ['callEnded']);

    sent.clear();
    final call = session(incoming: true);
    android.watch(call);
    android.screenShown(call);
    await tester.pump();
    expect(methods(), ['callScreenShown']);
    // Con una llamada en curso, un fallo ajeno no la toca.
    await android.failed();
    expect(methods(), ['callScreenShown']);
    await call.decline();
  });

  testWidgets(
    'sobre el bloqueo la pantalla muestra la hora hasta desbloquear',
    (tester) async {
      var locked = true;
      answer = (call) => call.method == 'callOngoing' ? true : locked;
      final android = StreamCallAndroid();
      final call = session();
      android.watch(call);
      await call.start();
      android.screenShown(call);
      await tester.pump();
      await tester.pump();
      expect(call.onLockScreen, isTrue);
      await tester.pumpWidget(
        MaterialApp(
          home: ExpressCallPage(
            phase: ExpressCallPagePhase.active,
            name: 'Ana',
            lockClock: call.onLockScreen,
          ),
        ),
      );
      expect(find.textContaining(' de '), findsOneWidget);

      locked = false;
      engine.controller.add(StreamCallSignal.peerJoined);
      await tester.pump(const Duration(seconds: 2));
      expect(call.onLockScreen, isFalse);
      await call.hangUp();
    },
  );

  testWidgets('el permiso de pantalla completa se ofrece una sola vez', (
    tester,
  ) async {
    late BuildContext context;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (c) {
            context = c;
            return const Scaffold();
          },
        ),
      ),
    );
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final android = StreamCallAndroid();

    // Bloqueado: ni se ofrece ni se gasta la única vez.
    answer = (_) => true;
    await android.offerLockScreen(context);
    await tester.pumpAndSettle();
    expect(find.text('Permitir'), findsNothing);

    answer = (_) => false;
    unawaited(android.offerLockScreen(context));
    await tester.pumpAndSettle();
    expect(
      find.text('Ver las llamadas con el teléfono bloqueado'),
      findsOneWidget,
    );
    expect(find.text('Ahora no'), findsOneWidget);
    expect(
      find.text(
        'Permite que Express encienda la pantalla para contestar sin '
        'desbloquear el teléfono.',
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Permitir'));
    await tester.pumpAndSettle();
    expect(opened.last, 'openLockScreenSettings');

    await android.offerLockScreen(context);
    await tester.pumpAndSettle();
    expect(find.text('Permitir'), findsNothing);
  });

  testWidgets('con el permiso ya dado no se ofrece', (tester) async {
    fullScreen = true;
    await tester.pumpWidget(const MaterialApp(home: Scaffold()));
    await StreamCallAndroid().offerLockScreen(
      tester.element(find.byType(Scaffold)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Permitir'), findsNothing);
  });
}
