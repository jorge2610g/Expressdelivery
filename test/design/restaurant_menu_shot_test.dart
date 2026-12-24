import 'dart:io';

import 'package:expressdelivery/local_store_page.dart';
import 'package:expressdelivery/services/express_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'restaurant_shot_fonts.dart';

// Menú propio del local (/local/<nombre>), códigos H2 y H3 de la maqueta.
const _store = {
  'id': 'm1',
  'name': 'La Brasa Iquique',
  'zone_id': 'z1',
  'category_key': 'restaurants',
  'country_code': 'CL',
  'currency_code': 'CLP',
  'rating': 4.8,
  'delivery_fee': 2000,
  'is_open': true,
  'prep_min_minutes': 25,
  'prep_max_minutes': 40,
};

Map<String, dynamic> _p(String id, String name, int price, String section) => {
      'id': id,
      'merchant_id': 'm1',
      'merchant_name': 'La Brasa Iquique',
      'name': name,
      'price': price,
      'effective_price': price,
      'currency_code': 'CLP',
      'section_name': section,
      'is_available': true,
    };

class _Fake implements ExpressService {
  @override
  Future<Map<String, dynamic>> marketplaceMerchantDetailV2(String id) async => {
        'merchant': _store,
        'products': [
          _p('1', 'Pollo 1/4 a la leña', 5900, 'Pollos'),
          _p('2', 'Pollo 1/2 a la leña', 10900, 'Pollos'),
          _p('3', 'Combo familiar con papas y bebida grande', 19900, 'Combos'),
          _p('4', 'Hamburguesa doble', 6900, 'Hamburguesas'),
        ],
      };

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError(invocation.memberName.toString());
}

void main() {
  final golden = Platform.environment['EXPRESS_GOLDEN'] == '1';
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'http://127.0.0.1:1',
      publishableKey: 'test',
      debug: false,
      authOptions: const FlutterAuthClientOptions(autoRefreshToken: false),
    );
    await loadPortalShotFonts();
  });

  for (final (suffix, size) in [
    ('movil', const Size(360, 780)),
    ('web', const Size(1280, 860)),
  ]) {
    shotWidgets('menu del local $suffix', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        debugShowCheckedModeBanner: false,
        home: LocalStorePage(
          slug: 'la-brasa',
          userId: null,
          initialCart: '',
          service: _Fake(),
          loadStore: (_) async => _store,
          authPage: (_) => const SizedBox(),
          gate: (child) => child,
          onSignOut: () async {},
        ),
      ));
      Future<void> settle() async {
        for (var i = 0; i < 8; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
      }

      await settle();
      Future<void> capture(String name) async {
        if (!golden) return;
        await expectLater(find.byType(MaterialApp),
            matchesGoldenFile('goldens/restaurante_$name.png'));
      }

      await capture('menu_$suffix');
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 60));
    });
  }
}
