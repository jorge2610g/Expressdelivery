import 'dart:io';

import 'package:expressdelivery/design/express_tokens.dart';
import 'package:expressdelivery/restaurant_portal_pages.dart';
import 'package:expressdelivery/services/express_service.dart';
import 'package:expressdelivery/restaurant_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'restaurant_shot_fonts.dart';

/// Capturas de las secciones del portal de restaurantes; solo con EXPRESS_GOLDEN=1.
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

  final profile = <String, dynamic>{
    'role': 'owner',
    'name': 'Go Pollos Rhosse',
    'description': 'Pollo a la leña y hamburguesas desde 2015.',
    'category_key': 'Pollo asado',
    'address': 'Av. Cipriano Barace, Trinidad',
    'minimum_order': 20,
    'delivery_fee': 8,
    'eta_min_minutes': 20,
    'eta_max_minutes': 35,
    'rating': 4.8,
    'review_count': 128,
    'currency': 'BOB',
    'transfer_instructions': 'Banco Unión · Cta. 1000123456 · Go Pollos Rhosse',
    'business_hours': {
      for (final d in ['mon', 'tue', 'wed', 'thu'])
        d: [
          {'from': '11:00', 'to': '15:00'},
          {'from': '18:00', 'to': '23:00'},
        ],
      'fri': [
        {'from': '11:00', 'to': '15:00'},
        {'from': '18:00', 'to': '23:59'},
      ],
      'sat': [
        {'from': '11:00', 'to': '23:59'},
      ],
      'sun': [],
    },
  };
  final cats = <Map<String, dynamic>>[
    {'id': '1', 'name': 'Pollos', 'product_count': 6, 'active': true},
    {'id': '2', 'name': 'Combos', 'product_count': 4, 'active': true},
    {'id': '3', 'name': 'Hamburguesas', 'product_count': 5, 'active': true},
    {'id': '4', 'name': 'Alitas', 'product_count': 3, 'active': true},
    {'id': '5', 'name': 'Acompañantes', 'product_count': 4, 'active': true},
    {'id': '6', 'name': 'Postres', 'product_count': 0, 'active': false},
  ];
  final report = <String, dynamic>{
    'totals': {
      'orders': 182,
      'sales': 7940,
      'average_ticket': 43.6,
      'tips': 120,
      'items': 410,
      'completion_rate': 98
    },
    'series': [
      for (var i = 0; i < 14; i++)
        {
          'period': '2026-12-${(i + 1).toString().padLeft(2, '0')}',
          'sales': 300 + i * 25 + (i.isEven ? 60 : -40),
        }
    ],
    'top_products': [
      {'name': 'Pollo 1/4 a la leña', 'quantity': 184},
      {'name': 'Combo familiar', 'quantity': 96},
      {'name': 'Hamburguesa doble', 'quantity': 71},
      {'name': 'Coca-Cola 1L', 'quantity': 66},
      {'name': 'Papas grandes', 'quantity': 40},
    ],
    'by_hour': [
      {'hour': 12, 'orders': 30},
      {'hour': 13, 'orders': 44},
      {'hour': 19, 'orders': 38},
      {'hour': 20, 'orders': 52},
      {'hour': 21, 'orders': 31},
    ],
    'orders': [],
  };
  final now = DateTime.now().toUtc();
  final reviews = <String, dynamic>{
    'summary': {'count': 6, 'average': 4.2},
    'reviews': [
      {'id': 'a', 'rating': 5, 'comment': 'El pollo llegó calientito y crocante, ¡excelente!', 'created_at': now.subtract(const Duration(hours: 2)).toIso8601String()},
      {'id': 'b', 'rating': 4, 'comment': 'Muy rico pero tardó un poco más de lo esperado.', 'created_at': now.subtract(const Duration(days: 1)).toIso8601String()},
      {'id': 'c', 'rating': 2, 'comment': 'Faltó la salsa que pedí.', 'created_at': now.subtract(const Duration(days: 3)).toIso8601String()},
      {'id': 'd', 'rating': 5, 'comment': '', 'created_at': now.subtract(const Duration(days: 9)).toIso8601String()},
      {'id': 'e', 'rating': 5, 'comment': 'Los mejores de Trinidad.', 'created_at': now.subtract(const Duration(days: 40)).toIso8601String()},
      {'id': 'f', 'rating': 4, 'comment': 'Buena porción.', 'created_at': now.subtract(const Duration(days: 41)).toIso8601String()},
    ],
  };
  final messages = <Map<String, dynamic>>[
    {'sender_role': 'user', 'body': 'Hola, ¿cómo cambio mi cuenta de pagos?'},
    {'sender_role': 'support', 'body': 'Hola. Escríbenos el banco y el número de cuenta y lo actualizamos hoy mismo.'},
    {'sender_role': 'user', 'body': 'Banco Unión, cuenta 1000123456.'},
  ];

  final pages = <(String, Size, Widget Function())>[
    ('perfil_escritorio', const Size(1280, 1700), () => RestaurantProfilePage(merchantId: 'm1', debugProfile: profile)),
    ('horarios_escritorio', const Size(1280, 800), () => RestaurantHoursPage(merchantId: 'm1', debugProfile: profile)),
    ('categorias_escritorio', const Size(1280, 800), () => RestaurantCategoriesPage(merchantId: 'm1', debugCategories: cats, debugProfile: profile)),
    ('reportes_escritorio', const Size(1280, 1000), () => RestaurantReportsPage(merchantId: 'm1', debugData: report, debugCurrency: 'BOB')),
    ('resenas_escritorio', const Size(1280, 800), () => RestaurantReviewsPage(merchantId: 'm1', debugData: reviews)),
    ('soporte_escritorio', const Size(1280, 800), () => RestaurantSupportPage(service: ExpressService(), debugMessages: messages)),
    ('perfil_movil', const Size(390, 2300), () => RestaurantProfilePage(merchantId: 'm1', debugProfile: profile)),
    ('soporte_movil', const Size(390, 844), () => RestaurantSupportPage(service: ExpressService(), debugMessages: messages)),
    ('categorias_movil', const Size(390, 900), () => RestaurantCategoriesPage(merchantId: 'm1', debugCategories: cats, debugProfile: profile)),
    ('resenas_movil', const Size(390, 1100), () => RestaurantReviewsPage(merchantId: 'm1', debugData: reviews)),
    ('horarios_movil', const Size(390, 1000), () => RestaurantHoursPage(merchantId: 'm1', debugProfile: profile)),
    ('reportes_movil', const Size(390, 1500), () => RestaurantReportsPage(merchantId: 'm1', debugData: report, debugCurrency: 'BOB')),
  ];
  for (final (name, size, build) in pages) {
    testWidgets('portal restaurantes · páginas · $name', (tester) async {
      tester.view.physicalSize = size * 2;
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: RUi.theme(),
        home: Scaffold(backgroundColor: ExpressColors.ground, body: build()),
      ));
      await tester.pump(const Duration(milliseconds: 500));
      await expectLater(find.byType(MaterialApp),
          matchesGoldenFile('goldens/restaurante_pagina_$name.png'));
    });
  }
}
