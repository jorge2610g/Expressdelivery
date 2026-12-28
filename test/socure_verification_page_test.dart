import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:expressdelivery/socure_verification_page.dart';

void main() {
  final manual = find.text('Fotos a mano');
  Future<void> pump(WidgetTester tester, SocureState? state,
      {Future<SocureStart> Function(String?)? start, bool showManual = false}) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: SocureVerificationEntry(
            zoneId: 'zona',
            load: (_) async => state,
            start: start ?? (_) async => const SocureStart.failed('Sin conexión'),
            manual: const Text('Fotos a mano'),
            showManual: showManual,
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('no disponible: solo las fotos a mano', (tester) async {
    await pump(tester, null);
    expect(find.byKey(const Key('socure-entry')), findsNothing);
    expect(find.textContaining('Socure'), findsNothing);
    expect(manual, findsOneWidget);
  });

  testWidgets('disponible: abre la pantalla y muestra el error sin bloquear',
      (tester) async {
    String? zone;
    await pump(tester, const SocureState(null), start: (z) async {
      zone = z;
      return SocureStart.failed(socureMessage('monthly_cap'));
    });
    expect(manual, findsNothing);
    await tester.tap(find.text('Verifica tu identidad'));
    await tester.pumpAndSettle();
    expect(zone, 'zona');
    expect(find.textContaining('Sigue con tu registro'), findsOneWidget);
    await tester.tap(find.text('Subir fotos a mano'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('socure-entry')), findsOneWidget);
    expect(manual, findsOneWidget);
  });

  testWidgets('aceptado: identidad verificada y sin volver a empezar',
      (tester) async {
    await pump(tester, const SocureState('accepted'));
    await tester.tap(find.text('Identidad verificada'));
    await tester.pumpAndSettle();
    expect(find.text('Intentar otra vez'), findsNothing);
  });

  testWidgets('las fotos de Socure rellenan el formulario', (tester) async {
    SocurePhotos? got;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SocureVerificationEntry(
          zoneId: 'zona',
          load: (_) async => const SocureState('accepted', SocurePhotos('f', 'r', 's')),
          manual: const Text('Fotos a mano'),
          onPhotos: (photos, _) => got = photos,
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect([got?.front, got?.back, got?.selfie], ['f', 'r', 's']);
    expect(find.textContaining('ya están cargadas'), findsOneWidget);
    expect(manual, findsOneWidget);
    expect(SocurePhotos.from({'front': 'f', 'back': 'r'}), isNull);
    expect(
        SocurePhotos.from({'front': 'f', 'back': 'r', 'selfie': 's', 'expires_on': '2030-05-01'})
            ?.expiresOn,
        DateTime(2030, 5));
  });

  // La página sola, con un marco de mentira; `status` es lo que responde la base.
  Future<({List<int> starts, List<bool> fallback, List<bool> closed, VoidCallback done})> page(
      WidgetTester tester, String? Function() status,
      {bool native = false}) async {
    final starts = <int>[];
    final fallback = <bool>[];
    final closed = <bool>[];
    VoidCallback? done;
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () => Navigator.of(context).push<void>(MaterialPageRoute(
            builder: (_) => SocureVerificationPage(
              zoneId: 'zona',
              load: (_) async => SocureState(status()),
              start: (_) async {
                starts.add(1);
                return SocureStart(Uri.parse('https://verify.socure.com/#/dv/x'));
              },
              onFallback: () => fallback.add(true),
              frame: (_, onDone) {
                done = onDone;
                return native ? null : const Text('Socure dentro');
              },
              openTab: (_) async => true,
              closeTab: () async => closed.add(true),
            ),
          )),
          child: const Text('Subir documento'),
        ),
      ),
    ));
    await tester.tap(find.text('Subir documento'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    return (starts: starts, fallback: fallback, closed: closed, done: () => done?.call());
  }

  testWidgets('al tocar se abre Socure dentro de Express y vuelve solo al terminar',
      (tester) async {
    String? status;
    final p = await page(tester, () => status);
    expect(p.starts, hasLength(1));
    expect(find.text('Socure dentro'), findsOneWidget);
    expect(find.textContaining('Empezar'), findsNothing);
    status = 'pending';
    p.done();
    await tester.pump();
    expect(find.text('Socure dentro'), findsNothing);
    expect(find.textContaining('Estamos revisando'), findsOneWidget);
    status = 'accepted';
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    expect(find.text('Subir documento'), findsOneWidget);
    expect(p.fallback, isEmpty);
    expect(p.starts, hasLength(1));
  });

  testWidgets('el resultado cierra Socure aunque no avise que terminó', (tester) async {
    String? status = 'pending';
    await page(tester, () => status);
    expect(find.text('Socure dentro'), findsOneWidget);
    status = 'rejected';
    await tester.pump(const Duration(seconds: 4));
    await tester.pump();
    expect(find.text('Socure dentro'), findsNothing);
    expect(find.textContaining('No pudimos verificar'), findsOneWidget);
    expect(find.text('Intentar otra vez'), findsOneWidget);
  });

  testWidgets('rechazado: no gasta otra verificación sin que lo pida', (tester) async {
    final p = await page(tester, () => 'rejected');
    await tester.pumpAndSettle();
    expect(p.starts, isEmpty);
    await tester.tap(find.text('Intentar otra vez'));
    await tester.pump();
    await tester.pump();
    expect(p.starts, hasLength(1));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('sin marco usa la ventana integrada y la cierra al tener resultado', (tester) async {
    String? status = 'pending';
    final p = await page(tester, () => status, native: true);
    expect(find.text('Abrir otra vez'), findsOneWidget);
    await tester.tap(find.text('Ya terminé, revisar resultado'));
    await tester.pump();
    expect(find.textContaining('Estamos revisando'), findsOneWidget);
    expect(p.closed, isEmpty);
    status = 'accepted';
    await tester.pump(const Duration(seconds: 10));
    expect(p.closed, [true]);
    await tester.pumpWidget(const SizedBox());
  });

  // «Documento de identidad» en «Vehículo y documentos».
  testWidgets('activo: directo a Socure; apagado o terminado: el formulario', (tester) async {
    SocureState? state;
    bool? form;
    var starts = 0;
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () async => form = await socureFirst(context, state,
              load: (_) async => state,
              start: (_) async {
                starts++;
                return const SocureStart.failed('Sin conexión');
              }),
          child: const Text('Documento de identidad'),
        ),
      ),
    ));
    Future<void> tap() async {
      form = null;
      await tester.tap(find.text('Documento de identidad'));
      await tester.pumpAndSettle();
    }

    for (final off in [
      null,
      const SocureState('accepted'),
      const SocureState('review'),
      const SocureState('rejected', SocurePhotos('f', 'r', 's')),
    ]) {
      state = off;
      await tap();
      expect(form, isTrue);
      expect(find.byType(SocureVerificationPage), findsNothing);
    }
    expect(starts, 0);

    state = const SocureState(null);
    await tap();
    expect(starts, 1);
    expect(find.byType(SocureVerificationPage), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(form, isFalse); // vuelve a la lista, sin otra pantalla

    await tap();
    await tester.tap(find.text('Subir fotos a mano'));
    await tester.pumpAndSettle();
    expect(form, isTrue);
  });

  testWidgets('mientras Socure responde sigue en la lista, sin pantalla de Express', (tester) async {
    final answer = Completer<SocureStart>();
    var starts = 0;
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () => socureFirst(context, const SocureState(null),
              load: (_) async => const SocureState(null),
              start: (_) {
                starts++;
                return answer.future;
              }),
          child: const Text('Documento de identidad'),
        ),
      ),
    ));
    await tester.tap(find.text('Documento de identidad'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Documento de identidad'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    expect(find.byType(SocureVerificationPage), findsNothing);
    // Otro toque mientras espera no inicia (ni paga) otra verificación.
    await tester.tap(find.text('Documento de identidad'), warnIfMissed: false);
    await tester.pump();
    expect(starts, 1);

    answer.complete(const SocureStart.failed('Sin conexión'));
    await tester.pumpAndSettle();
    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(find.text('Sin conexión'), findsOneWidget);
    expect(starts, 1);
  });

  testWidgets('aprobado y guardado por el servidor: vuelve a la lista sin formulario', (tester) async {
    var state = const SocureState(null);
    bool? form;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () async => form = await socureFirst(context, state,
                load: (_) async => state,
                start: (_) async => SocureStart(Uri.parse('https://verify.socure.com/#/dv/x')),
                frame: (_, __) => const Text('Socure dentro')),
            child: const Text('Documento de identidad'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('Documento de identidad'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    state = const SocureState('accepted', null, true);
    await tester.pump(const Duration(seconds: 4));
    await tester.pump(const Duration(milliseconds: 600));
    expect(form, isFalse);
    expect(find.byType(SocureVerificationPage), findsNothing);
    expect(find.textContaining('ya quedó guardado'), findsOneWidget);
  });

  testWidgets('con Socure ya iniciado se ve desde el primer cuadro', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: SocureVerificationPage(
        zoneId: 'zona',
        load: (_) async => const SocureState('pending'),
        first: SocureStart(Uri.parse('https://verify.socure.com/#/dv/x')),
        frame: (_, __) => const Text('Socure dentro'),
      ),
    ));
    expect(find.text('Socure dentro'), findsOneWidget);
    expect(find.textContaining('Abriendo'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('si Socure se apaga justo al tocar, sigue el camino de siempre', (tester) async {
    bool? form;
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () async =>
              form = await socureFirst(context, const SocureState(null), load: (_) async => null),
          child: const Text('Documento de identidad'),
        ),
      ),
    ));
    await tester.tap(find.text('Documento de identidad'));
    await tester.pumpAndSettle();
    expect(form, isTrue);
    expect(find.byType(SocureVerificationPage), findsNothing);
  });

  testWidgets('el formulario ya abierto muestra las fotos a mano', (tester) async {
    await pump(tester, const SocureState(null), showManual: true);
    expect(find.byType(SocureVerificationPage), findsNothing);
    expect(manual, findsOneWidget);
  });

  test('cuándo salen las fotos a mano', () {
    expect(socureNeedsManual(null), isTrue);
    expect(socureNeedsManual(const SocureState(null)), isFalse);
    expect(socureNeedsManual(const SocureState('pending')), isFalse);
    expect(socureNeedsManual(const SocureState(null), fallback: true), isTrue);
    for (final status in ['accepted', 'rejected', 'review', 'error']) {
      expect(socureNeedsManual(SocureState(status)), isTrue, reason: status);
    }
  });
}
