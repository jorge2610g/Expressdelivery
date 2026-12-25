// Permisos de la llamada: cuándo se piden y en qué orden.
import 'dart:io';

import 'package:expressdelivery/call_overlay_sync.dart';
import 'package:expressdelivery/stream_call_android.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const floating = MethodChannel('express/floating_offers');
  final steps = <String>[];
  var fullScreen = false;
  var notifications = false;
  var calling = false;

  setUp(() {
    steps.clear();
    fullScreen = notifications = calling = false;
    SharedPreferences.setMockInitialValues({});
    TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger
        .setMockMethodCallHandler(floating, (call) async {
          steps.add(call.method);
          return call.method == 'canShowOnLockScreen' ? fullScreen : null;
        });
  });

  Future<BuildContext> app(WidgetTester tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold()));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    return tester.element(find.byType(Scaffold));
  }

  Future<bool> prompt(BuildContext context) => promptStreamCallPermissions(
    context,
    notificationsGranted: () async => notifications,
    requestNotifications: () async => steps.add('notificaciones'),
    callActive: () => calling,
  );

  final title = find.text('Ver las llamadas con el teléfono bloqueado');

  testWidgets(
    'primero las notificaciones y después la hoja, máximo dos veces',
    (tester) async {
      final context = await app(tester);
      for (var time = 1; time <= 2; time++) {
        steps.clear();
        final result = prompt(context);
        await tester.pumpAndSettle();
        expect(steps, ['notificaciones', 'canShowOnLockScreen']);
        expect(title, findsOneWidget);
        expect(
          find.text(
            'Permite que Express encienda la pantalla para contestar sin '
            'desbloquear el teléfono.',
          ),
          findsOneWidget,
        );
        await tester.tap(find.text(time == 1 ? 'Ahora no' : 'Permitir'));
        await tester.pumpAndSettle();
        expect(await result, isTrue);
      }
      expect(steps.last, 'openLockScreenSettings');

      final third = prompt(context);
      await tester.pumpAndSettle();
      expect(title, findsNothing);
      expect(await third, isFalse);
    },
  );

  testWidgets('con permiso o en una llamada no sale la hoja', (tester) async {
    final context = await app(tester);
    notifications = true;
    calling = true;
    expect(await prompt(context), isFalse);
    expect(steps, isEmpty);

    calling = false;
    fullScreen = true;
    expect(await prompt(context), isFalse);
    expect(steps, ['canShowOnLockScreen']);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getInt(callLockScreenOffersKey), isNull);
  });

  test('solo con Stream, al empezar el viaje y sin doble diálogo', () {
    final sync = File('lib/call_overlay_sync.dart').readAsStringSync();
    final prompt = sync.substring(
      sync.indexOf('Future<void> promptOverlayIfNeeded('),
    );
    // Sin Stream no se entra y todo queda como estaba.
    expect(prompt, contains('if (await expressStreamCallsEnabled()) {'));
    expect(sync, contains("'p_key': 'stream_calls_enabled'"));
    expect(prompt, contains('if (shown || !driver) return;'));
    expect(
      prompt.indexOf('if (shown || !driver) return;'),
      lessThan(prompt.indexOf("'Ventana flotante'")),
    );
    // La hoja ya no sale al colgar.
    final native = File('lib/stream_native_call.dart').readAsStringSync();
    expect(native, isNot(contains('LockScreen')));
    expect(sync, isNot(contains('Permission.microphone')));
  });
}
