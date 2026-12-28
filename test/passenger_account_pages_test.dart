import 'package:expressdelivery/design/passenger_palette.dart';
import 'package:expressdelivery/express_account_pages.dart';
import 'package:expressdelivery/services/express_service.dart';
import 'package:flutter/material.dart';
import 'package:expressdelivery/passenger_service_bar.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _FakeService extends ExpressService {
  bool methodsFail = false;
  String? preferredSaved;
  bool saveFails = false;

  @override
  String get userId => 'yo';

  @override
  String get runtimeChannel => 'preview';

  @override
  Future<Map<String, dynamic>?> myUser({bool forceRefresh = false}) async => {
        'full_name': 'Juan Soto',
        'created_at': '2025-03-01T00:00:00Z',
        'preferred_payment_method': 'cash',
      };

  @override
  Future<List<Map<String, dynamic>>> myTrips(
          {DateTime? from, DateTime? to, int? limit}) async =>
      [
        {'status': 'completed'},
        {'status': 'completed'},
        {'status': 'cancelled'},
      ];

  @override
  Future<Map<String, dynamic>> appSettings({bool forceRefresh = false}) async =>
      const {};

  @override
  Future<Map<String, dynamic>?> myDriverProfile(
          {bool forceRefresh = false}) async =>
      null;

  @override
  Future<List<Map<String, dynamic>>> myRidePaymentMethods() async {
    if (methodsFail) throw StateError('sin red');
    return [
      {'provider_key': 'cash', 'display_name': 'Efectivo'},
      {'provider_key': 'driver_qr', 'display_name': 'QR del conductor'},
      {'provider_key': 'wallet', 'display_name': 'Billetera Express'},
    ];
  }

  @override
  Future<Map<String, dynamic>> myWallet() async =>
      {'balance': 4500, 'currency': 'CLP'};

  bool registrationOpen = true;

  @override
  Future<bool> canBecomeDriver() async => registrationOpen;

  @override
  Future<List<Map<String, dynamic>>> walletTransactions() async => [
        {
          'type': 'refund',
          'amount': 1500,
          'reference': '',
          'created_at': '2026-12-20T10:00:00Z',
        },
      ];

  @override
  Future<List<Map<String, dynamic>>> myPayments() async => const [];

  @override
  Future<List<Map<String, dynamic>>> walletTopupRequests() async => const [];

  @override
  Future<Map<String, dynamic>> myCancellationFeeDebts() async => const {};

  @override
  Future<Map<String, dynamic>> myAdminWalletAdjustmentDebts() async =>
      const {};

  @override
  Future<void> setPreferredRidePaymentMethod(String method) async {
    if (saveFails) throw StateError('no');
    preferredSaved = method;
  }
}

