// Aviso de conductor lejos y suspensión por cancelar después de aceptar esperar.
import 'dart:io';

import 'package:expressdelivery/driver_service_sheets.dart';
import 'package:expressdelivery/far_driver_dialogs.dart';
import 'package:expressdelivery/services/express_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _Service extends ExpressService {
  Map<String, dynamic> notice = const {'suspends': false};
  Map<String, dynamic> suspension = const {'suspended': false};
  bool fail = false;

  @override
  Future<Map<String, dynamic>> farDriverCancelNotice(String tripId) async {
    if (fail) throw StateError('sin red');
    return notice;
  }

  @override
  Future<Map<String, dynamic>> myWaitSuspension() async => suspension;
}

void main() {
  Future<BuildContext> host(WidgetTester tester,
      {Brightness brightness = Brightness.light}) async {
    late BuildContext context;
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(brightness: brightness),
      home: Builder(builder: (c) {
        context = c;
        return const Scaffold();
      }),
    ));
    return context;
  }

  Future<void> tap(WidgetTester tester, String text) async {
    await tester.ensureVisible(find.text(text));
    await tester.tap(find.text(text));
    await tester.pumpAndSettle();
  }

  test('umbral de 3 km y fórmula de minutos', () {
    expect(isFarDriverDistance(null), isFalse);
    expect(isFarDriverDistance(2.9), isFalse);
    expect(isFarDriverDistance(3), isTrue);
    expect(farDriverEtaMinutes(3), 9);
    expect(farDriverEtaMinutes(3.36), 10);
    expect(farDriverEtaMinutes(3.4), 10);
    expect(farDriverEtaMinutes(5), 13);
  });

  test('texto de la fecha en la hora del teléfono', () {
    final now = DateTime(2027, 1, 10, 20, 0);
    expect(waitSuspensionUntilText(DateTime(2027, 1, 10, 23, 5), now),
        'Hoy a las 23:05');
    expect(waitSuspensionUntilText(DateTime(2027, 1, 11, 15, 40), now),
        'Mañana a las 15:40');
    expect(waitSuspensionUntilText(DateTime(2027, 1, 13, 9, 0), now),
        'El 13/1 a las 09:00');
  });

  for (final brightness in Brightness.values) {
    testWidgets('pasajero: los dos botones (${brightness.name})', (tester) async {
      final context = await host(tester, brightness: brightness);
      for (final entry in const {
        'Sí, lo espero': FarDriverChoice.proceed,
        'Buscar otro conductor': FarDriverChoice.other,
      }.entries) {
        final result = showPassengerFarDriverDialog(context,
            distanceKm: 3.4, available: () => true);
        await tester.pumpAndSettle();
        expect(find.text('Este conductor está lejos'), findsOneWidget);
        expect(find.text('3.4 km'), findsOneWidget);
        expect(find.text('10 min'), findsOneWidget);
        expect(
            find.text(
                'Si lo aceptas y después cancelas por la espera, tu cuenta se suspende por 1 día.'),
            findsOneWidget);
        await tap(tester, entry.key);
        expect(await result, entry.value);
      }
    });
  }

  testWidgets('la ventana se cierra sola cuando la oferta vence', (tester) async {
    final context = await host(tester);
    var open = true;
    final result = showPassengerFarDriverDialog(context,
        distanceKm: 4, available: () => open);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('Sí, lo espero'), findsOneWidget);
    open = false;
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('Sí, lo espero'), findsNothing);
    expect(await result, FarDriverChoice.expired);
  });

  testWidgets('conductor: voy a ir o dejar pasar', (tester) async {
    final context = await host(tester, brightness: Brightness.dark);
    for (final entry in const {
      'Sí, voy a ir': FarDriverChoice.proceed,
      'Dejar pasar': FarDriverChoice.other,
    }.entries) {
      final result = showDriverFarPickupDialog(context,
          distanceKm: 3.4, available: () => true);
      await tester.pumpAndSettle();
      expect(find.text('Estás lejos del pasajero'), findsOneWidget);
      expect(
          find.text(
              'Si ofertas, el pasajero verá que tardas unos 10 minutos.'),
          findsOneWidget);
      expect(find.text('Oferta solo si vas a ir directo a recogerlo.'),
          findsOneWidget);
      await tap(tester, entry.key);
      expect(await result, entry.value);
    }
  });

  testWidgets('conductor: variante de precio fijo', (tester) async {
    final context = await host(tester);
    final result = showDriverFarPickupDialog(context,
        distanceKm: 3.4, available: () => true, fixedPrice: true);
    await tester.pumpAndSettle();
    expect(find.text('Este pasajero está muy lejos'), findsOneWidget);
    expect(find.text('10 min'), findsOneWidget);
    expect(find.text('¿Quieres aceptar el viaje?'), findsOneWidget);
    expect(
        find.text(
            'Si cancelas, o si el pasajero cancela por la espera, quedas inactivo por 1 día.'),
        findsOneWidget);
    expect(find.text('Sí, voy a ir'), findsOneWidget);
    await tap(tester, 'Dejar pasar');
    expect(await result, FarDriverChoice.other);
  });

  testWidgets('conductor: la hoja de cancelar avisa la inactividad',
      (tester) async {
    const warning = 'Si cancelas ahora, quedas inactivo por 1 día.';
    final context = await host(tester);
    for (final shown in [null, warning]) {
      showDriverCancelReason(context, 'viaje', warning: shown);
      await tester.pumpAndSettle();
      expect(find.text(warning), shown == null ? findsNothing : findsOneWidget);
      await tap(tester, 'Seguir viaje');
    }
  });

  testWidgets('conductor: aviso de inactividad y de cuenta suspendida',
      (tester) async {
    final context = await host(tester);
    var support = 0;
    showDriverFarSuspensionNotice(context,
        until: DateTime.now().add(const Duration(days: 1)),
        requiresAdmin: false,
        onSupport: () => support++);
    await tester.pumpAndSettle();
    expect(find.text('Estás inactivo por 1 día'), findsOneWidget);
    expect(find.textContaining('conectarte mañana a las'), findsOneWidget);
    await tap(tester, 'Entendido');
    expect(support, 0);

    showDriverFarSuspensionNotice(context,
        until: DateTime.now().add(const Duration(days: 1)),
        requiresAdmin: false,
        passengerCancelled: true,
        onSupport: () => support++);
    await tester.pumpAndSettle();
    expect(find.textContaining('El pasajero canceló por la espera'),
        findsOneWidget);
    await tap(tester, 'Entendido');

    showDriverFarSuspensionNotice(context,
        until: null, requiresAdmin: true, onSupport: () => support++);
    await tester.pumpAndSettle();
    expect(find.text('Cuenta suspendida'), findsOneWidget);
    await tap(tester, 'Escribir a soporte');
    expect(support, 1);
  });

  testWidgets('conductor: el pasajero aceptó esperarte', (tester) async {
    final context = await host(tester);
    showDriverWaitAcceptedDialog(context,
        passengerName: 'María Rojas', minutes: 10);
    await tester.pumpAndSettle();
    expect(find.text('María aceptó esperarte'), findsOneWidget);
    await tap(tester, 'Ir a la recogida');
    expect(find.text('María aceptó esperarte'), findsNothing);
  });

  testWidgets('cancelar: avisa solo si suspende', (tester) async {
    final context = await host(tester);
    final service = _Service();
    expect(await confirmFarDriverTripCancel(context, service, 't'), isTrue);
    service.fail = true;
    expect(await confirmFarDriverTripCancel(context, service, 't'), isTrue);
    await tester.pumpAndSettle();
    expect(find.text('¿Cancelar el viaje?'), findsNothing);

    service
      ..fail = false
      ..notice = const {
        'suspends': true,
        'driver_name': 'Carlos Méndez',
        'eta_minutes': 10,
      };
    for (final entry in const {
      'Seguir esperando': false,
      'Cancelar de todos modos': true,
    }.entries) {
      final result = confirmFarDriverTripCancel(context, service, 't');
      await tester.pumpAndSettle();
      expect(
          find.text(
              'Te avisamos que Carlos estaba a 10 minutos y aceptaste esperarlo. Ya va en camino.'),
          findsOneWidget);
      expect(find.text('Si cancelas ahora, tu cuenta se suspende por 1 día.'),
          findsOneWidget);
      await tap(tester, entry.key);
      expect(await result, entry.value);
    }
  });

  Future<void> gate(WidgetTester tester, _Service service) async {
    await tester.pumpWidget(MaterialApp(
      home: PassengerWaitSuspensionGate(
        service: service,
        onSupport: () {},
        onSignOut: () {},
        child: const Text('INICIO'),
      ),
    ));
    await tester.pump();
    await tester.pump();
  }

  testWidgets('pantalla suspendida: un día, administrador y servicio abierto',
      (tester) async {
    final service = _Service();
    await gate(tester, service);
    expect(find.text('INICIO'), findsOneWidget);

    service.suspension = {
      'suspended': true,
      'requires_admin': false,
      'until':
          DateTime.now().add(const Duration(hours: 24)).toIso8601String(),
    };
    ExpressService.waitSuspensionSignal.value++;
    await tester.pump();
    await tester.pump();
    expect(find.text('INICIO'), findsNothing);
    expect(find.text('Cuenta suspendida por 1 día'), findsOneWidget);
    expect(find.textContaining('a las'), findsOneWidget);
    expect(find.text('Escribir a soporte'), findsOneWidget);
    expect(find.text('Cerrar sesión'), findsOneWidget);

    service.suspension = const {'suspended': true, 'requires_admin': true};
    ExpressService.waitSuspensionSignal.value++;
    await tester.pump();
    await tester.pump();
    expect(find.text('Cuenta suspendida'), findsOneWidget);
    expect(find.text('Podrás volver a pedir'), findsNothing);

    service.suspension = const {
      'suspended': true,
      'requires_admin': true,
      'busy': true,
    };
    ExpressService.waitSuspensionSignal.value++;
    await tester.pump();
    await tester.pump();
    expect(find.text('INICIO'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('al vencer se quita sola', (tester) async {
    final service = _Service()
      ..suspension = {
        'suspended': true,
        'until':
            DateTime.now().add(const Duration(seconds: 5)).toIso8601String(),
      };
    await gate(tester, service);
    expect(find.text('Cuenta suspendida por 1 día'), findsOneWidget);
    service.suspension = const {'suspended': false};
    await tester.pump(const Duration(seconds: 7));
    await tester.pump();
    expect(find.text('INICIO'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  test('sin el interruptor no sale nada y solo en ofertas', () {
    final home = File('lib/video_style_home.dart').readAsStringSync();
    expect(home,
        contains('if (runtimeSettings[farDriverSwitchKey] != true ||'));
    expect(home, contains('if (!farDriverWarningEnabled || direct ||'));
    expect(home, contains("ride['dispatch_style'] == 'sequential' ||"));
    expect(
        home,
        contains('if (!await _confirmFarDriverOffer(offer, '
            'automatic: automatic)) return;'));
  });

  test('precio fijo lejano: confirma, sanciona y el automático no adivina', () {
    final home = File('lib/video_style_home.dart').readAsStringSync();
    expect(home, contains('fixedPrice: fixedPrice,'));
    expect(home, contains('.farPickupAck(rideId)'));
    expect(home, contains('.declineFixedDispatch(rideId)'));
    expect(
        home,
        contains('if (!await _confirmFarFloatingPickup(row)) '
            'return _appInForeground;'));
    expect(home, contains('.farPickupCancelNotice(tripId)'));
    expect(home, contains('await _showFarSuspension(rejected: true)'));
    expect(home, contains('if (km == null && automatic) {'));
    expect(home, contains('await _selectOffer(valid.first, automatic: true);'));
  });

  test('la oferta en vivo trae la distancia, con respaldo si falta', () {
    final home = File('lib/video_style_home.dart').readAsStringSync();
    expect(home,
        contains(".offersForRide(offer['ride_request_id'].toString())"));
    final migration = File('supabase/migrations/'
            '20270215000000_ofertas_en_vivo_con_distancia.sql')
        .readAsStringSync();
    expect(migration, contains('driver_distance_km'));
    expect(migration, contains('passenger_live_offer_state_v2'));
  });
}
