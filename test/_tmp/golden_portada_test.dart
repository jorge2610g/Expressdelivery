import 'package:flutter/services.dart';
import 'dart:typed_data';
import 'dart:io';
import 'package:expressdelivery/express_delivery_v2_page.dart';
import 'package:expressdelivery/services/express_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class FakeSvc extends ExpressService {
  @override
  Future<Map<String, dynamic>> marketplaceHomeV2({String? zoneId, double? latitude, double? longitude, String? addressId}) async => {
    'enabled': true, 'zone': {'id': 'z', 'country_code': 'CL'},
    'categories': [], 'unread_notifications': 3,
  };
  @override
  Future<Map<String, dynamic>> marketplaceCategoryFeedV2({required String categoryKey, String? zoneId, String sort = 'recommended', bool onlyDeals = false, bool onlyPlus = false, int? maxEta}) async => {
    'merchants': [
      {'id': 'm1', 'name': 'Sabores del Puerto', 'is_open': true, 'currency_code': 'CLP', 'rating': 4.8, 'eta_min': 20, 'eta_max': 35, 'delivery_fee': 1500, 'category_key': categoryKey},
    ],
    'products': [
      {'id': 'p1', 'merchant_id': 'm1', 'name': 'Almuerzo del día', 'merchant_name': 'Sabores del Puerto', 'price': 4900, 'currency_code': 'CLP', 'discount_percent': 17},
    ],
    'tags': [],
  };
  @override
  Future<Map<String, dynamic>> marketplaceMerchantDetailV2(String id) async => {
    'merchant': {'id': 'm1', 'name': 'Sabores del Puerto', 'description': 'Comida casera chilena', 'rating': 4.8, 'eta_min_minutes': 20, 'eta_max_minutes': 35, 'delivery_fee': 1500, 'plus_enabled': true, 'currency_code': 'CLP', 'category_key': 'restaurants', 'address': 'Bolívar 520, Iquique', 'minimum_order': 3000},
    'menu_sections': [{'id': 's1', 'name': 'Almuerzos'}, {'id': 's2', 'name': 'Para compartir'}],
    'products': [
      {'id': 'p1', 'merchant_id': 'm1', 'name': 'Almuerzo del día', 'description': 'Plato de fondo, ensalada y pan', 'price': 5900, 'effective_price': 4900, 'section_name': 'Almuerzos', 'menu_section_id': 's1', 'currency_code': 'CLP'},
      {'id': 'p2', 'merchant_id': 'm1', 'name': 'Pollo asado con arroz', 'description': 'Un cuarto de pollo con papa', 'price': 5500, 'effective_price': 5500, 'section_name': 'Almuerzos', 'menu_section_id': 's1', 'currency_code': 'CLP'},
    ],
    'reviews': [{'rating': 5, 'comment': 'Muy buena presentación y entrega rápida.', 'created_at': '2026-12-18T10:00:00Z'}],
  };
  @override
  Future<Map<String, dynamic>> marketplaceProductDetailV2(String id) async => {
    'product': {'id': 'p1', 'merchant_id': 'm1', 'merchant_name': 'Sabores del Puerto', 'name': 'Almuerzo del día', 'description': 'Plato de fondo, ensalada y pan', 'price': 5900, 'effective_price': 4900, 'rating': 4.8, 'currency_code': 'CLP'},
    'modifier_groups': [
      {'id': 'g1', 'name': 'Elige tu plato de fondo', 'min_select': 1, 'max_select': 1, 'required': true, 'options': [
        {'id': 'o1', 'name': 'Pollo asado', 'price_delta': 0}, {'id': 'o2', 'name': 'Cazuela', 'price_delta': 0}, {'id': 'o3', 'name': 'Lasaña', 'price_delta': 1000}]},
      {'id': 'g2', 'name': 'Agregados', 'min_select': 0, 'max_select': 3, 'required': false, 'options': [
        {'id': 'o4', 'name': 'Papas fritas', 'price_delta': 1500}]},
    ],
    'reviews': [], 'recommendations': [],
  };
  @override
  Future<Map<String, dynamic>> marketplaceServiceHomeV1({required String categoryKey, String? zoneId}) async => {
    'enabled': true,
    'banners': [{'title': 'Pide lo que se te antoja'}],
    'categories': [{'tag_key': 'pizza', 'name': 'Pizza'}, {'tag_key': 'h', 'name': 'Hamburguesas'}],
  };
}

