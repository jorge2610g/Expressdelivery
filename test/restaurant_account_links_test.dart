import 'dart:async';

import 'package:expressdelivery/core/session_closed_guard.dart';
import 'package:expressdelivery/restaurant_account_links.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<List<Uri>> pump(WidgetTester tester, {bool works = true}) async {
    final opened = <Uri>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MerchantAccountLinks(
            open: (uri) async {
              opened.add(uri);
              return works;
            },
          ),
        ),
      ),
    );
    return opened;
  }

  testWidgets('la política abre su página', (tester) async {
    final opened = await pump(tester);
    await tester.tap(find.text('Política de privacidad'));
    await tester.pumpAndSettle();
    expect(opened, [kMerchantPrivacyUrl]);
  });

  testWidgets('eliminar la cuenta explica antes y cancelar no abre nada', (
    tester,
  ) async {
    final opened = await pump(tester);
    await tester.tap(find.text('Eliminar mi cuenta'));
    await tester.pumpAndSettle();
    expect(find.textContaining('máximo de 30 días'), findsOneWidget);
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(opened, isEmpty);

    await tester.tap(find.text('Eliminar mi cuenta'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pedir eliminación'));
    await tester.pumpAndSettle();
    expect(opened, [kMerchantDeleteAccountUrl]);
  });

  testWidgets('si no se puede abrir, dice la dirección', (tester) async {
    await pump(tester, works: false);
    await tester.tap(find.text('Política de privacidad'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('expressviajes.online/aliados/privacidad/'),
      findsOneWidget,
    );
  });

  group('con sesión', () {
    Map<String, dynamic> check({
      List<Map<String, dynamic>> blocks = const [],
    }) => {
      'can_delete': blocks.isEmpty,
      'closes_merchants': ['La Esquina'],
      'keeps_merchants': ['El Puerto'],
      'also_express': true,
      'blocks': blocks,
    };

    late List<String> calls;
    var deletedRuns = 0;
    setUp(() {
      calls = [];
      deletedRuns = 0;
    });

    Future<void> open(WidgetTester tester, MerchantAccountCall call) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MerchantDeleteAccountButton(
              onDeleted: () async => deletedRuns++,
              call: (body) {
                calls.add(body['action'] as String);
                return call(body);
              },
            ),
          ),
        ),
      );
      await tester.tap(find.text('Eliminar mi cuenta'));
      await tester.pumpAndSettle();
    }

    FilledButton confirmButton(WidgetTester tester) =>
        tester.widget<FilledButton>(find.byType(FilledButton).last);

    testWidgets('con pendientes dice qué falta y no deja borrar', (
      tester,
    ) async {
      await open(
        tester,
        (_) async => check(
          blocks: [
            {'code': 'active_orders', 'merchant': 'La Esquina', 'count': 2},
            {'code': 'pending_settlement', 'merchant': 'La Esquina'},
          ],
        ),
      );
      expect(
        find.text(
          'Tienes 2 pedidos en curso en La Esquina. Termínalos primero.',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('Revísalos en Pagos'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      expect(find.text('Eliminar definitivamente'), findsNothing);
      await tester.tap(find.text('Entendido'));
      await tester.pumpAndSettle();
      expect(calls, ['check']);
      expect(deletedRuns, 0);
    });

    testWidgets('solo borra al escribir ELIMINAR, una sola vez, y avisa', (
      tester,
    ) async {
      final server = Completer<Map<String, dynamic>>();
      await open(
        tester,
        (body) async =>
            body['action'] == 'check' ? check() : await server.future,
      );
      expect(find.text('Se cierra La Esquina.'), findsOneWidget);
      expect(find.text('El Puerto seguirá funcionando con su equipo.'),
          findsOneWidget);
      expect(find.textContaining('cuenta de Express con este mismo correo'), findsOneWidget);
      expect(confirmButton(tester).onPressed, isNull);
      await tester.enterText(find.byType(TextField), 'eliminar');
      await tester.pump();
      expect(confirmButton(tester).onPressed, isNull);
      await tester.enterText(find.byType(TextField), 'ELIMINAR');
      await tester.pump();
      await tester.tap(find.text('Eliminar definitivamente'));
      await tester.pump();
      // Mientras borra no se puede repetir ni cerrar.
      expect(SessionClosedGuard.instance.expectingClose, isTrue);
      expect(confirmButton(tester).onPressed, isNull);
      await tester.tap(find.byType(FilledButton).last, warnIfMissed: false);
      await tester.tapAt(const Offset(5, 5));
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(find.byType(AlertDialog), findsOneWidget);
      server.complete({'deleted': true});
      await tester.pumpAndSettle();
      expect(calls, ['check', 'delete']);
      expect(deletedRuns, 1);
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('Tu cuenta fue eliminada.'), findsOneWidget);
      expect(SessionClosedGuard.instance.expectingClose, isFalse);
    });

    testWidgets('si la revisión falla se puede reintentar', (tester) async {
      var fail = true;
      await open(tester, (_) async {
        if (fail) throw Exception('sin red');
        return check();
      });
      expect(find.text('No se pudo revisar tu cuenta.'), findsOneWidget);
      fail = false;
      await tester.tap(find.text('Reintentar'));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsOneWidget);
    });

    testWidgets('si el borrado falla avisa y no cierra la sesión', (
      tester,
    ) async {
      await open(tester, (body) async {
        if (body['action'] == 'delete') throw Exception('sin red');
        return check();
      });
      await tester.enterText(find.byType(TextField), 'ELIMINAR');
      await tester.pump();
      await tester.tap(find.text('Eliminar definitivamente'));
      await tester.pumpAndSettle();
      expect(
        find.text('No se pudo eliminar. Inténtalo otra vez.'),
        findsOneWidget,
      );
      expect(deletedRuns, 0);
      expect(SessionClosedGuard.instance.expectingClose, isFalse);
    });

    testWidgets('en 360 px con el teclado abierto se llega al botón', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      addTearDown(tester.view.reset);
      await open(tester, (_) async => check());
      await tester.ensureVisible(find.byType(TextField));
      await tester.enterText(find.byType(TextField), 'ELIMINAR');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(confirmButton(tester).onPressed, isNotNull);
      expect(find.text('Eliminar definitivamente').hitTestable(), findsOneWidget);
    });
  });
}
