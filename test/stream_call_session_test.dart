// Estados de la llamada de Stream en Android con un motor falso.
import 'dart:async';

import 'package:expressdelivery/express_call_page.dart';
import 'package:expressdelivery/stream_call_screen.dart';
import 'package:expressdelivery/stream_call_session.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeEngine implements StreamCallEngine {
  final controller = StreamController<StreamCallSignal>.broadcast(sync: true);
  final actions = <String>[];
  Completer<void>? connecting;
  bool failConnect = false;

  void send(StreamCallSignal signal) => controller.add(signal);

  @override
  Stream<StreamCallSignal> get signals => controller.stream;
  @override
  Future<void> connect() async {
    actions.add('connect');
    await connecting?.future;
    if (failConnect) throw StateError('stream_unavailable');
  }

  @override
  Future<void> reject(String reason) async => actions.add('reject:$reason');
  @override
  Future<void> hangUp() async => actions.add('hangUp');
  @override
  Future<void> leave() async => actions.add('leave');
  @override
  Future<bool> setMuted(bool muted) async => true;
  @override
  Future<bool> setSpeaker(bool on) async => true;
  @override
  void dispose() => actions.add('dispose');
}

void main() {
  late FakeEngine engine;
  late List<String> events;

  setUp(() {
    engine = FakeEngine();
    events = [];
  });

  StreamCallSession session({bool incoming = true, String? microphone}) =>
      StreamCallSession(
        callID: 'c_1',
        name: 'Ana',
        incoming: incoming,
        engine: engine,
        report: (event, id) => events.add('$event:$id'),
        askMicrophone: () async => microphone,
      );

  testWidgets('entrante: contestar, hablar y colgar', (tester) async {
    final call = session();
    expect(call.phase, ExpressCallPagePhase.incoming);
    // La otra persona ya está dentro, pero todavía no se contestó.
    engine.send(StreamCallSignal.peerJoined);
    expect(call.phase, ExpressCallPagePhase.incoming);
    expect(call.elapsed, '');
    events.clear();

    await call.accept();
    expect(call.phase, ExpressCallPagePhase.active);
    expect(call.connected, isTrue);
    await tester.pump(const Duration(seconds: 61));
    expect(call.elapsed, '01:01');
    await call.toggleMute();
    await call.toggleSpeaker();
    expect([call.muted, call.speakerOn], [true, true]);

    await call.hangUp();
    expect(events, ['accepted:c_1', 'ended:c_1']);
    expect(engine.actions, ['connect', 'hangUp', 'dispose']);
  });

  testWidgets('saliente: «En llamada» solo cuando el otro entra', (
    tester,
  ) async {
    final call = session(incoming: false);
    await call.start();
    expect(call.phase, ExpressCallPagePhase.calling);
    await tester.pump(const Duration(seconds: 5));
    expect(call.elapsed, '');

    engine.send(StreamCallSignal.peerJoined);
    expect(call.phase, ExpressCallPagePhase.active);
    expect(events, ['accepted:c_1']);
    engine.send(StreamCallSignal.peerLeft);
    expect(call.closed, isTrue);
    expect(events, ['accepted:c_1', 'ended:c_1']);
  });

  testWidgets('rechazar y cancelar, una sola vez', (tester) async {
    final incoming = session();
    unawaited(incoming.decline());
    await incoming.decline();
    await incoming.accept();
    expect(events, ['declined:c_1']);
    expect(engine.actions, ['reject:decline', 'dispose']);

    events.clear();
    engine = FakeEngine();
    final outgoing = session(incoming: false);
    await outgoing.cancel();
    await outgoing.cancel();
    expect(events, ['cancelled:c_1']);
    expect(engine.actions, ['reject:cancel', 'dispose']);
  });

  testWidgets('sin respuesta vence y queda como perdida', (tester) async {
    final outgoing = session(incoming: false);
    await tester.pump(const Duration(seconds: 31));
    expect(outgoing.closed, isTrue);
    expect(events, ['missed:c_1']);
    expect(engine.actions, ['reject:timeout', 'dispose']);

    events.clear();
    engine = FakeEngine();
    final incoming = session();
    await tester.pump(const Duration(seconds: 36));
    expect(incoming.closed, isTrue);
    expect(events, ['missed:c_1']);
  });

  testWidgets('cuelga o rechaza la otra persona', (tester) async {
    final incoming = session();
    engine.send(StreamCallSignal.cancelled);
    expect(incoming.closed, isTrue);
    expect(events, ['cancelled:c_1']);

    events.clear();
    engine = FakeEngine();
    final outgoing = session(incoming: false);
    engine.send(StreamCallSignal.declined);
    expect(outgoing.closed, isTrue);
    expect(events, ['declined:c_1']);

    events.clear();
    engine = FakeEngine();
    session();
    // Contestada en otro aparato: se cierra sin registrar nada.
    engine.send(StreamCallSignal.answeredElsewhere);
    expect(events, isEmpty);
  });

  testWidgets('doble toque en «Contestar» conecta una vez', (tester) async {
    engine.connecting = Completer<void>();
    final call = session();
    final first = call.accept();
    await call.accept();
    await tester.pump();
    await call.accept();
    engine.connecting!.complete();
    await first;
    expect(engine.actions, ['connect']);
    await call.hangUp();
  });

  testWidgets('sin micrófono no se contesta y se explica', (tester) async {
    final call = session(microphone: 'Permite el micrófono para contestar.');
    await call.accept();
    expect(call.phase, ExpressCallPagePhase.incoming);
    expect(call.status, 'Permite el micrófono para contestar.');
    expect(engine.actions, isEmpty);
    await call.decline();
  });

  testWidgets('el tiempo máximo del servidor corta la llamada', (tester) async {
    final call = session(incoming: false);
    await call.start();
    engine.send(StreamCallSignal.peerJoined);
    await tester.pump(const Duration(minutes: 5));
    expect(call.closed, isTrue);
    expect(events.last, 'ended:c_1');
  });

  testWidgets('la saliente que no conecta falla sin registrar otro evento', (
    tester,
  ) async {
    engine.failConnect = true;
    final call = session(incoming: false);
    await expectLater(call.start(), throwsStateError);
    expect(call.closed, isTrue);
    expect(events, isEmpty);
  });

  testWidgets('la pantalla va encima de todo y atrás no la cierra', (
    tester,
  ) async {
    ExpressStreamCallScreen.attach();
    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigator,
        home: const Scaffold(body: Text('inicio')),
      ),
    );
    final call = session();
    ExpressStreamCallScreen.show(navigator, call);
    await tester.pump();
    expect(find.text('Te está llamando'), findsOneWidget);
    expect(find.text('Ana'), findsOneWidget);

    navigator.currentState!.push(
      MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: Text('otra')),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    await tester.binding.handlePopRoute();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('otra'), findsOneWidget);
    expect(find.byType(ExpressCallPage), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('call-decline')));
    await tester.pump();
    expect(find.byType(ExpressCallPage), findsNothing);
    expect(events, ['declined:c_1']);
  });
}
