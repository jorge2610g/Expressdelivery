import 'package:expressdelivery/location_service.dart';
import 'package:expressdelivery/startup_permission_gate.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Apple y Google exigen poder usar la app sin dar la ubicación (guía 5.1.1).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('flutter.baseflow.com/geolocator');
  final calls = <String>[];

  void phone({required int permission, int? answer, bool gps = true}) {
    calls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      return switch (call.method) {
        'checkPermission' => permission,
        'requestPermission' => answer ?? permission,
        'isLocationServiceEnabled' => gps,
        _ => null,
      };
    });
  }

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ExpressLocationService.enteredWithoutLocation = false;
  });

  Future<void> open(WidgetTester tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: ExpressStartupPermissionGate(child: Text('Dentro de Express')),
    ));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));
  }

  // 0 = rechazado, 1 = bloqueado, 2 = mientras se usa.
  testWidgets('quien rechaza la ubicación entra igual y no se le vuelve a pedir',
      (tester) async {
    phone(permission: 0, answer: 0);
    await open(tester);
    expect(find.text('Ahora no'), findsNothing);
    await tester.tap(find.text('Continuar'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Dentro de Express'), findsOneWidget);
    expect(calls.where((c) => c == 'requestPermission').length, 1);

    final position =
        await tester.runAsync(const ExpressLocationService().passivePosition);
    expect(position, isNull);
    expect(calls.where((c) => c == 'requestPermission').length, 1);
  });

  testWidgets('con el permiso bloqueado entra igual', (tester) async {
    phone(permission: 1);
    await open(tester);
    await tester.tap(find.text('Continuar'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Dentro de Express'), findsOneWidget);
    expect(calls, isNot(contains('requestPermission')));
  });

  testWidgets('con el GPS apagado entra igual', (tester) async {
    phone(permission: 2, gps: false);
    await open(tester);
    // Busca la última ubicación guardada; como máximo espera 8 segundos.
    await tester.pump(const Duration(seconds: 9));
    await tester.pump();
    expect(find.text('Dentro de Express'), findsOneWidget);
    expect(ExpressLocationService.enteredWithoutLocation, isTrue);
  });
}
