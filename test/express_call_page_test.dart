import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:expressdelivery/express_call_page.dart';

Widget _wrap(Widget child) => MaterialApp(home: Scaffold(body: child));

void main() {
  testWidgets('llamando: texto de la web y cancelar', (tester) async {
    var cancelled = false;
    await tester.pumpWidget(_wrap(ExpressCallPage(
      phase: ExpressCallPagePhase.calling,
      name: 'Ana Pérez',
      onCancel: () => cancelled = true,
    )));
    expect(find.text('EXPRESS · LLAMADA DE VOZ'), findsOneWidget);
    expect(find.text('Ana Pérez'), findsOneWidget);
    expect(find.text('A'), findsOneWidget);
    expect(find.text('Llamando… esperando que conteste'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('call-cancel')));
    expect(cancelled, isTrue);
  });

  testWidgets('entrante: Rechazar y Contestar', (tester) async {
    var accepted = false, declined = false;
    await tester.pumpWidget(_wrap(ExpressCallPage(
      phase: ExpressCallPagePhase.incoming,
      name: 'Luis',
      onAccept: () => accepted = true,
      onDecline: () => declined = true,
    )));
    expect(find.text('Te está llamando'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('call-accept')));
    await tester.tap(find.byKey(const ValueKey('call-decline')));
    expect(accepted && declined, isTrue);
    expect(find.text('Rechazar'), findsOneWidget);
    expect(find.text('Contestar'), findsOneWidget);
  });

  testWidgets('en llamada: cronómetro, silenciar, altavoz y colgar',
      (tester) async {
    final taps = <String>[];
    await tester.pumpWidget(_wrap(ExpressCallPage(
      phase: ExpressCallPagePhase.active,
      name: 'Luis',
      elapsed: '01:05',
      muted: true,
      onMute: () => taps.add('mute'),
      onSpeaker: () => taps.add('speaker'),
      onHangUp: () => taps.add('hangup'),
    )));
    expect(find.text('En llamada'), findsOneWidget);
    expect(find.text('01:05'), findsOneWidget);
    expect(find.text('Activar mic.'), findsOneWidget);
    expect(find.text('Altavoz'), findsOneWidget);
    expect(find.text('Colgar'), findsOneWidget);
    for (final key in ['call-mute', 'call-speaker', 'call-hangup']) {
      await tester.tap(find.byKey(ValueKey(key)));
    }
    expect(taps, ['mute', 'speaker', 'hangup']);
  });

  testWidgets('estado personalizado: Reconectando…', (tester) async {
    await tester.pumpWidget(_wrap(const ExpressCallPage(
      phase: ExpressCallPagePhase.active,
      name: 'Luis',
      status: 'Reconectando…',
    )));
    expect(find.text('Reconectando…'), findsOneWidget);
  });

  test('estado según la sala de ZEGO', () {
    expect(expressCallStatusFor('Reconnecting'), 'Reconectando…');
    expect(expressCallStatusFor('ReconnectFailed'), 'Reconectando…');
    expect(expressCallStatusFor('Logining'), 'Conectando audio…');
    expect(expressCallStatusFor('Logined'), 'En llamada');
  });
}
