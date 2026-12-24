import 'dart:io';

import 'package:expressdelivery/design/express_tokens.dart';
import 'package:expressdelivery/marketplace_merchant_catalogue.dart';
import 'package:expressdelivery/marketplace_merchant_page.dart';
import 'package:expressdelivery/marketplace_merchant_settlements.dart';
import 'package:expressdelivery/restaurant_courier_page.dart';
import 'package:expressdelivery/restaurant_password.dart';
import 'package:expressdelivery/restaurant_payments_page.dart';
import 'package:expressdelivery/restaurant_portal_pages.dart';
import 'package:expressdelivery/restaurant_printer.dart';
import 'package:expressdelivery/restaurant_product_editor.dart';
import 'package:expressdelivery/restaurant_shell.dart';
import 'package:expressdelivery/restaurant_store_link.dart';
import 'package:expressdelivery/restaurant_ui.dart';
import 'package:expressdelivery/services/express_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'restaurant_shot_fonts.dart';

/// Ventanas y estados vacíos del portal; solo con EXPRESS_GOLDEN=1.
void main() {
  if (Platform.environment['EXPRESS_GOLDEN'] != '1') return;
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

  const phone = Size(390, 844), desk = Size(1280, 860);

  /// Abre `page`, hace lo que pida `open` y captura la pantalla entera.
  void shot(String name, Size size, Widget Function() page,
      [Future<void> Function(WidgetTester t)? open]) {
    shotWidgets('ventana · $name', (t) async {
      t.view.physicalSize = size * 2;
      t.view.devicePixelRatio = 2;
      addTearDown(t.view.reset);
      await t.pumpWidget(MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: RUi.theme(),
          home: Scaffold(backgroundColor: ExpressColors.ground, body: page())));
      await t.pump(const Duration(milliseconds: 500));
      await open?.call(t);
      // Dos pasos: la ventana se abre en el cuadro siguiente y luego entra.
      await t.pump(const Duration(milliseconds: 500));
      await t.pump(const Duration(milliseconds: 500));
      await expectLater(find.byType(MaterialApp),
          matchesGoldenFile('goldens/restaurante_v_$name.png'));
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 30));
    });
  }

  /// Ventana que se abre con una función, sobre una página vacía.
  Widget Function() opener(void Function(BuildContext) run) => () => Builder(builder: (context) {
        WidgetsBinding.instance.addPostFrameCallback((_) => run(context));
        return const SizedBox.expand();
      });

  Future<void> Function(WidgetTester) tap(Finder Function() f) => (t) async {
        await t.ensureVisible(f());
        await t.pump();
        await t.tap(f());
      };

  final profile = <String, dynamic>{
    'role': 'owner',
    'business_hours': {
      for (final d in ['mon', 'tue', 'wed', 'thu', 'fri'])
        d: [
          {'from': '11:00', 'to': '15:00'},
          {'from': '18:00', 'to': '23:00'},
        ],
    },
  };
  final cats = <Map<String, dynamic>>[
    {'id': '1', 'name': 'Pollos', 'product_count': 6, 'active': true},
    {'id': '2', 'name': 'Combos', 'product_count': 4, 'active': true},
  ];
  final pay = <String, dynamic>{
    'feature_enabled': true,
    'role': 'owner',
    'settings': {'cash_enabled': true, 'transfer_enabled': true},
    'zone': {'cash_enabled': true, 'transfer_enabled': true},
    'bank_accounts': [
      {
        'id': 'a1',
        'label': 'BancoEstado',
        'bank_name': 'BancoEstado',
        'account_type': 'Cuenta vista',
        'account_number': '12345678',
        'holder_name': 'Go Pollos SpA',
        'holder_tax_id': '76.123.456-7',
        'email': 'pagos@example.com',
        'active': true
      },
    ],
    'quick_replies': [
      {'id': 'q1', 'body': 'Recibimos tu comprobante, lo revisamos en un momento.'},
    ],
  };
  const mpOn = <String, dynamic>{
    'available': true,
    'connected': true,
    'last4': '1234',
    'nickname': 'GOPOLLOS',
    'site_id': 'MLC'
  };
  Widget payments() => RestaurantPaymentsPage(merchantId: 'm1', debugData: pay, debugMpStatus: mpOn);

  Map<String, dynamic> row(String n, String st, [String? trip]) => {
        'id': n,
        'customer_name': n,
        'customer_phone': '+56 9 1234 5678',
        'destination_address': 'Barros Arana, Iquique',
        'service_type': 'collect',
        'collect_amount': 12000,
        'delivery_fee': 2500,
        'currency': 'CLP',
        'created_at': '2026-12-23T12:02:00',
        'status': st,
        'trip_status': trip,
      };
  final group = <String, dynamic>{
    'id': 'g3',
    'name': 'Agrega toppings',
    'required': false,
    'min_select': 0,
    'max_select': 3,
    'options': [
      {'id': 'o1', 'name': 'Champiñón', 'price_delta': 1000, 'active': true},
      {'id': 'o2', 'name': 'Tocino', 'price_delta': 1500, 'active': false},
    ],
  };
  Map<String, dynamic> catalogue(List<Map<String, dynamic>> products) => {
        'role': 'owner',
        'currency': 'CLP',
        'merchant': {'open_override': true},
        'stats': <String, dynamic>{},
        'products': products,
      };
  Widget products() => MarketplaceMerchantCataloguePage(
      merchantId: 'm1', merchantName: 'La Brasa Iquique', debugState: catalogue([]), embedded: true);
  final cuts = [
    {
      'id': 'c1',
      'week_start': '2026-12-14',
      'week_end': '2026-12-20',
      'amount': 14800,
      'currency_code': 'CLP',
      'orders': 23,
      'status': 'pending'
    },
  ];
  Widget categories(List<Map<String, dynamic>> c) =>
      RestaurantCategoriesPage(merchantId: 'm1', debugCategories: c, debugProfile: profile);

  for (final (suffix, size) in [('movil', phone), ('web', desk)]) {
    shot('clave_$suffix', size,
        opener((c) => showMerchantPasswordDialog(c, onSave: (_) async {})));
    shot('recupera_$suffix', size,
        opener((c) => showMerchantPasswordDialog(c, recovery: true, onSave: (_) async {})));
    shot(
        'impresion_$suffix',
        size,
        opener((c) => suffix == 'web'
            ? showPrinterSettings(c)
            : showModalBottomSheet<void>(
                context: c,
                isScrollControlled: true,
                useSafeArea: true,
                backgroundColor: ExpressColors.ground,
                builder: (_) => const RestaurantPrinterSettings(direct: true))));
    shot('pregunta_$suffix', size, opener((c) => askPrintReceipts(c, ['A1B2C3'])));
    shot('nuevo_producto_$suffix', size, products,
        tap(() => find.text('Nuevo producto').first));
    shot(
        'grupo_$suffix',
        size,
        opener((c) => showDialog<void>(
            context: c,
            builder: (_) => RestaurantOptionGroupDialog(
                group: group, currency: 'CLP', canDelete: true))));
    shot('categoria_nueva_$suffix', size, () => categories(cats),
        tap(() => find.text('Nueva categoría')));
    shot('tramo_$suffix', size,
        () => RestaurantHoursPage(merchantId: 'm1', debugProfile: profile), (t) async {
      final day = find.text(suffix == 'web' ? 'Viernes' : 'Vie');
      await t.ensureVisible(day);
      await t.pump();
      await t.tapAt(t.getCenter(day) + const Offset(150, 0));
      await t.pump();
      await t.ensureVisible(find.text('Copiar a los demás días'));
    });
    shot('categoria_editar_$suffix', size, () => categories(cats),
        tap(() => find.byIcon(Icons.edit_outlined).first));
    shot('cuenta_$suffix', size, payments, tap(() => find.byIcon(Icons.edit_outlined).first));
    shot('mensaje_$suffix', size, payments, tap(() => find.text('Agregar').last));
    shot('borrar_$suffix', size, payments, tap(() => find.byIcon(Icons.delete_outline_rounded).first));
    shot('mp_quitar_$suffix', size, payments, tap(() => find.text('Desconectar')));
    shot(
        'comprobante_$suffix',
        size,
        () => MarketplaceMerchantSettlementsPage(
            merchantId: 'm1', merchantName: 'La Brasa', debugCuts: cuts),
        tap(() => find.text('Pagar y subir comprobante').first));
    shot(
        'enlace_$suffix',
        size,
        opener((c) => showDialog<void>(
            context: c,
            builder: (_) => const StoreShareDialog(
                name: 'La Brasa Iquique', slug: 'la-brasa-iquique', open: true))));
    shot(
        'comparte_$suffix',
        size,
        opener((c) => showDialog<void>(
            context: c,
            builder: (_) => CourierShareDialog(row: row('María', 'driver_selected'), token: 'abc'))));
    shot(
        'detalle_$suffix',
        size,
        opener((c) => showDialog<void>(
            context: c, builder: (_) => CourierDetailsDialog(row: row('Andrea', 'completed')))));
    shot(
        'cancela_solicitud_$suffix',
        size,
        () => RestaurantCourierRequestsPage(merchantId: 'm1', debugRows: [row('José', 'searching')]),
        tap(() => find.text('Cancelar solicitud').first));

    // Estados vacíos.
    shot(
        'vacio_inicio_$suffix',
        size,
        () => RestaurantPortalShell(
              service: ExpressService(),
              access: const [
                {'merchant_id': 'm1', 'merchant_name': 'La Brasa Iquique'}
              ],
              onLogout: () async {},
              debugProfile: const {'courier_mode': 'both'},
              debugState: const {
                'role': 'owner',
                'currency': 'CLP',
                'merchant': {'auto_assign': false}
              },
              debugOrders: const [],
            ));
    shot(
        'vacio_pedidos_$suffix',
        size,
        () => MarketplaceMerchantPanelPage(
              service: ExpressService(),
              access: const [
                {'merchant_id': 'm1', 'merchant_name': 'La Brasa Iquique'}
              ],
              embedded: true,
              debugOrders: const [],
              debugOrderDetails: const {},
            ));
    shot('vacio_solicitudes_$suffix', size,
        () => const RestaurantCourierRequestsPage(merchantId: 'm1', debugRows: []));
    shot('vacio_productos_$suffix', size, products);
    shot('vacio_categorias_$suffix', size, () => categories(const []));
    shot(
        'vacio_balance_$suffix',
        size,
        () => const MarketplaceMerchantSettlementsPage(
            merchantId: 'm1', merchantName: 'La Brasa Iquique', debugCuts: []));
    shot(
        'vacio_resenas_$suffix',
        size,
        () => const RestaurantReviewsPage(merchantId: 'm1', debugData: {
              'summary': {'count': 0, 'average': 0},
              'reviews': <dynamic>[],
            }));
    shot(
        'vacio_pagos_$suffix',
        size,
        () => RestaurantPaymentsPage(merchantId: 'm1', debugMpStatus: mpOn, debugData: {
              ...pay,
              'bank_accounts': <dynamic>[],
              'quick_replies': <dynamic>[],
            }));
  }
}
