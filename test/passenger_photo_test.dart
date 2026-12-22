import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:expressdelivery/passenger_photo.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
);

class _Fake implements PassengerPhotoActions {
  _Fake(this.results, {this.state = const PassengerPhotoState(enabled: true)});

  final List<PassengerPhotoResult> results;
  final PassengerPhotoState state;
  final prep = <bool>[];
  final checked = <PassengerPhotoKind>[];
  bool cancel = false;
  int skipped = 0;

  @override
  Future<PassengerPhotoState> fetchState() async => state;
  @override
  Future<Uint8List?> capture(BuildContext context,
      {required bool showPrep}) async {
    prep.add(showPrep);
    return cancel ? null : _png;
  }

  @override
  Future<PassengerPhotoResult> check(
      PassengerPhotoKind kind, Uint8List photo) async {
    checked.add(kind);
    await Future<void>.delayed(const Duration(seconds: 1));
    return results[checked.length - 1];
  }

  @override
  Future<bool> skipFirstPhoto() async {
    skipped++;
    return true;
  }
}

const _ok =
    PassengerPhotoResult(PassengerPhotoDecision.approved, allowed: true);
const _down = PassengerPhotoResult(PassengerPhotoDecision.unavailable);
PassengerPhotoResult _no(String reason) =>
    PassengerPhotoResult(PassengerPhotoDecision.rejected, reason: reason);

class _Opened {
  bool closed = false;
  bool? value;
}

Future<_Opened> _open(
    WidgetTester tester, PassengerPhotoKind kind, _Fake fake) async {
  final opened = _Opened();
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(
      body: Builder(
        builder: (context) => TextButton(
          onPressed: () async {
            opened.value =
                await showPassengerPhotoFlow(context, kind, service: fake);
            opened.closed = true;
          },
          child: const Text('abrir'),
        ),
      ),
    ),
  ));
  await tester.tap(find.text('abrir'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
  return opened;
}

Future<void> _finish(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 1));
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump(const Duration(milliseconds: 500));
}

