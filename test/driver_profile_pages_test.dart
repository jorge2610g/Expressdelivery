import 'package:expressdelivery/driver_edit_profile_sheet.dart';
import 'package:expressdelivery/driver_page_kit.dart';
import 'package:expressdelivery/express_account_pages.dart';
import 'package:expressdelivery/services/express_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Perfil del conductor y sus páginas (maqueta flujo-conductor, pantalla 8).
class FakeProfile extends ExpressService {
  FakeProfile({this.country = 'CL', this.subscriptions = true});
  final String country;
  final bool subscriptions;
  List<Map<String, dynamic>> requests = [];
  List<Map<String, dynamic>> contacts = [];
  Set<String>? savedMethods;
  bool deleted = false;
  Object? saveError;
  Map<String, String?>? savedProfile;

  @override
  String get userId => 'yo';
  @override
  String get runtimeChannel => 'preview';
  @override
  Future<Map<String, dynamic>?> myUser({bool forceRefresh = false}) async => {
        'full_name': 'Diego Rojas',
        'phone': country == 'BO' ? '+59171234567' : '+56955550142',
        'created_at': '2025-03-01T00:00:00Z',
      };
  @override
  Future<List<Map<String, dynamic>>> myTrips(
          {DateTime? from, DateTime? to, int? limit}) async =>
      [
        for (var i = 0; i < 132; i++) {'status': 'completed'},
        {'status': 'cancelled'},
      ];
  @override
  Future<Map<String, dynamic>> appSettings({bool forceRefresh = false}) async =>
      const {};
  @override
  Future<Map<String, dynamic>?> myDriverProfile(
          {bool forceRefresh = false}) async =>
      {
        'country_code': country,
        'rating': 4.9,
        'approval_status': 'approved',
        'accepted_payment_methods': ['cash', 'wallet'],
      };
  @override
  Future<List<Map<String, dynamic>>> driverExpirationNotices() async => [
        {'label': 'Licencia de conducir', 'days_left': 12, 'expired': false},
      ];
  @override
  Future<Map<String, dynamic>> myDriverLevel() async =>
      {'enabled': true, 'level': 'pro'};
  @override
  Future<Map<String, dynamic>> driverSubscriptionState() async =>
      {'feature_enabled': subscriptions, 'usable': subscriptions};
  @override
  Future<List<Map<String, dynamic>>> myProfileChangeRequests() async =>
      requests;
  @override
  Future<List<Map<String, dynamic>>> myRidePaymentMethods() async => [
        {'provider_key': 'cash', 'display_name': 'Efectivo'},
        {'provider_key': 'wallet', 'display_name': 'Billetera Express'},
        if (country == 'BO')
          {'provider_key': 'driver_qr', 'display_name': 'QR del conductor'},
      ];
  @override
  Future<void> setDriverPaymentMethods(List<String> methods) async =>
      savedMethods = methods.toSet();
  @override
  Future<List<Map<String, dynamic>>> trustedContacts() async => contacts;
  @override
  Future<void> addTrustedContact(
          {required String name, required String phone}) async =>
      contacts = [
        ...contacts,
        {'name': name, 'phone': phone},
      ];
  @override
  Future<bool> updateProfile(
      {String? fullName, String? phone, String? avatarUrl}) async {
    if (saveError != null) throw saveError!;
    savedProfile = {'name': fullName, 'phone': phone};
    return true;
  }

