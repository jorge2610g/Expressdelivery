import 'package:expressdelivery/connected_experience.dart';
import 'package:expressdelivery/location_service.dart';
import 'package:expressdelivery/passenger_home_view.dart';
import 'package:expressdelivery/passenger_nearby.dart';
import 'package:expressdelivery/passenger_outside_coverage.dart';
import 'package:expressdelivery/services/express_service.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/testing.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _outsideTitle = 'Aún no llegamos a esta zona';
const _noServicesTitle = 'Aún no hay servicios aquí';
const _body = 'Express todavía no tiene servicio donde estás.';
const _casa = {
  'label': 'Casa',
  'address': 'Calle Bolívar 471',
  'latitude': -20.21,
  'longitude': -70.15,
};

const _rideModules = {
  'modules': [
    {'module_key': 'ride', 'title': 'Taxi', 'status': 'active'},
  ],
};

Map<String, dynamic> _landing({bool inside = false}) => {
      'inside_coverage': inside,
      'zone': inside ? {'id': 'z1', 'city': 'Iquique'} : null,
      'location_label': 'Pozo Almonte',
      'landing': inside ? {'modules': const []} : null,
    };

/// Lo que no se sustituye llega al cliente sin servidor.
class _Fake extends ExpressService {
  /// Lo que responde la consulta de zona.
  bool covered = false;
  List<Map<String, dynamic>> active = [];
  int zoneCalls = 0;
  final List<String> asked = [];

  @override
  Future<Map<String, dynamic>> currentOperatingContext() async => {};

  @override
  Future<Map<String, dynamic>> zoneContext({
    required double latitude,
    required double longitude,
    String audience = 'passenger',
    bool persistZone = true,
  }) async {
    zoneCalls++;
    // Con demora, como la red: se alcanza a ver el indicador.
    await Future<void>.delayed(const Duration(milliseconds: 500));
    return covered
        ? {
            'inside_coverage': true,
            'zone': {'id': 'z1', 'city': 'Iquique'},
            'landing': _rideModules,
          }
        : {'inside_coverage': false};
  }

  @override
  Future<List<Map<String, dynamic>>> savedAddresses() async => [_casa];

  @override
  Future<List<Map<String, dynamic>>> myRideRequests({
    DateTime? from,
    DateTime? to,
    int? limit,
  }) async => [];

  @override
  Future<List<Map<String, dynamic>>> activeServices() async => active;

  @override
  String get userId => 'pasajero';

