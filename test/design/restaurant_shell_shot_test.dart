import 'dart:io';

import 'package:expressdelivery/design/express_tokens.dart';
import 'package:expressdelivery/restaurant_courier_page.dart';
import 'package:expressdelivery/restaurant_courier_profile.dart';
import 'package:expressdelivery/restaurant_shell.dart';
import 'package:expressdelivery/services/express_service.dart';
import 'package:expressdelivery/restaurant_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'restaurant_shot_fonts.dart';

/// Capturas del portal de restaurantes; solo con EXPRESS_GOLDEN=1.
final bool _skipShots = Platform.environment['EXPRESS_GOLDEN'] != '1';

void main() {
  if (_skipShots) return;
  setUpAll(() async {
    await loadPortalShotFonts();
    ExpressType.family = 'Roboto';
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
        url: 'http://127.0.0.1:1',
        anonKey: 'x',
        authOptions: const FlutterAuthClientOptions(detectSessionInUri: false));
  });
  final access = <Map<String, dynamic>>[
    {'merchant_id': 'm1', 'merchant_name': 'Go Pollos Rhosse'}
  ];
  final state = <String, dynamic>{
    'role': 'owner',
    'currency': 'BOB',
    'merchant': {
      'open_override': true,
      'rating': 4.8,
      'description': 'Pollo a la leña y hamburguesas',
      'category_key': 'Pollo asado',
      'address': 'Av. Cipriano Barace, Trinidad',
      'minimum_order': 20,
      'delivery_fee': 8,
      'eta_min_minutes': 20,
      'eta_max_minutes': 35,
    },
    'stats': {'orders': 42, 'sales_products': 1860},
  };
  final homeState = <String, dynamic>{
    ...state,
    'merchant': {...state['merchant'] as Map<String, dynamic>, 'auto_assign': false},
  };
  final now = DateTime.now().toUtc();
  String ago(int m) => now.subtract(Duration(minutes: m)).toIso8601String();
  final orders = <Map<String, dynamic>>[
    {'id': 'a1b2c3d4-0000', 'status': 'awaiting_merchant', 'total_amount': 48, 'currency_code': 'BOB', 'customer_name': 'María Suárez', 'payment_method': 'cash', 'created_at': ago(2), 'is_priority': true},
    {'id': 'b7c1d2e3-0000', 'status': 'pending', 'total_amount': 35, 'currency_code': 'BOB', 'customer_name': 'Luis Vaca', 'payment_method': 'qr', 'created_at': ago(4)},
    {'id': 'e5f6a7b8-0000', 'status': 'preparing', 'total_amount': 27, 'currency_code': 'BOB', 'customer_name': 'Carla Roca', 'payment_method': 'transfer', 'created_at': ago(12)},
    {'id': 'f1a2b3c4-0000', 'status': 'ready', 'total_amount': 52, 'currency_code': 'BOB', 'customer_name': 'Jorge Méndez', 'payment_method': 'cash', 'created_at': ago(21)},
    {'id': 'c9d0e1f2-0000', 'status': 'delivering', 'total_amount': 65, 'currency_code': 'BOB', 'customer_name': 'Ana Justiniano', 'payment_method': 'qr', 'created_at': ago(30)},
    {'id': 'd0d0d0d0-0000', 'status': 'delivered', 'total_amount': 40, 'currency_code': 'BOB', 'customer_name': 'Pedro Áñez', 'payment_method': 'cash', 'created_at': ago(90)},
  ];
  for (final (name, size, section) in [
    ('inicio_escritorio', const Size(1280, 980), RestaurantSection.home),
    ('perfil_escritorio', const Size(1280, 800), RestaurantSection.profile),
    ('inicio_movil', const Size(390, 1700), RestaurantSection.home),
    // Ventana baja: las acciones de la barra lateral siguen abajo.
    ('inicio_bajo', const Size(1280, 560), RestaurantSection.home),
  ]) {
    shotWidgets('portal restaurantes · $name', (tester) async {
      tester.view.physicalSize = size * 2;
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: RUi.theme(),
        home: RestaurantPortalShell(
          service: ExpressService(),
          access: access,
          onLogout: () async {},
          // Inicio con la asignación manual y «Pedir repartidor», como la maqueta.
          debugState: section == RestaurantSection.home ? homeState : state,
          debugProfile: section == RestaurantSection.home
              ? const {'courier_mode': 'both'}
              : null,
          debugOrders: orders,
          debugSection: section,
        ),
      ));
      await tester.pump(const Duration(milliseconds: 500));
      await expectLater(find.byType(MaterialApp),
          matchesGoldenFile('goldens/restaurante_$name.png'));
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 30));
    });
  }
  shotWidgets('portal restaurantes · solicitar repartidor', (tester) async {
    tester.view.physicalSize = const Size(1280, 1500) * 2;
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: RUi.theme(),
      home: Scaffold(
        body: RestaurantCourierPage(
          merchantId: 'm1',
          debugProfile: const {
            'latitude': -14.8333,
            'longitude': -64.9,
            'country_code': 'BO',
            'currency': 'BOB',
            'courier_pricing': 'flat',
          },
          debugQuote: const {'km': 2.1, 'min': 9, 'fee': 10},
        ),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 500));
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('goldens/restaurante_solicitar_repartidor.png'));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
  });
  shotWidgets('portal restaurantes · solicitar repartidor · mapa grande', (tester) async {
    tester.view.physicalSize = const Size(1280, 800) * 2;
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: RUi.theme(),
      home: Scaffold(
        body: RestaurantCourierPage(
          merchantId: 'm1',
          debugProfile: const {
            'latitude': -14.8333,
            'longitude': -64.9,
            'country_code': 'BO',
            'currency': 'BOB',
            'courier_pricing': 'flat',
          },
          debugQuote: const {'km': 2.1, 'min': 9, 'fee': 10},
        ),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text('Elegir en el mapa'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    expect(find.text('Elige el punto de entrega'), findsOneWidget);
    await expectLater(find.byKey(const ValueKey('courier_big_map')),
        matchesGoldenFile('goldens/restaurante_solicitar_repartidor_mapa_grande.png'));
    await tester.tap(find.text('Cancelar'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Elige el punto de entrega'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
  });
  shotWidgets('portal restaurantes · solo repartidor · menú lateral', (tester) async {
    tester.view.physicalSize = const Size(1280, 800) * 2;
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: RUi.theme(),
      home: RestaurantPortalShell(
        service: ExpressService(),
        access: access,
        onLogout: () async {},
        debugState: state,
        debugProfile: const {'courier_mode': 'courier'},
        debugOrders: const [],
        debugSection: RestaurantSection.requests,
      ),
    ));
    await tester.pump(const Duration(milliseconds: 500));
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('goldens/restaurante_solo_repartidor_menu.png'));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
  });
  shotWidgets('portal restaurantes · solo repartidor · perfil', (tester) async {
    tester.view.physicalSize = const Size(1280, 1100) * 2;
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: RUi.theme(),
      home: const Scaffold(
        body: RestaurantCourierProfilePage(
          merchantId: 'm1',
          debugEmail: 'local@correo.cl',
          debugProfile: {
            'role': 'owner',
            'name': 'Pizzería Norte',
            'address': 'Barros Arana, Iquique, Región de Tarapacá, Chile',
            'latitude': -20.23,
            'longitude': -70.13,
            'country_code': 'CL',
            'currency': 'CLP',
            'courier_pricing': 'flat',
            'courier_flat_fare': 2500,
          },
        ),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 500));
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('goldens/restaurante_solo_repartidor_perfil.png'));
  });
  shotWidgets('portal restaurantes · mis solicitudes', (tester) async {
    tester.view.physicalSize = const Size(1280, 900) * 2;
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    Map<String, dynamic> row(String n, String st, [String? trip]) => {
          'id': n, 'customer_name': n, 'destination_address': 'Barros Arana, Iquique',
          'service_type': 'deliver_only', 'delivery_fee': 2500, 'currency': 'CLP',
          'created_at': '2026-11-24T03:22:32', 'status': st, 'trip_status': trip,
        };
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: RUi.theme(),
      home: Scaffold(
        body: RestaurantCourierRequestsPage(merchantId: 'm1', debugRows: [
          row('JOSE', 'searching'),
          row('MARIA', 'driver_selected', 'in_progress'),
          row('PEDRO', 'driver_selected', 'completed'),
          row('OSE', 'cancelled'),
        ]),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 500));
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('goldens/restaurante_mis_solicitudes.png'));
  });
  shotWidgets('portal restaurantes · solicitar repartidor · móvil', (tester) async {
    tester.view.physicalSize = const Size(390, 2400) * 2;
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: RUi.theme(),
      home: Scaffold(
        body: RestaurantCourierPage(
          merchantId: 'm1',
          debugProfile: const {
            'latitude': -14.8333,
            'longitude': -64.9,
            'country_code': 'BO',
            'currency': 'BOB',
            'courier_pricing': 'flat',
          },
          debugQuote: const {'km': 2.1, 'min': 9, 'fee': 10},
        ),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 500));
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('goldens/restaurante_solicitar_repartidor_movil.png'));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
  });
  shotWidgets('portal restaurantes · mis solicitudes · móvil', (tester) async {
    tester.view.physicalSize = const Size(390, 844) * 2;
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    Map<String, dynamic> row(String n, String st, [String? trip]) => {
          'id': n, 'customer_name': n, 'destination_address': 'Barros Arana, Iquique',
          'service_type': n == 'JOSE' ? 'collect' : 'deliver_only',
          'collect_amount': 48, 'delivery_fee': 10, 'currency': 'BOB',
          'created_at': '2026-11-24T03:22:32', 'status': st, 'trip_status': trip,
        };
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: RUi.theme(),
      home: Scaffold(
        body: RestaurantCourierRequestsPage(merchantId: 'm1', debugRows: [
          row('JOSE', 'searching'),
          row('MARIA', 'driver_selected', 'in_progress'),
        ]),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 500));
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('goldens/restaurante_mis_solicitudes_movil.png'));
  });
  shotWidgets('portal restaurantes · solo repartidor · perfil · móvil', (tester) async {
    tester.view.physicalSize = const Size(390, 1300) * 2;
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: RUi.theme(),
      home: const Scaffold(
        body: RestaurantCourierProfilePage(
          merchantId: 'm1',
          debugEmail: 'local@correo.cl',
          debugProfile: {
            'role': 'owner',
            'name': 'Pizzería Norte',
            'address': 'Barros Arana, Iquique, Región de Tarapacá, Chile',
            'latitude': -20.23,
            'longitude': -70.13,
            'country_code': 'CL',
            'currency': 'CLP',
            'courier_pricing': 'flat',
            'courier_flat_fare': 2500,
          },
        ),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 500));
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('goldens/restaurante_solo_repartidor_perfil_movil.png'));
  });
}
