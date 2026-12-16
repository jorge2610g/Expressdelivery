import 'dart:io';

import 'package:expressdelivery/design/express_tokens.dart';
import 'package:expressdelivery/marketplace_merchant_page.dart';
import 'package:expressdelivery/services/express_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Future<void> _fonts() async {
  const root = '/root/flutter-sdk-new/bin/cache/artifacts/material_fonts';
  Future<ByteData> r(String n) async =>
      ByteData.view(Uint8List.fromList(await File('$root/$n').readAsBytes()).buffer);
  final f = FontLoader('Roboto')
    ..addFont(r('Roboto-Regular.ttf'))
    ..addFont(r('Roboto-Medium.ttf'))
    ..addFont(r('Roboto-Bold.ttf'));
  await f.load();
  final i = FontLoader('MaterialIcons')..addFont(r('MaterialIcons-Regular.otf'));
  await i.load();
}

/// Capturas del módulo Pedidos del portal; solo con EXPRESS_GOLDEN=1.
final bool _skipShots = Platform.environment['EXPRESS_GOLDEN'] != '1';

void main() {
  if (_skipShots) return;
  setUpAll(() async {
    await _fonts();
    ExpressType.family = 'Roboto';
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(url: 'http://127.0.0.1:1', anonKey: 'x');
  });
  final access = <Map<String, dynamic>>[
    {'merchant_id': 'm1', 'merchant_name': 'Go Pollos Rhosse'}
  ];
  final now = DateTime.now().toUtc();
  String ago(int m) => now.subtract(Duration(minutes: m)).toIso8601String();
  Map<String, dynamic> o(String id, String st, num total, String name, String pay, int m, {bool prio = false}) => {
        'id': id, 'status': st, 'total_amount': total, 'currency_code': 'BOB',
        'customer_name': name, 'payment_method': pay, 'created_at': ago(m), 'is_priority': prio,
      };
  final orders = [
    o('a1b2c3d4-0000', 'pending', 48, 'María Suárez', 'cash', 2, prio: true),
    o('b7c1d2e3-0000', 'pending', 35, 'Luis Vaca', 'global_qr', 4),
    o('e5f6a7b8-0000', 'preparing', 27, 'Carla Roca', 'transfer', 12),
    o('f1a2b3c4-0000', 'ready', 52, 'Jorge Méndez', 'cash', 21),
    o('c9d0e1f2-0000', 'delivering', 65, 'Ana Justiniano', 'global_qr', 30),
    o('d0d0d0d0-0000', 'delivered', 40, 'Pedro Áñez', 'cash', 90),
  ];
  final details = <String, Map<String, dynamic>>{
    'a1b2c3d4-0000': {
      'order': {
        'status': 'pending', 'payment_method': 'cash', 'payment_status': 'pending',
        'currency_code': 'BOB', 'created_at': ago(2), 'is_priority': true,
        'customer_note': 'Sin cebolla por favor, tocar timbre',
        'dropoff_address': 'Calle Cochabamba #452', 'distance_km': 2.1,
        'total_amount': 48,
      },
      'items': [
        {'product_name': 'Pollo 1/4 a la leña', 'quantity': 2, 'line_total': 36},
        {'product_name': 'Coca-Cola 1L', 'quantity': 1, 'line_total': 12},
      ],
      'messages': [],
      'financials': {
        'customer_total': 48, 'merchant_products_amount': 40, 'driver_payout': 6,
        'driver_tip': 2, 'merchant_owes_express': 4,
      },
    },
  };
  for (final (name, size, embedded) in [
    ('escritorio', const Size(1280, 800), true),
    ('movil', const Size(390, 844), true),
    ('sin_embeber_escritorio', const Size(1280, 800), false),
  ]) {
    testWidgets('pedidos · $name', (tester) async {
      tester.view.physicalSize = size * 2;
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ExpressTheme.light(),
        home: MarketplaceMerchantPanelPage(
          service: ExpressService(),
          access: access,
          embedded: embedded,
          debugOrders: orders,
          debugOrderDetails: details,
        ),
      ));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/restaurante_pedidos_$name.png'));
    });
  }
  testWidgets('pedidos · detalle móvil', (tester) async {
    tester.view.physicalSize = const Size(390, 1500) * 2;
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ExpressTheme.light(),
      home: MarketplaceMerchantOrderPage(
        service: ExpressService(),
        orderId: 'a1b2c3d4-0000',
        summary: orders.first,
        debugDetail: details['a1b2c3d4-0000'],
      ),
    ));
    await tester.pump(const Duration(milliseconds: 500));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/restaurante_pedidos_detalle_movil.png'));
  });
}