Future<void> fuentes() async {
  const d = '/home/user/fl/flutter/bin/cache/artifacts/material_fonts/';
  final r = FontLoader('Roboto');
  for (final f in ['Roboto-Regular.ttf', 'Roboto-Medium.ttf', 'Roboto-Bold.ttf']) {
    r.addFont(Future.value(ByteData.sublistView(File(d + f).readAsBytesSync())));
  }
  await r.load();
  final i = FontLoader('MaterialIcons')..addFont(Future.value(ByteData.sublistView(File(d + 'MaterialIcons-Regular.otf').readAsBytesSync())));
  await i.load();
}

Future<void> pantalla(WidgetTester tester, Size size, double scale, String name,
    Future<void> Function() pasos) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  await tester.pumpWidget(const SizedBox());
  await tester.pumpWidget(RepaintBoundary(key: const ValueKey('g'), child: MaterialApp(debugShowCheckedModeBanner: false,
    home: ExpressDeliveryV2Page(service: FakeSvc(), initialCategoryKey: 'restaurants', embeddedInServiceBar: true, onOpenServices: () {}, sharedCart: SharedMarketCart()),
  )));
  for (var i = 0; i < 4; i++) { await tester.pump(const Duration(milliseconds: 400)); }
  await pasos();
  await expectLater(find.byKey(const ValueKey('g')), matchesGoldenFile('$name.png'));
  expect(tester.takeException(), isNull, reason: name);
}

void main() {
  late bool init;
  setUpAll(() async {
    await fuentes();
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(url: 'https://x.supabase.co', anonKey: 'k', authOptions: const FlutterAuthClientOptions(autoRefreshToken: false, detectSessionInUri: false));
  });
  for (final cfg in [(const Size(390, 844), 1.0, 'a'), (const Size(320, 700), 1.3, 'b')]) {
    testWidgets('flujo ${cfg.$3}', (tester) async {
      final (size, scale, tag) = cfg;
      await pantalla(tester, size, scale, 'portada_$tag', () async {});
      // abrir local
      await pantalla(tester, size, scale, 'local_$tag', () async {
        await tester.scrollUntilVisible(find.text('Sabores del Puerto').last, 300, scrollable: find.byType(Scrollable).first);
        await tester.ensureVisible(find.text('Sabores del Puerto').last); await tester.pump(); await tester.tap(find.text('Sabores del Puerto').last);
        for (var i = 0; i < 4; i++) { await tester.pump(const Duration(milliseconds: 400)); }
      });
      Future<void> esp() async { for (var i = 0; i < 4; i++) { await tester.pump(const Duration(milliseconds: 400)); } }
      await pantalla(tester, size, scale, 'producto_$tag', () async {
        await tester.ensureVisible(find.text('Sabores del Puerto').last); await tester.pump();
        await tester.tap(find.text('Sabores del Puerto').last);
        await esp();
        await tester.tap(find.text('Almuerzo del día').first);
        await esp();
      });
      await pantalla(tester, size, scale, 'carrito_$tag', () async {
        await tester.ensureVisible(find.text('Sabores del Puerto').last); await tester.pump();
        await tester.tap(find.text('Sabores del Puerto').last);
        await esp();
        await tester.tap(find.text('Almuerzo del día').first);
        await esp();
        await tester.tap(find.text('Pollo asado'));
        await tester.pump();
        await tester.tap(find.textContaining('Agregar ·'));
        await esp();
        await tester.tap(find.textContaining('Ver carrito'));
        await esp();
      });
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 30));
      tester.platformDispatcher.clearAllTestValues();
    });
  }
}