  @override
  Future<Map<String, dynamic>> deleteMyAccount() async {
    deleted = true;
    return {};
  }
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    PackageInfo.setMockInitialValues(
      appName: 'Express',
      packageName: 'x',
      version: '1.0.0',
      buildNumber: '1',
      buildSignature: '',
    );
    await Supabase.initialize(
      url: 'https://example.supabase.co',
      anonKey: 'anon',
      authOptions: const FlutterAuthClientOptions(
        localStorage: EmptyLocalStorage(),
      ),
    );
  });

  Future<void> open(WidgetTester tester, Widget page,
      {Size size = const Size(390, 2400), double scale = 1}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await tester.pumpWidget(MaterialApp(home: page));
    await tester.pumpAndSettle();
  }

  Widget profile(FakeProfile service,
          {VoidCallback? onSafety, VoidCallback? onExit}) =>
      Scaffold(
        body: ExpressProfileHubPage(
          service: service,
          driver: true,
          onSwitchMode: () {},
          onExit: onExit ?? () {},
          onSavedAddresses: () {},
          onSafety: onSafety ?? () {},
        ),
      );

  testWidgets('Perfil: están todas las opciones, con su estado', (tester) async {
    await open(tester, profile(FakeProfile()));
    for (final t in [
      'Trabajo',
      'Vehículo y documentos',
      'Mis servicios autorizados',
      'Mi nivel',
      'Suscripción',
      'Dinero',
      'Métodos de cobro',
      'Mi billetera',
      'Cuenta',
      'Editar perfil',
      'Historial',
      'Soporte y seguridad',
      'Ayuda',
      'Contactos de confianza',
      'Privacidad y datos',
      'Cambiar de modo',
      'Cerrar sesión',
      'Por vencer',
      'Pro',
      'Activa',
      '132',
      '4.9',
    ]) {
      expect(find.text(t), findsOneWidget, reason: t);
    }
    expect(find.textContaining('Versión 1.0.0 (1)'), findsOneWidget);
    // Solo Bolivia, y solo si hay campeonato activo.
    expect(find.text('Mi QR de pago'), findsNothing);
    expect(find.text('Campeonato Express'), findsNothing);
  });

  testWidgets('Bolivia: «Plan» y el QR de pago', (tester) async {
    await open(tester, profile(FakeProfile(country: 'BO')));
    expect(find.text('Mi QR de pago'), findsOneWidget);
    expect(find.text('Plan'), findsOneWidget);
    expect(find.text('Suscripción'), findsNothing);
  });

  testWidgets('la suscripción apagada en la ciudad no se nombra',
      (tester) async {
    await open(tester, profile(FakeProfile(subscriptions: false)));
    expect(find.text('Suscripción'), findsNothing);
  });

  testWidgets('los cambios pedidos se avisan con su motivo', (tester) async {
    await open(
        tester,
        profile(FakeProfile()
          ..requests = [
            {'kind': 'photo', 'status': 'pending'},
            {
              'kind': 'name',
              'status': 'rejected',
              'reject_reason': 'No es el del carnet',
              'reviewed_at': DateTime.now().toIso8601String(),
            },
          ]));
    expect(
        find.text('Foto de perfil: en revisión\n'
            'Nombre: rechazado · No es el del carnet'),
        findsOneWidget);
  });

  testWidgets('no se desborda a 320 px con letra grande', (tester) async {
    await open(tester, profile(FakeProfile(country: 'BO')),
        size: const Size(320, 700), scale: 1.5);
    await tester.scrollUntilVisible(find.text('Cerrar sesión'), 300,
        scrollable: find.byType(Scrollable).first);
    expect(tester.takeException(), isNull);
  });

  test('etiqueta de documentos: manda lo más grave', () {
    (String, DriverTone)? chip(String? approval,
            {bool fix = false, List<bool> expired = const []}) =>
        driverDocumentsChip(
          approval: approval,
          needsCorrection: fix,
          notices: [
            for (final e in expired) {'expired': e}
          ],
        );
    expect(chip('approved'), isNull);
    expect(chip('approved', expired: [false])?.$1, 'Por vencer');
    expect(chip('approved', expired: [false, true])?.$1, 'Vencido');
    expect(chip('pending')?.$1, 'En revisión');
    expect(chip('rejected')?.$1, 'Corregir');
    expect(chip('approved', fix: true)?.$1, 'Corregir');
  });

  group('Editar perfil', () {
    Widget form(ValueChanged<String> onEdit, {String? error}) => Scaffold(
          body: SingleChildScrollView(
            child: DriverEditProfileForm(
              initialName: 'Diego Rojas',
              initialPhone: '955550142',
              initialDial: '+56',
              onSubmit: (e) async {
                onEdit('${e.name}|${e.dial}|${e.phone}');
                return error;
              },
            ),
          ),
        );

    testWidgets('elige el país pegado al número y guarda', (tester) async {
      String? sent;
      await open(tester, form((v) => sent = v, error: 'Ese número ya existe'));
      expect(find.text('+56'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('driver-edit-country')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('driver-edit-country-BO')));
      await tester.pumpAndSettle();
      await tester.enterText(
          find.byKey(const ValueKey('driver-edit-phone')), '71234567');
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      expect(sent, 'Diego Rojas|+591|71234567');
      // El error se ve dentro y no se pierde lo escrito.
      expect(find.text('Ese número ya existe'), findsOneWidget);
      expect(find.text('71234567'), findsOneWidget);
    });
  });

  testWidgets('Métodos de cobro: interruptores y mínimo uno', (tester) async {
    final service = FakeProfile();
    await open(
        tester, ExpressPaymentMethodsPage(service: service, driver: true));
    expect(find.byType(Switch), findsNWidgets(2));
    expect(find.text('QR del conductor'), findsNothing);
    await tester.tap(find.text('Billetera Express'));
    await tester.pumpAndSettle();
    expect(service.savedMethods, {'cash'});
    await tester.tap(find.text('Efectivo'));
    await tester.pumpAndSettle();
    expect(service.savedMethods, {'cash'});
    expect(tester.widgetList<Switch>(find.byType(Switch)).map((s) => s.value),
        [true, false]);
  });

  testWidgets('Contactos: agregar y ver en la lista', (tester) async {
    final service = FakeProfile();
    await open(tester, DriverTrustedContactsPage(service: service));
    expect(find.text('Todavía no tienes contactos guardados.'), findsOneWidget);
    await tester.tap(find.text('Agregar contacto'));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byKey(const ValueKey('driver-contact-name')), 'Ana Rojas');
    await tester.enterText(
        find.byKey(const ValueKey('driver-contact-phone')), '955550101');
    await tester.pump();
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(find.text('Ana Rojas'), findsOneWidget);
    expect(service.contacts.single['phone'], '+56955550101');
  });

  testWidgets('Eliminar cuenta exige escribir ELIMINAR', (tester) async {
    final service = FakeProfile();
    await open(tester, ExpressPrivacyDataPage(service: service, driver: true));
    await tester.tap(find.text('Eliminar mi cuenta'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Eliminar definitivamente'));
    await tester.pumpAndSettle();
    expect(service.deleted, isFalse);
    expect(find.text('No se puede deshacer'), findsOneWidget);
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(service.deleted, isFalse);
    await tester.tap(find.text('Eliminar mi cuenta'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'eliminar');
    await tester.pump();
    await tester.tap(find.text('Eliminar definitivamente'));
    await tester.pumpAndSettle();
    expect(service.deleted, isTrue);
  });

  testWidgets('Ayuda: abre la respuesta y los textos legales', (tester) async {
    await open(tester, ExpressHelpPage(service: FakeProfile(), driver: true));
    expect(find.textContaining('PIN de 4 dígitos'), findsNothing);
    await tester.tap(find.text('¿Cómo inicio el viaje?'));
    await tester.pumpAndSettle();
    expect(find.textContaining('PIN de 4 dígitos'), findsOneWidget);
    expect(find.text('Contactar soporte'), findsOneWidget);
    await tester.tap(find.text('Términos y condiciones'));
    await tester.pumpAndSettle();
    expect(find.textContaining('El uso de Express implica'), findsOneWidget);
  });

  testWidgets('Cerrar sesión pide confirmación al conductor', (tester) async {
    var exits = 0;
    await open(
        tester, profile(FakeProfile(country: 'BO'), onExit: () => exits++));
    await tester.tap(find.text('Cerrar sesión'));
    await tester.pumpAndSettle();
    expect(find.text('¿Cerrar sesión?'), findsOneWidget);
    await tester.tap(find.text('Volver'));
    await tester.pumpAndSettle();
    expect(exits, 0);
    await tester.tap(find.text('Cerrar sesión'));
    await tester.pumpAndSettle();
    // El último es el botón de la ventana; el primero, la fila del Perfil.
    await tester.tap(find.text('Cerrar sesión').last);
    await tester.pumpAndSettle();
    expect(exits, 1);
  });
}
