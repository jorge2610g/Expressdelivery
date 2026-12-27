import 'dart:io';

import 'package:expressdelivery/design/express_tokens.dart';
import 'package:expressdelivery/restaurant_product_editor.dart';
import 'package:expressdelivery/restaurant_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'restaurant_shot_fonts.dart';

/// Capturas del editor de producto y del diálogo de grupo; solo con EXPRESS_GOLDEN=1.
final bool _skipShots = Platform.environment['EXPRESS_GOLDEN'] != '1';

Map<String, dynamic> _opt(String id, String n, num p, {bool active = true}) =>
    {'id': id, 'name': n, 'price_delta': p, 'active': active};

final _toppings = <String, dynamic>{
  'id': 'g3',
  'name': 'Agrega toppings',
  'required': false,
  'min_select': 0,
  'max_select': 3,
  'free_select': 0,
  'options': [
    _opt('o1', 'Champiñón', 1000),
    _opt('o2', 'Aceituna', 1000),
    _opt('o3', 'Pepperoni', 1500),
    _opt('o4', 'Tocino', 1500, active: false),
    _opt('o5', 'Jalapeño', 800),
  ],
};

Map<String, dynamic> _editorData() => {
      'feature_enabled': true,
      'role': 'owner',
      'currency': 'CLP',
      'product': {
        'id': 'p1',
        'name': 'Pizza Hawaiana BBQ',
        'description': 'Pollo desmechado, piña, cebolla morada, cilantro y salsa BBQ.',
        'price': 9900,
        'promo_price': 7500,
        'promo_start_at': '2026-12-16T12:00:00Z',
        'promo_end_at': '2026-12-31T20:00:00Z',
        'active': true,
        'is_featured': true,
        'category_id': 'c1',
        'image_url': '',
      },
      'categories': [
        {'id': 'c1', 'name': 'Pizzas'},
        {'id': 'c2', 'name': 'Bebidas'}
      ],
      'groups': [
        {
          'id': 'g1',
          'name': 'Tamaño',
          'required': true,
          'min_select': 1,
          'max_select': 1,
          'free_select': 0,
          'options': [_opt('a', 'Personal', 0), _opt('b', 'Mediana', 3000), _opt('c', 'Familiar', 6000)],
        },
        {
          'id': 'g2',
          'name': 'Tipo de masa',
          'required': true,
          'min_select': 1,
          'max_select': 1,
          'free_select': 0,
          'options': [_opt('d', 'Tradicional', 0), _opt('e', 'Delgada', 0), _opt('f', 'Borde de queso', 2000)],
        },
        _toppings,
        {
          'id': 'g4',
          'name': 'Quitar ingredientes',
          'required': false,
          'min_select': 0,
          'max_select': 3,
          'free_select': 0,
          'options': [_opt('h', 'Sin cebolla', 0), _opt('i', 'Sin cilantro', 0), _opt('j', 'Sin piña', 0)],
        },
      ],
      'recommended_ids': ['x1', 'x2'],
      'other_products': [
        {'id': 'x1', 'name': 'Coca-Cola 1,5 L'},
        {'id': 'x2', 'name': 'Papas fritas'},
        {'id': 'x3', 'name': 'Alitas x6'},
      ],
    };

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

  final editors = <(String, Size)>[
    ('escritorio', const Size(1280, 1800)),
    ('movil', const Size(390, 3300)),
  ];
  for (final (name, size) in editors) {
    shotWidgets('portal restaurantes · editor de producto · $name', (tester) async {
      tester.view.physicalSize = size * 2;
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: RUi.theme(),
        home: RestaurantProductEditorPage(merchantId: 'm1', data: _editorData()),
      ));
      await tester.pump(const Duration(milliseconds: 300));
      await expectLater(find.byType(MaterialApp),
          matchesGoldenFile('goldens/restaurante_editor_producto_$name.png'));
    });
  }

  // Modo crear: la misma pantalla, vacía.
  for (final (name, size) in editors) {
    shotWidgets('portal restaurantes · producto nuevo · $name', (tester) async {
      tester.view.physicalSize = size * 2;
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: RUi.theme(),
        home: RestaurantProductEditorPage(merchantId: 'm1', data: {
          ..._editorData(),
          'product': null,
          'groups': <Map<String, dynamic>>[],
          'recommended_ids': <String>[],
        }),
      ));
      await tester.pump(const Duration(milliseconds: 300));
      await expectLater(find.byType(MaterialApp),
          matchesGoldenFile('goldens/restaurante_producto_nuevo_$name.png'));
    });
  }

  shotWidgets('portal restaurantes · diálogo de grupo de opciones', (tester) async {
    tester.view.physicalSize = const Size(1100, 900) * 2;
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: RUi.theme(),
      home: Scaffold(
        backgroundColor: const Color(0xFF6B7280),
        body: RestaurantOptionGroupDialog(group: _toppings, currency: 'CLP', canDelete: true),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 300));
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('goldens/restaurante_editor_grupo_dialogo.png'));
  });
}
