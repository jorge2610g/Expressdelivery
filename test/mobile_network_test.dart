import 'dart:async';
import 'package:expressdelivery/avisos_page.dart';
import 'package:expressdelivery/push_registration.dart';
import 'package:expressdelivery/services/express_service.dart';
import 'package:expressdelivery/view_request.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _Service extends ExpressService {
  @override
  String userId = 'a';
  @override
  String runtimeChannel = 'preview';
  int calls = 0;
  @override
  Future<int> unreadAnnouncementsCount() async => ++calls;
}

void main() {
  testWidgets('Un contador por menú, cuenta y entorno', (tester) async {
    final service = _Service();
    Future<void> show() async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AvisosMenuTile(service: service, onTap: () {}),
          ),
        ),
      );
      await tester.pump();
    }

    for (var i = 0; i < 10; i++) {
      await show();
    }
    expect(service.calls, 1);
    expect(find.text('1'), findsOneWidget);
    service.userId = 'b';
    await show();
    expect(find.text('2'), findsOneWidget);
    service.runtimeChannel = 'production';
    await show();
    expect(service.calls, 3);
    await tester.pumpWidget(const SizedBox());
    await show();
    expect(service.calls, 4);
  });

  testWidgets(
    'Conserva mensajes en vivo y descarta el historial al cambiar de chat',
    (tester) async {
      var opens = 0;
      final a = StreamController<String>();
      final b = StreamController<String>();
      Future<void> show(String id) => tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: ViewRequest<String>(
            key: ValueKey(id),
            open: () {
              opens++;
              return id == 'a' ? a.stream : b.stream;
            },
            builder: (_, snap) => Text(snap.data ?? 'espera'),
          ),
        ),
      );
      await show('a');
      a.add('uno');
      await tester.pumpAndSettle();
      await show('a');
      expect(opens, 1);
      a.add('dos');
      await tester.pumpAndSettle();
      expect(find.text('dos'), findsOneWidget);
      await show('b');
      expect(find.text('dos'), findsNothing);
      expect(a.hasListener, isFalse);
      expect(opens, 2);
      await tester.pumpWidget(const SizedBox());
      expect(b.hasListener, isFalse);
      addTearDown(a.close);
      addTearDown(b.close);
    },
  );

  testWidgets('Cambiar revision reabre la suscripcion sin perder el dato', (
    tester,
  ) async {
    var opens = 0;
    final controllers = <StreamController<String>>[];
    final states = <ConnectionState>[];
    Future<void> show(int rev) => tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: ViewRequest<String>(
          key: const ValueKey('chat'),
          revision: rev,
          open: () {
            opens++;
            final c = StreamController<String>();
            controllers.add(c);
            return c.stream;
          },
          builder: (_, snap) {
            states.add(snap.connectionState);
            final spinner =
                snap.connectionState == ConnectionState.waiting && !snap.hasData;
            return Text(spinner ? 'spinner' : (snap.data ?? 'vacio'));
          },
        ),
      ),
    );
    await show(0);
    controllers[0].add('uno');
    await tester.pumpAndSettle();
    expect(find.text('uno'), findsOneWidget);
    await show(0);
    expect(opens, 1);
    await show(1);
    expect(opens, 2);
    expect(controllers[0].hasListener, isFalse);
    expect(controllers[1].hasListener, isTrue);
    expect(find.text('uno'), findsOneWidget);
    expect(find.text('spinner'), findsNothing);
    controllers[1].add('dos');
    await tester.pumpAndSettle();
    expect(find.text('dos'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    expect(controllers[1].hasListener, isFalse);
    for (final c in controllers) {
      addTearDown(c.close);
    }
  });

  test(
    'Agrupa registros simultáneos solo con sesión, canal y token idénticos',
    () async {
      final reg = PushRegistrations();
      final ready = Completer<bool>();
      int calls = 0;
      Future<bool> run({
        String session = 'a',
        String channel = 'preview',
        String token = 'x',
      }) => reg.register(
        session: session,
        channel: channel,
        token: token,
        send: () {
          calls++;
          return ready.future;
        },
      );
      final tasks = [
        for (var i = 0; i < 10; i++) run(),
        run(session: 'b'),
        run(channel: 'production'),
        run(token: 'y'),
      ];
      expect(calls, 4);
      ready.complete(false);
      expect(await Future.wait(tasks), everyElement(isFalse));
      await run();
      expect(calls, 5);
    },
  );
  test('Un error permite reintentar la misma inscripción', () async {
    final reg = PushRegistrations();
    Future<bool> run(Future<bool> Function() send) =>
        reg.register(session: 's', channel: 'c', token: 't', send: send);
    await expectLater(run(() => throw StateError('offline')), throwsStateError);
    expect(await run(() async => true), isTrue);
    expect(await run(() async => false), isFalse);
  });
}