Future<void> _size(WidgetTester tester, {double w = 390, double scale = 1}) async {
  tester.view.physicalSize = Size(w, 844);
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'https://example.supabase.co',
      anonKey: 'anon',
      authOptions: const FlutterAuthClientOptions(
        localStorage: EmptyLocalStorage(),
      ),
    );
  });

  Widget profile(
    _FakeService service, {
    VoidCallback? onAvisos,
    VoidCallback? onRatings,
    VoidCallback? onSupport,
    VoidCallback? onPrivacy,
    VoidCallback? onExit,
    bool driver = false,
  }) =>
      MaterialApp(
        home: Scaffold(
          body: ExpressProfileHubPage(
            service: service,
            driver: driver,
            onSwitchMode: () {},
            onExit: onExit ?? () {},
            onSavedAddresses: () {},
            onSafety: () {},
            onAvisos: onAvisos,
            onRatings: onRatings,
            onSupport: onSupport,
            onPrivacy: onPrivacy,
            onBenefits: () {},
          ),
        ),
      );

  testWidgets('Perfil: la lista pasa por detrás de la barra flotante',
      (tester) async {
    await _size(tester);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        extendBody: true,
        body: ExpressProfileHubPage(
          service: _FakeService(),
          driver: false,
          onSwitchMode: () {},
          onExit: () {},
          onSavedAddresses: () {},
          onSafety: () {},
          onBenefits: () {},
        ),
        bottomNavigationBar: PassengerTabBar(selected: 3, onSelect: (_) {}),
      ),
    ));
    await tester.pumpAndSettle();
    final screen = tester.getRect(find.byType(Scaffold).first);
    final list = find.descendant(
        of: find.byType(ExpressProfileHubPage), matching: find.byType(ListView));
    // Llega hasta el borde: no queda una franja detrás de los botones.
    expect(tester.getRect(list.first).bottom, screen.bottom);
    // Y al final de la lista nada queda tapado.
    await tester.fling(list.first, const Offset(0, -3000), 3000);
    await tester.pumpAndSettle();
    final bar = tester.getRect(find.byKey(const ValueKey('passenger-tab-bar')));
    expect(tester.getRect(find.text('Cerrar sesión')).bottom,
        lessThan(bar.top));
    expect(tester.getRect(find.textContaining('Versión')).bottom,
        lessThanOrEqualTo(bar.top));
  });

  testWidgets('Perfil del pasajero: grupos, filas y textos de la maqueta',
      (tester) async {
    await _size(tester);
    await tester.pumpWidget(profile(_FakeService()));
    await tester.pumpAndSettle();
    expect(find.text('Perfil'), findsOneWidget);
    expect(find.text('Juan Soto'), findsOneWidget);
    expect(find.text('Viajes'), findsOneWidget);
    expect(find.text('Calificación'), findsOneWidget);
    expect(find.text('Miembro desde'), findsOneWidget);
    expect(find.text('2025'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Cerrar sesión'), 300,
        scrollable: find.byType(Scrollable).first);
    for (final t in [
      'Cuenta',
      'Editar perfil',
      'Métodos de pago',
      'Mi billetera',
      'Lugares guardados',
      'Cupones y beneficios',
      'Historial',
      'Soporte y seguridad',
      'Avisos',
      'Ayuda y soporte',
      'Contactos de confianza',
      'Privacidad y datos',
      'Conducir con Express',
      'Cerrar sesión',
    ]) {
      expect(find.text(t), findsOneWidget, reason: t);
    }
    expect(find.text('Mis pedidos de comida y súper'), findsNothing);
    expect(find.text('Historial de viajes'), findsNothing);
    // Sin la pantalla de Calificaciones no se muestra una fila muerta.
    expect(find.text('Calificaciones'), findsNothing);
  });

  testWidgets('registro cerrado en su ciudad: el Perfil no ofrece conducir',
      (tester) async {
    await _size(tester);
    await tester.pumpWidget(profile(_FakeService()..registrationOpen = false));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Cerrar sesión'), 300,
        scrollable: find.byType(Scrollable).first);
    expect(find.text('Conducir con Express'), findsNothing);
    expect(find.text('Cambiar de modo'), findsNothing);
  });

  testWidgets('Perfil: los callbacks nuevos abren Avisos, Calificaciones y Ayuda',
      (tester) async {
    await _size(tester);
    final opened = <String>[];
    await tester.pumpWidget(profile(
      _FakeService(),
      onAvisos: () => opened.add('avisos'),
      onRatings: () => opened.add('ratings'),
      onSupport: () => opened.add('support'),
      onPrivacy: () => opened.add('privacy'),
    ));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Avisos'), 300,
        scrollable: find.byType(Scrollable).first);
    await tester.tap(find.text('Avisos'));
    await tester.tap(find.text('Calificaciones'));
    await tester.ensureVisible(find.text('Ayuda y soporte'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ayuda y soporte'));
    await tester.ensureVisible(find.text('Privacidad y datos'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Privacidad y datos'));
    expect(opened, ['avisos', 'ratings', 'support', 'privacy']);
  });

  testWidgets('Perfil del conductor no muestra lo del pasajero', (tester) async {
    await _size(tester);
    await tester.pumpWidget(profile(_FakeService(), driver: true));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Cerrar sesión'), 300,
        scrollable: find.byType(Scrollable).first);
    expect(find.text('Historial'), findsOneWidget);
    expect(find.text('Métodos de cobro'), findsOneWidget);
    expect(find.text('Avisos'), findsNothing);
    expect(find.text('Cupones y beneficios'), findsNothing);
  });

  testWidgets('Perfil no se desborda a 320 px con texto a 1.3', (tester) async {
    await _size(tester, w: 320, scale: 1.3);
    await tester.pumpWidget(profile(_FakeService(), onRatings: () {}));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Cerrar sesión'), 300,
        scrollable: find.byType(Scrollable).first);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Métodos de pago: saldo, sin «Preferido», guarda al tocar',
      (tester) async {
    await _size(tester);
    final service = _FakeService();
    await tester.pumpWidget(MaterialApp(
      home: ExpressPaymentMethodsPage(service: service),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Método preferido para viajes'), findsOneWidget);
    expect(find.text('Saldo \$ 4.500'), findsOneWidget);
    expect(find.text('Preferido'), findsNothing);
    expect(find.text('Seleccionar'), findsNothing);
    await tester.tap(find.text('QR del conductor'));
    await tester.pumpAndSettle();
    expect(service.preferredSaved, 'driver_qr');
    expect(find.text('Método preferido actualizado.'), findsOneWidget);
  });

  testWidgets('Métodos de pago: error con Reintentar y fallo al guardar',
      (tester) async {
    await _size(tester);
    final service = _FakeService()..methodsFail = true;
    await tester.pumpWidget(MaterialApp(
      home: ExpressPaymentMethodsPage(service: service),
    ));
    await tester.pumpAndSettle();
    expect(find.text('No pudimos cargar los métodos de pago.'), findsOneWidget);
    service.methodsFail = false;
    service.saveFails = true;
    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();
    expect(find.text('Efectivo'), findsOneWidget);
    await tester.tap(find.text('QR del conductor'));
    await tester.pumpAndSettle();
    expect(find.text('No se pudo cambiar el método de pago.'), findsOneWidget);
  });

  testWidgets('Billetera del pasajero: tarjeta azul, \$ y sin Recargar',
      (tester) async {
    await _size(tester);
    await tester.pumpWidget(MaterialApp(
      home: ExpressWalletPage(service: _FakeService(), driver: false),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Billetera Express'), findsOneWidget);
    expect(find.text('\$ 4.500'), findsOneWidget);
    expect(find.text('Saldo disponible'), findsOneWidget);
    expect(find.text('Recargar'), findsNothing);
    expect(find.text('Devolución'), findsOneWidget);
    expect(find.text('+\$ 1.500'), findsOneWidget);
    final card = tester.widget<Container>(find
        .ancestor(
          of: find.text('Billetera Express'),
          matching: find.byType(Container),
        )
        .first);
    final gradient = (card.decoration as BoxDecoration).gradient as LinearGradient;
    expect(gradient.colors, [PassengerPalette.blueDark, PassengerPalette.blue]);
  });

  testWidgets('Cerrar sesión pide confirmación', (tester) async {
    await _size(tester);
    var exits = 0;
    await tester.pumpWidget(profile(_FakeService(), onExit: () => exits++));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Cerrar sesión'), 300,
        scrollable: find.byType(Scrollable).first);
    await tester.ensureVisible(find.text('Cerrar sesión'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cerrar sesión'));
    await tester.pumpAndSettle();
    expect(find.text('¿Cerrar sesión?'), findsOneWidget);
    await tester.tap(find.text('Volver'));
    await tester.pumpAndSettle();
    expect(exits, 0);
    await tester.tap(find.text('Cerrar sesión'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Cerrar sesión'));
    await tester.pumpAndSettle();
    expect(exits, 1);
  });
}
