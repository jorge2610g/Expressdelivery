import 'dart:io';
import 'dart:typed_data';

import 'package:expressdelivery/design/express_tokens.dart';
import 'package:expressdelivery/marketplace_merchant_page.dart';
import 'package:expressdelivery/marketplace_order_chat.dart';
import 'package:expressdelivery/restaurant_order_alarm.dart';
import 'package:expressdelivery/restaurant_shell.dart';
import 'package:expressdelivery/services/express_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Capturas de alarma, cancelar, cliente y chat; solo con EXPRESS_GOLDEN=1.
void main() {
  if (Platform.environment['EXPRESS_GOLDEN'] != '1') return;
  setUpAll(() async {
    final root =
        '${File(Platform.resolvedExecutable).parent.parent.parent.path}/material_fonts';
    Future<ByteData> r(String n) async =>
        ByteData.view(Uint8List.fromList(await File('$root/$n').readAsBytes()).buffer);
    final f = FontLoader('Roboto');
    for (final n in ['Regular', 'Medium', 'Bold', 'Black']) {
      f.addFont(r('Roboto-$n.ttf'));
    }
    await f.load();
    await (FontLoader('MaterialIcons')..addFont(r('MaterialIcons-Regular.otf'))).load();
    ExpressType.family = 'Roboto';
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(url: 'http://127.0.0.1:1', anonKey: 'x');
  });
  final created = DateTime.now().toUtc().subtract(const Duration(minutes: 2)).toIso8601String();
  final order = <String, dynamic>{
    'id': 'a1b2c3d4-0000',
    'status': 'preparing',
    'payment_method': 'mercado_pago',
    'payment_status': 'paid',
    'accepted_at': null,
    'preparing_at': DateTime.now().toUtc().subtract(const Duration(minutes: 5)).toIso8601String(),
    'total_amount': 21400,
    'currency_code': 'CLP',
    'collector': 'merchant',
    'customer_name': 'Camila Reyes',
    'created_at': created,
    'dropoff_address': 'Av. Arturo Prat 1450, Iquique',
    'distance_km': 2.1,
    'items': const [
      {'quantity': 1, 'product_name': 'Pollo 1/2 a la leña', 'line_total': 10900, 'customer_note': 'sin sal'},
      {'quantity': 2, 'product_name': 'Bebida 1,5 L', 'line_total': 7000},
    ],
  };
  Map<String, dynamic> detail(Map<String, dynamic> extra, {bool auto = true}) => {
        'order': {...order, ...extra},
        'items': order['items'],
        'merchant': {'auto_assign': auto},
        'customer': const {
          'name': 'Camila Reyes',
          'phone': '+56 9 1234 5678',
          'email': 'camila.reyes@example.com'
        },
        'messages': const [
          {'message_type': 'text', 'sender_role': 'customer', 'body': 'Hola, ¿puede ser sin cebolla?'},
          {'message_type': 'text', 'sender_role': 'merchant', 'body': 'Sí, claro. Va sin cebolla.'},
        ],
        'financials': const {'customer_total': 21400, 'merchant_products_amount': 17900},
      };
  Future<void> shot(WidgetTester t, String name, Size size, Widget child) async {
    t.view.physicalSize = size * 2;
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    await t.pumpWidget(
        MaterialApp(debugShowCheckedModeBanner: false, theme: ExpressTheme.light(), home: child));
    await t.pump(const Duration(milliseconds: 500));
    await t.pump(const Duration(milliseconds: 500));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/restaurante_$name.png'));
    await t.pumpWidget(const SizedBox());
  }

  Widget shell({required bool alarm, required bool auto}) => RestaurantPortalShell(
        service: ExpressService(),
        access: const [
          {'merchant_id': 'm1', 'merchant_name': 'La Brasa'}
        ],
        onLogout: () async {},
        debugState: {
          'role': 'owner',
          'currency': 'CLP',
          'merchant': {'auto_assign': auto}
        },
        debugOrders: [
          order,
          {...order, 'id': 'b1b2c3d4-0000', 'status': 'pending', 'payment_method': 'cash', 'payment_status': 'pending'},
        ],
        debugAlarm: alarm,
      );
  const phone = Size(390, 844), desk = Size(1280, 860);
  testWidgets('alarma', (t) => shot(t, 'alarma_movil', phone, shell(alarm: true, auto: true)));
  testWidgets('alarma web', (t) => shot(t, 'alarma_web', desk, shell(alarm: true, auto: false)));
  testWidgets('asignación', (t) => shot(t, 'asignacion_movil', phone, shell(alarm: false, auto: false)));
  testWidgets('asignación web', (t) => shot(t, 'asignacion_web', desk, shell(alarm: false, auto: true)));
  testWidgets('pedido', (t) => shot(t, 'pedido_cliente', const Size(390, 1500),
      MarketplaceMerchantOrderPage(
          service: ExpressService(), orderId: 'a1b2c3d4-0000', debugDetail: detail({}))));
  testWidgets('cancelado', (t) => shot(t, 'pedido_cancelado', const Size(390, 1300),
      MarketplaceMerchantOrderPage(
          service: ExpressService(),
          orderId: 'a1b2c3d4-0000',
          debugDetail: detail({
            'status': 'cancelled',
            'cancelled_by': 'merchant',
            'cancel_reason': 'Producto no disponible'
          }))));
  testWidgets('cancelar', (t) => shot(t, 'cancelar', phone,
      RestaurantCancelDialog(
          service: ExpressService(),
          order: order,
          code: 'A1B2C3',
          customer: 'Camila Reyes',
          debugReason: 'Producto no disponible')));
  testWidgets('sonidos', (t) => shot(t, 'sonidos', phone, Builder(builder: (context) {
        WidgetsBinding.instance.addPostFrameCallback((_) => showRestaurantSoundDialog(context,
            on: true, sound: 'campanas', onChanged: (_, __) {}));
        return const Scaffold();
      })));
  testWidgets('chat', (t) => shot(t, 'chat', phone,
      OrderChatDialog(
          service: ExpressService(),
          orderId: 'x',
          title: 'Chat con Camila Reyes',
          asCustomer: false,
          live: false,
          initial: orderChatTexts(detail({})['messages']))));
}