void main() {
  test('estado y respuestas del servidor', () {
    final first = PassengerPhotoState.fromJson(
        {'enabled': true, 'needs': 'first_photo'});
    expect(first.needs, PassengerPhotoKind.first);
    expect(PassengerPhotoState.fromJson({'enabled': true, 'needs': 'none'}).needs,
        isNull);
    expect(PassengerPhotoResult.fromJson({'ok': false}).decision,
        PassengerPhotoDecision.unavailable);
    // Nunca se aprueba por una respuesta desconocida.
    expect(PassengerPhotoResult.fromJson('x').allowed, isFalse);
    expect(PassengerPhotoResult.fromJson({'ok': true, 'decision': 'raro'})
        .decision, PassengerPhotoDecision.unavailable);
  });

  testWidgets('primer viaje: selfie sin carnet y sigue al viaje',
      (tester) async {
    final fake = _Fake([_ok]);
    final opened = await _open(tester, PassengerPhotoKind.first, fake);
    expect(find.text('Tómate una selfie para tu primer viaje'), findsOneWidget);
    expect(find.textContaining('No necesitas tu carnet.'), findsOneWidget);
    expect(find.textContaining('aceptas los términos'), findsOneWidget);
    await tester.tap(find.text('Tomar selfie'));
    await tester.pump();
    await tester.pump();
    expect(find.text('Comprobando tu foto…'), findsOneWidget);
    await _finish(tester);
    expect(opened.value, isTrue);
    expect(find.text('Foto de perfil guardada.'), findsOneWidget);
  });

  testWidgets('primer viaje: un dibujo se rechaza y pide otra foto',
      (tester) async {
    final fake = _Fake([_no('not_live'), _ok]);
    final opened = await _open(tester, PassengerPhotoKind.first, fake);
    await tester.tap(find.text('Tomar selfie'));
    await _finish(tester);
    expect(find.text('No aceptamos esta foto'), findsOneWidget);
    expect(find.textContaining('No sirven dibujos'), findsOneWidget);
    expect(find.text('Pedir mi viaje sin foto'), findsNothing);
    expect(opened.closed, isFalse);
    await tester.tap(find.text('Tomar otra foto'));
    await _finish(tester);
    expect(fake.prep, [true, false]);
    expect(opened.value, isTrue);
  });

  testWidgets('primer viaje sin servicio: se puede pedir sin foto',
      (tester) async {
    final fake = _Fake([_down]);
    final opened = await _open(tester, PassengerPhotoKind.first, fake);
    await tester.tap(find.text('Tomar selfie'));
    await _finish(tester);
    expect(find.text('No pudimos comprobar tu foto'), findsOneWidget);
    await tester.tap(find.text('Pedir mi viaje sin foto'));
    await tester.pumpAndSettle();
    expect(fake.skipped, 1);
    expect(opened.value, isTrue);
  });

  testWidgets('selfie del día: otra persona no puede pedir', (tester) async {
    final fake = _Fake([_no('mismatch')]);
    final opened = await _open(tester, PassengerPhotoKind.daily, fake);
    expect(find.text('Selfie de hoy'), findsOneWidget);
    expect(find.textContaining('aceptas los términos'), findsNothing);
    await tester.tap(find.text('Tomar selfie'));
    await _finish(tester);
    expect(find.text('No pudimos confirmar que eres tú'), findsOneWidget);
    expect(
        find.text(
            'La cara no coincide con tu foto de perfil. Tu foto de perfil no cambió.'),
        findsOneWidget);
    await tester.tap(find.text('Cerrar'));
    await tester.pumpAndSettle();
    expect(opened.value, isFalse);
  });

  testWidgets('selfie del día: si el servicio falla no se corta el viaje',
      (tester) async {
    final fake = _Fake([
      const PassengerPhotoResult(PassengerPhotoDecision.unavailable,
          allowed: true),
    ]);
    final opened = await _open(tester, PassengerPhotoKind.daily, fake);
    await tester.tap(find.text('Tomar selfie'));
    await _finish(tester);
    expect(opened.value, isTrue);
    expect(find.text('Foto de perfil guardada.'), findsNothing);
  });

  testWidgets('Perfil: al tercer intento sin coincidir queda la foto nueva',
      (tester) async {
    final fake = _Fake([
      _no('mismatch'),
      _no('mismatch'),
      PassengerPhotoResult.fromJson({
        'ok': true,
        'decision': 'approved',
        'reason': 'mismatch',
        'replaced': true,
        'allowed': true,
      }),
    ]);
    final opened = await _open(tester, PassengerPhotoKind.profile, fake);
    await _finish(tester);
    for (var i = 0; i < 2; i++) {
      expect(find.text('Tu foto no coincide'), findsOneWidget);
      expect(find.textContaining('revisión'), findsNothing);
      expect(opened.closed, isFalse);
      await tester.tap(find.text('Tomar otra foto'));
      await _finish(tester);
    }
    expect(fake.prep, [true, false, false]);
    expect(opened.value, isTrue);
    expect(find.text('Esta es ahora tu foto de perfil.'), findsOneWidget);
  });

  testWidgets('selfie del día: al tercer intento no se bloquea el viaje',
      (tester) async {
    final fake = _Fake([
      const PassengerPhotoResult(PassengerPhotoDecision.rejected,
          reason: 'not_live', allowed: true),
    ]);
    final opened = await _open(tester, PassengerPhotoKind.daily, fake);
    await tester.tap(find.text('Tomar selfie'));
    await _finish(tester);
    expect(opened.value, isTrue);
    expect(find.textContaining('Sigue con tu viaje.'), findsOneWidget);
  });

  testWidgets('Perfil: salir de la cámara vuelve sin cambiar nada',
      (tester) async {
    final fake = _Fake([])..cancel = true;
    final opened = await _open(tester, PassengerPhotoKind.profile, fake);
    await tester.pumpAndSettle();
    expect(opened.value, isFalse);
    expect(fake.checked, isEmpty);
  });

  testWidgets('apagado o sin respuesta no cambia el pedido', (tester) async {
    late BuildContext context;
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (c) {
      context = c;
      return const SizedBox();
    })));
    expect(
        await ensurePassengerPhoto(context,
            service: _Fake([], state: const PassengerPhotoState(enabled: false))),
        isNull);
    expect(await ensurePassengerPhoto(context, service: _Fake([])), isTrue);
  });

  testWidgets('retrato: foto comprobada y botón de cámara', (tester) async {
    var taps = 0;
    Widget portrait(VoidCallback? onChange) => MaterialApp(
          home: Center(
            child: PassengerPortrait(
              path: 'u1/profile-1.jpg',
              load: (_) async => _png,
              onChange: onChange,
              fallback: const Icon(Icons.person),
            ),
          ),
        );
    await tester.pumpWidget(portrait(() => taps++));
    await tester.pump();
    expect(find.byKey(const Key('passenger-portrait-photo')), findsOneWidget);
    await tester.tap(find.byKey(const Key('passenger-portrait-change')));
    expect(taps, 1);
    await tester.pumpWidget(portrait(null));
    expect(find.byKey(const Key('passenger-portrait-change')), findsNothing);
  });

  test('servidor: sin atajo, sin interruptor nuevo y con el error corregido',
      () {
    final sql = File(
            'supabase/migrations/20261223000000_foto_pasajero_primer_viaje.sql')
        .readAsStringSync();
    expect(sql, contains('alter policy passenger_profile_insert_self'));
    expect(sql, contains("'passenger_set_profile_photo'"));
    expect(sql, contains("done'' and not v_face_ok then"));
    expect(
        sql,
        contains(
            'revoke all on function public.passenger_photo_apply_v1(uuid, uuid, text, jsonb) from public, anon, authenticated;'));
    expect(sql, isNot(contains('feature_switch_scoped_keys_v1')));
    final edge = File('supabase/functions/passenger-photo-check/index.ts')
        .readAsStringSync();
    expect(edge, contains('/photo/liveness/v2'));
    expect(edge, contains('/photo/similarity'));
    expect(edge, isNot(contains('console.')));
    final sinRevision = File(
            'supabase/migrations/20261223010000_foto_pasajero_sin_revision.sql')
        .readAsStringSync();
    expect(sinRevision, isNot(contains("'review'")));
    expect(sinRevision, isNot(contains('daily_limit')));
    expect(sinRevision, contains('drop column if exists pending_photo_path'));
    expect(edge, isNot(contains('review')));
  });
}
