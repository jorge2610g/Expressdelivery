import 'dart:io';
import 'dart:typed_data';

import 'package:expressdelivery/design/express_tokens.dart';
import 'package:expressdelivery/marketplace_merchant_catalogue.dart';
import 'package:expressdelivery/marketplace_merchant_settlements.dart';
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

/// Capturas de Productos y Balance; solo con EXPRESS_GOLDEN=1.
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
  Map<String, dynamic> p(String id, String name, num price,
          {bool active = true, int sold = 0}) =>
      {'id': id, 'name': name, 'price': price, 'active': active, 'sold_count': sold, 'description': ''};
  final state = <String, dynamic>{
    'role': 'owner',
    'currency': 'BOB',
    'merchant': {'open_override': true},
    'stats': {'orders': 42, 'delivered': 35, 'pending': 3, 'sales_products': 1860},
    'products': [
      p('1', 'Pollo 1/4 a la leña', 18, sold: 120),
      p('2', 'Pollo 1/2 a la leña', 32, sold: 64),
      p('3', 'Combo familiar con papas y bebida grande', 95, sold: 12),
      p('4', 'Hamburguesa doble', 30),
      p('5', 'Alitas x6', 27, active: false, sold: 8),
      p('6', 'Papas grandes', 12),
      p('7', 'Coca-Cola 1L', 12),
      p('8', 'Ensalada mixta', 10),
    ],
  };
  Map<String, dynamic> cut(String id, String a, String b, num amount, int orders, String status) => {
        'id': id, 'week_start': a, 'week_end': b, 'amount': amount,
        'currency_code': 'BOB', 'orders': orders, 'status': status,
      };
  final cuts = [
    cut('c1', '2026-12-08', '2026-12-14', 148, 23, 'pending'),
    cut('c2', '2026-12-01', '2026-12-07', 210, 31, 'rejected'),
    cut('c3', '2026-11-24', '2026-11-30', 180, 27, 'under_review'),
    cut('c4', '2026-11-17', '2026-11-23', 165, 25, 'paid'),
    cut('c5', '2026-11-10', '2026-11-16', 120, 18, 'paid'),
  ];
  final pages = <(String, Widget)>[
    ('productos', MarketplaceMerchantCataloguePage(merchantId: 'm1', merchantName: 'Go Pollos Rhosse', debugState: state, embedded: true)),
    ('balance', MarketplaceMerchantSettlementsPage(merchantId: 'm1', merchantName: 'Go Pollos Rhosse', debugCuts: cuts)),
    ('balance_al_dia', MarketplaceMerchantSettlementsPage(merchantId: 'm1', merchantName: 'Go Pollos Rhosse', debugCuts: [cuts[3], cuts[4]])),
  ];
  for (final (name, size) in [('escritorio', const Size(1280, 1500)), ('movil', const Size(390, 1900))]) {
    for (final (page, widget) in pages) {
      testWidgets('$page · $name', (tester) async {
        tester.view.physicalSize = size * 2;
        tester.view.devicePixelRatio = 2;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: ExpressTheme.light(),
          home: Scaffold(body: widget),
        ));
        await tester.pump(const Duration(milliseconds: 500));
        await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/restaurante_${page}_$name.png'));
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 30));
      });
    }
  }
  testWidgets('productos · un producto · escritorio', (tester) async {
    tester.view.physicalSize = const Size(1280, 900) * 2;
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final one = {...state, 'products': [(state['products'] as List).first]};
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ExpressTheme.light(),
      home: Scaffold(
          body: MarketplaceMerchantCataloguePage(
              merchantId: 'm1', merchantName: 'Go Pollos Rhosse', debugState: one, embedded: true)),
    ));
    await tester.pump(const Duration(milliseconds: 500));
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('goldens/restaurante_productos_un_producto_escritorio.png'));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
  });
}