  @override
  Future<List<Map<String, dynamic>>> nearbyOnlineDriverMarkers({
    required double latitude,
    required double longitude,
    double radiusKm = 10,
    String? vehicleType,
  }) async {
    asked.add('nearbyOnlineDriverMarkers');
    return [];
  }
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'http://127.0.0.1:1',
      anonKey: 'prueba',
      // Las páginas de las otras pestañas quedan esperando, como sin señal.
      httpClient: MockClient((_) => Completer<http.Response>().future),
      authOptions: const FlutterAuthClientOptions(autoRefreshToken: false),
    );
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 90));
    tester.takeException();
  }

  Widget app(Widget home, Brightness brightness, double scale) => MaterialApp(
        theme: ThemeData(brightness: brightness),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: home,
      );

  void size(WidgetTester tester, double width, [double height = 844]) {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, height);
    addTearDown(tester.view.reset);
  }

  Future<_Fake> shell(
    WidgetTester tester, {
    bool inside = false,
    Brightness brightness = Brightness.light,
    double width = 390,
    double height = 844,
    double scale = 1,
    _Fake? service,
  }) async {
    size(tester, width, height);
    final fake = service ?? _Fake();
    await tester.pumpWidget(app(
      passengerShellForTest(
        service: fake,
        landing: _landing(inside: inside),
        latitude: -20.25,
        longitude: -69.78,
      ),
      brightness,
      scale,
    ));
    await settle(tester);
    return fake;
  }

  void expectCoverageHome(String title) {
    expect(find.byType(PassengerHomeView), findsOneWidget);
    expect(find.text('Express'), findsOneWidget);
    expect(find.text('¿A dónde vas?'), findsOneWidget);
    expect(find.text('Casa'), findsOneWidget);
    expect(find.text('Calle Bolívar 471'), findsOneWidget);
    expect(find.text('Trabajo'), findsOneWidget);
    expect(find.text(title, skipOffstage: false), findsOneWidget);
    expect(find.text(_body, skipOffstage: false), findsOneWidget);
    expect(find.text('Elegir otra ubicación', skipOffstage: false),
        findsOneWidget);
    expect(find.text('Actualizar', skipOffstage: false), findsOneWidget);
    // Lo que no está activo no se muestra.
    for (final text in [
      'Ahora',
      'Servicios',
      'Cerca de ti',
      'Explora Express',
      'Accesos rápidos',
      'Viajes',
    ]) {
      expect(find.text(text), findsNothing, reason: text);
    }
    expect(find.textContaining('No disponible'), findsNothing);
    expect(find.textContaining('Próximamente'), findsNothing);
    expect(find.byKey(const ValueKey('passenger-home-when')), findsNothing);
    expect(find.byKey(const ValueKey('nearby-card')), findsNothing);
    expect(find.byType(NearbyCard), findsNothing);
    // La barra inferior sigue ahí.
    expect(find.text('Billetera'), findsWidgets);
    expect(find.text('Historial'), findsWidgets);
    expect(find.text('Perfil'), findsWidgets);
  }

  for (final brightness in Brightness.values) {
    testWidgets('fuera de cobertura: el inicio actual (${brightness.name})',
        (tester) async {
      final fake = await shell(tester, brightness: brightness);
      expect(tester.takeException(), isNull);
      expectCoverageHome(_outsideTitle);
      expect(fake.asked, isEmpty);
      await close(tester);
    });

    testWidgets('sin servicios activos (${brightness.name})', (tester) async {
      await shell(tester, inside: true, brightness: brightness);
      expect(tester.takeException(), isNull);
      expectCoverageHome(_noServicesTitle);
      await close(tester);
    });
  }

  testWidgets('buscador y lugar guardado avisan la falta de cobertura',
      (tester) async {
    await shell(tester);
    for (final target in [
      find.byKey(const ValueKey('passenger-home-search')),
      find.text('Calle Bolívar 471'),
    ]) {
      await tester.tap(target);
      await settle(tester);
      final sheet = find.byKey(const ValueKey('passenger-coverage-notice'));
      expect(sheet, findsOneWidget);
      expect(find.byType(AlertDialog), findsNothing);
      for (final text in [
        _outsideTitle,
        'Elegir otra ubicación',
        'Entendido',
      ]) {
        expect(find.descendant(of: sheet, matching: find.text(text)),
            findsOneWidget);
      }
      await tester.tap(find.text('Entendido'));
      await settle(tester);
      expect(sheet, findsNothing);
    }
    await close(tester);
  });

  testWidgets('los dos botones de la tarjeta', (tester) async {
    var chosen = 0, refreshed = 0, blocked = 0;
    size(tester, 390);
    Widget home({bool busy = false}) => app(
          PassengerOutsideCoverageHome(
            service: _Fake(),
            position: null,
            fallbackCenter: const LatLng(-20.2, -70.1),
            busy: busy,
            onBlocked: () => blocked++,
            onChooseLocation: () => chosen++,
            onRefresh: () => refreshed++,
            onRecheck: () {},
            onSavedPlaces: () {},
            onOpenTrip: (_) {},
          ),
          Brightness.light,
          1,
        );
    await tester.pumpWidget(home());
    await settle(tester);
    await tester.tap(find.text('Elegir otra ubicación'));
    await tester.tap(find.text('Actualizar'));
    expect((chosen, refreshed, blocked), (1, 1, 0));
    expect(find.byType(CircularProgressIndicator), findsNothing);

    await tester.pumpWidget(home(busy: true));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.tap(find.text('Actualizar'));
    expect(refreshed, 1);
    await close(tester);
  });

  testWidgets('lo que está en curso se sigue viendo', (tester) async {
    final fake = _Fake()
      ..active = [
        {
          'kind': 'ride',
          'id': 'r1',
          'service': 'ride',
          'status': 'in_progress',
          'label': 'Zofri, Iquique',
        },
      ];
    await shell(tester, service: fake);
    expect(find.byKey(const ValueKey('passenger-in-progress')), findsOneWidget);
    expect(find.text('Viaje en curso'), findsOneWidget);
    await close(tester);
  });

  for (final brightness in Brightness.values) {
    testWidgets('320 px con texto al 200 % (${brightness.name})',
        (tester) async {
      await shell(tester,
          width: 320, height: 640, scale: 2, brightness: brightness);
      expect(tester.takeException(), isNull);
      final scroll = find
          .descendant(
            of: find.byType(PassengerHomeView),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(find.text('Actualizar'), 200,
          scrollable: scroll);
      await tester.tap(find.byKey(const ValueKey('passenger-home-search'),
          skipOffstage: false), warnIfMissed: false);
      await settle(tester);
      expect(tester.takeException(), isNull);
      await close(tester);
    });
  }

  Future<void> primeLocation() async {
    ExpressLocationService.primeStartupPosition(Position(
      latitude: -20.25,
      longitude: -69.78,
      timestamp: DateTime.now().toUtc(),
      accuracy: 10,
      altitude: 0,
      altitudeAccuracy: 0,
      heading: 0,
      headingAccuracy: 0,
      speed: 0,
      speedAccuracy: 0,
    ));
  }

  testWidgets('«Actualizar» no deja la pantalla en blanco y al recuperar '
      'cobertura pasa al inicio normal', (tester) async {
    await primeLocation();
    final fake = await shell(tester);
    await tester.ensureVisible(find.text('Actualizar', skipOffstage: false));
    await tester.pump();
    await tester.tap(find.text('Actualizar'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text(_outsideTitle), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await settle(tester);
    expect(find.text(_outsideTitle), findsOneWidget);
    expect(fake.zoneCalls, 1);

    fake.covered = true;
    await tester.tap(find.text('Actualizar'));
    await settle(tester);
    expect(find.text(_outsideTitle), findsNothing);
    expect(find.byKey(const ValueKey('passenger-home-when')), findsOneWidget);
    await close(tester);
  });

  testWidgets('al llegar a la cobertura pasa solo al inicio normal',
      (tester) async {
    await primeLocation();
    final fake = await shell(tester);
    // Sigue sin cobertura: la revisión no cambia nada.
    await tester.pump(const Duration(seconds: 31));
    await settle(tester);
    expect(fake.zoneCalls, 1);
    expect(find.text(_outsideTitle), findsOneWidget);

    fake.covered = true;
    await tester.pump(const Duration(seconds: 31));
    await settle(tester);
    await settle(tester);
    expect(find.text(_outsideTitle), findsNothing);
    expect(find.byKey(const ValueKey('passenger-home-when')), findsOneWidget);
    await close(tester);
  });
}
