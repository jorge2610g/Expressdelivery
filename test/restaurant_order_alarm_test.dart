import 'dart:io';

import 'package:expressdelivery/express_delivery_v2_page.dart' show marketCancelRefundText;
import 'package:expressdelivery/market_delivery_code_dialog.dart';
import 'package:expressdelivery/marketplace_order_chat.dart';
import 'package:expressdelivery/marketplace_merchant_page.dart';
import 'package:expressdelivery/restaurant_order_alarm.dart';
import 'package:expressdelivery/restaurant_shell.dart';
import 'package:expressdelivery/services/express_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide isTrue;

/// Servicio de mentira: guarda lo que se le pidió.
class _Service implements ExpressService {
  final calls = <String>[];
  @override
  Future<String?> marketplaceMerchantCancelOrder(
      {required String orderId, required String reason, String? refund}) async {
    calls.add('cancelar $orderId: $reason${refund == null ? '' : ' ($refund)'}');
    return switch (refund) {
      'yes' => 'processing',
      'no' => 'none',
      _ => view['auto'] == true ? 'processing' : null,
    };
  }

  /// Respuesta de la vista de devolución; vacío = falla la carga con [error].
  Map<String, dynamic> view = const {};
  Object error = const PostgrestException(message: 'sin función', code: 'PGRST202');
  @override
  Future<Map<String, dynamic>> marketplaceOrderRefundView(String orderId) async {
    if (view.isEmpty) throw error;
    return view;
  }
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

Map<String, dynamic> _order(String status, String method, String payment,
        {int minutes = 2, Object? accepted, String id = 'a1b2c3d4-0000'}) =>
    {
      'id': id,
      'status': status,
      'payment_method': method,
      'payment_status': payment,
      'accepted_at': accepted,
      'total_amount': 21400,
      'currency_code': 'CLP',
      'customer_name': 'Camila Reyes',
      'collector': 'merchant',
      'created_at':
          DateTime.now().toUtc().subtract(Duration(minutes: minutes)).toIso8601String(),
    };

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(url: 'http://127.0.0.1:1', anonKey: 'x');
  });

  test('suena solo lo que el local ya puede atender y no aceptó', () {
    bool rings(String s, String m, String p, {int minutes = 2, Object? accepted}) =>
        restaurantOrderNeedsAccept(_order(s, m, p, minutes: minutes, accepted: accepted));
    expect(rings('pending', 'cash', 'pending'), isTrue);
    expect(rings('pending', 'global_qr', 'paid'), isTrue);
    expect(rings('confirmed', 'mercado_pago', 'paid'), isTrue);
    expect(rings('preparing', 'mercado_pago', 'paid'), isTrue); // automática
    expect(rings('awaiting_merchant', 'transfer', 'pending'), isTrue);
    expect(rings('pending', 'mercado_pago', 'pending'), isFalse);
    expect(rings('awaiting_transfer', 'transfer', 'awaiting_receipt'), isFalse);
    expect(rings('preparing', 'transfer', 'paid'), isFalse);
    expect(rings('cancelled', 'cash', 'cancelled'), isFalse);
    expect(rings('pending', 'cash', 'pending', minutes: 200), isFalse);
    expect(rings('pending', 'cash', 'pending', accepted: '2026-12-23T12:00:00Z'), isFalse);
    // Servidor anterior: sin la columna no hay alarma.
    expect(restaurantOrderNeedsAccept(_order('pending', 'cash', 'pending')..remove('accepted_at')),
        isFalse);
  });

  test('cada sonido tiene su archivo y Campanas es el primero', () {
    expect(restaurantAlarmSounds.first.$1, 'campanas');
    for (final (key, _, _) in restaurantAlarmSounds) {
      expect(File('assets/sounds/pedido_$key.mp3').lengthSync(), greaterThan(5000));
    }
  });

  testWidgets('acceso temporal vencido con la página cerrada: cierra la sesión y ofrece volver', (t) async {
    SharedPreferences.setMockInitialValues({restaurantAdminAccessPrefsKey: 1000});
    addTearDown(() => SharedPreferences.setMockInitialValues({}));
    var closed = 0;
    await t.pumpWidget(MaterialApp(
      home: RestaurantPortalShell(
        service: _Service(),
        access: const [
          {'merchant_id': 'm1', 'merchant_name': 'La Brasa'}
        ],
        onLogout: () async {
          closed++;
          throw StateError('sin conexión');
        },
        debugState: const {'role': 'owner', 'currency': 'CLP', 'merchant': {}},
      ),
    ));
    await t.pump();
    await t.pump();
    expect(closed, 1);
    expect(find.text('El acceso temporal terminó'), findsOneWidget);
    expect(find.text('Volver al panel'), findsOneWidget);
    // Si el cierre falló, al recargar se vuelve a intentar.
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getInt(restaurantAdminAccessPrefsKey), 0);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('la alarma tapa el portal; «Ver pedido» la silencia y deja el aviso', (t) async {
    t.view.physicalSize = const Size(1280, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
      home: RestaurantPortalShell(
        service: _Service(),
        access: const [
          {'merchant_id': 'm1', 'merchant_name': 'La Brasa'}
        ],
        onLogout: () async {},
        debugState: const {
          'role': 'owner',
          'currency': 'CLP',
          'merchant': {'auto_assign': false}
        },
        debugOrders: [
          _order('pending', 'cash', 'pending'),
          _order('confirmed', 'mercado_pago', 'paid', id: 'b1b2c3d4-0000'),
        ],
        debugAlarm: true,
      ),
    ));
    await t.pump();
    await t.pump();
    expect(find.text('¡Pedido nuevo!'), findsOneWidget);
    expect(find.text('2 pedidos esperando'), findsOneWidget);
    expect(find.text('Aceptar pedido'), findsOneWidget);
    expect(find.text('Asignación manual'), findsOneWidget);
    await t.tap(find.text('No puedo atenderlo'));
    await t.pump(const Duration(milliseconds: 400));
    await t.pump(const Duration(milliseconds: 400));
    expect(find.text('¡Pedido nuevo!'), findsNothing);
    expect(find.textContaining('Hay 2 pedidos sin aceptar'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('cancelar exige motivo y avisa que hay que devolver el dinero', (t) async {
    final service = _Service();
    bool? done;
    await t.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () async => done = await cancelRestaurantOrder(context,
                service: service,
                order: _order('confirmed', 'transfer', 'paid'),
                code: 'A1B2C3',
                customer: 'Camila Reyes'),
            child: const Text('abrir'),
          ),
        ),
      ),
    ));
    await t.tap(find.text('abrir'));
    await t.pumpAndSettle();
    expect(find.textContaining('El dinero está en tu cuenta', findRichText: true), findsOneWidget);
    await t.tap(find.widgetWithText(FilledButton, 'Cancelar pedido'));
    await t.pump();
    expect(find.text('Elige un motivo.'), findsOneWidget);
    expect(service.calls, isEmpty);
    await t.tap(find.text('Producto no disponible'));
    await t.pump();
    await t.tap(find.widgetWithText(FilledButton, 'Cancelar pedido'));
    await t.pumpAndSettle();
    expect(done, isTrue);
    expect(service.calls, ['cancelar a1b2c3d4-0000: Producto no disponible']);
  });

  Future<void> openCancel(WidgetTester t, _Service service) async {
    await t.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => cancelRestaurantOrder(context,
                service: service,
                order: _order('confirmed', 'mercado_pago', 'paid'),
                code: 'A1B2C3',
                customer: 'Camila Reyes'),
            child: const Text('abrir'),
          ),
        ),
      ),
    ));
    await t.tap(find.text('abrir'));
    await t.pumpAndSettle();
    await t.tap(find.text('Producto no disponible'));
    await t.pump();
  }

  Finder rich(String text) => find.textContaining(text, findRichText: true);

  testWidgets('sin repartidor la devolución es automática', (t) async {
    final service = _Service()..view = const {'auto': true, 'ask': false};
    await openCancel(t, service);
    expect(rich('Se le devolverá el total por Mercado Pago, desde tu cuenta.'), findsOneWidget);
    expect(rich('tienes que devolvérselo'), findsNothing);
    await t.tap(find.widgetWithText(FilledButton, 'Cancelar pedido'));
    await t.pumpAndSettle();
    expect(service.calls, ['cancelar a1b2c3d4-0000: Producto no disponible']);
    expect(rich('está en proceso'), findsOneWidget);
  });

  for (final (button, value, message) in const [
    ('Cancelar y reembolsar', 'yes', 'está en proceso'),
    ('Cancelar sin reembolsar', 'no', 'sin reembolso'),
  ]) {
    testWidgets('con repartidor hay que elegir: $button', (t) async {
      final service = _Service()..view = const {'auto': true, 'ask': true};
      await openCancel(t, service);
      expect(find.text('Cancelar pedido'), findsNothing);
      await t.tap(find.widgetWithText(FilledButton, 'Continuar'));
      await t.pumpAndSettle();
      expect(find.text('¿Reembolsar al cliente?'), findsOneWidget);
      expect(service.calls, isEmpty);
      await t.tap(find.text(button));
      await t.pumpAndSettle();
      expect(service.calls, ['cancelar a1b2c3d4-0000: Producto no disponible ($value)']);
      expect(rich(message), findsOneWidget);
    });
  }

  testWidgets('si falla la consulta no se pide devolver a mano', (t) async {
    final service = _Service()..error = StateError('sin red');
    await openCancel(t, service);
    expect(rich('No pudimos comprobar la devolución'), findsOneWidget);
    expect(rich('tienes que devolvérselo'), findsNothing);
    // Al confirmar vuelve a consultar: con repartidor hay que elegir.
    service.view = const {'auto': true, 'ask': true};
    await t.tap(find.widgetWithText(FilledButton, 'Cancelar pedido'));
    await t.pumpAndSettle();
    expect(find.text('¿Reembolsar al cliente?'), findsOneWidget);
    expect(service.calls, isEmpty);
  });

  for (final (name, view) in const [
    ('apagado', <String, dynamic>{'auto': false, 'ask': false}),
    ('sin función en el servidor', <String, dynamic>{}),
  ]) {
    testWidgets('devolución $name: la ventana de siempre', (t) async {
      final service = _Service()..view = view;
      await openCancel(t, service);
      expect(rich('El dinero está en tu cuenta'), findsOneWidget);
      await t.tap(find.widgetWithText(FilledButton, 'Cancelar pedido'));
      await t.pumpAndSettle();
      expect(service.calls, ['cancelar a1b2c3d4-0000: Producto no disponible']);
      expect(find.text('Pedido cancelado. Avisamos al cliente con el motivo.'), findsOneWidget);
    });
  }

  for (final (status, text) in const [
    ('processing', 'La devolución está en proceso'),
    ('refunded', 'Devuelto'),
    ('failed', 'No se pudo devolver: Sin saldo. Express lo revisa'),
    ('none', 'Se eligió no reembolsar'),
    ('pending', 'Express decide la devolución'),
    ('unknown', 'No pudimos comprobar la devolución'),
    (null, 'a Camila Reyes: el dinero está en tu cuenta.'),
  ]) {
    testWidgets('pedido cancelado, devolución $status', (t) async {
      t.view.physicalSize = const Size(390, 2600);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(MaterialApp(
        home: MarketplaceMerchantOrderPage(
          service: _Service(),
          orderId: 'a1b2c3d4-0000',
          debugDetail: {
            'order': {
              ..._order('cancelled', 'mercado_pago', 'paid'),
              'cancelled_by': 'merchant',
            },
            'customer': const {'name': 'Camila Reyes'},
          },
          debugRefund: {'status': status, 'error': status == 'failed' ? 'Sin saldo.' : null},
        ),
      ));
      await t.pump(const Duration(milliseconds: 300));
      expect(find.textContaining(text), findsOneWidget);
      if (status != null) expect(find.textContaining('el dinero está en tu cuenta'), findsNothing);
    });
  }

  test('lo que lee el cliente según la devolución', () {
    String text(String? refund, [String payment = 'paid']) => marketCancelRefundText(
        paymentStatus: payment, refundStatus: refund, amount: r'$ 100');
    expect(text(null), r'Te devolverán $ 100 que ya pagaste.');
    expect(text('processing'), r'Te devolverán $ 100 que ya pagaste.');
    expect(text('none'), 'No corresponde reembolso. Puedes escribir al local o a Soporte.');
    expect(text('refunded'), r'Te devolvimos $ 100 que habías pagado.');
    expect(text(null, 'refunded'), r'Te devolvimos $ 100 que habías pagado.');
  });

  for (final driverPays in [true, false]) {
    testWidgets('repartidor · ${driverPays ? 'paga al local' : 'cobra al local'}', (t) async {
      bool? paid;
      await t.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async => paid = await confirmShopPayment(context,
                  orderLabel: '#A1B2C3',
                  driverPays: driverPays,
                  amount: 'CLP 2.500',
                  collect: 'CLP 21.400'),
              child: const Text('abrir'),
            ),
          ),
        ),
      ));
      await t.tap(find.text('abrir'));
      await t.pumpAndSettle();
      expect(find.text(driverPays ? '¿Ya le pagaste al local?' : '¿El local ya te pagó?'),
          findsOneWidget);
      await t.tap(find.text('No, todavía no'));
      await t.pumpAndSettle();
      if (driverPays) {
        expect(paid, isFalse);
        return;
      }
      expect(find.text('Pide tu pago al local'), findsOneWidget);
      await t.tap(find.text('Ya me pagó'));
      await t.pumpAndSettle();
      expect(paid, isTrue);
    });
  }

  testWidgets('el pedido muestra los datos del cliente, el motivo y el chat', (t) async {
    t.view.physicalSize = const Size(390, 2600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
      home: MarketplaceMerchantOrderPage(
        service: _Service(),
        orderId: 'a1b2c3d4-0000',
        debugDetail: {
          'order': {
            ..._order('cancelled', 'mercado_pago', 'paid'),
            'cancelled_by': 'merchant',
            'cancel_reason': 'Producto no disponible',
          },
          'customer': const {
            'name': 'Camila Reyes',
            'phone': '+56 9 1234 5678',
            'email': 'camila@example.com'
          },
          'messages': const [
            {'message_type': 'text', 'sender_role': 'customer', 'body': 'Sin cebolla'},
            {'message_type': 'system', 'sender_role': 'system', 'body': 'Cancelado'},
          ],
        },
      ),
    ));
    await t.pump(const Duration(milliseconds: 300));
    expect(t.takeException(), isNull);
    expect(find.text('+56 9 1234 5678'), findsOneWidget);
    expect(find.text('camila@example.com'), findsOneWidget);
    expect(find.text('Chat · 1'), findsOneWidget);
    expect(find.text('Motivo: Producto no disponible'), findsOneWidget);
    expect(find.textContaining('a Camila Reyes: el dinero está en tu cuenta.'), findsOneWidget);
    expect(find.text('Cancelar pedido'), findsNothing);
  });

  testWidgets('chat: solo textos, cada uno de su lado', (t) async {
    await t.pumpWidget(MaterialApp(
      home: OrderChatDialog(
        service: _Service(),
        orderId: 'x',
        title: 'Chat con Camila',
        asCustomer: false,
        live: false,
        initial: orderChatTexts(const [
          {'message_type': 'text', 'sender_role': 'customer', 'body': 'Hola'},
          {'message_type': 'bank_details', 'sender_role': 'merchant', 'body': 'Banco'},
          {'message_type': 'text', 'sender_role': 'merchant', 'body': 'Buenas'},
        ]),
      ),
    ));
    expect(find.text('Banco'), findsNothing);
    expect(t.getCenter(find.text('Hola')).dx, lessThan(t.getCenter(find.text('Buenas')).dx));
  });
}
