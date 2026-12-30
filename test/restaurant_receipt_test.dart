import 'package:flutter/services.dart';
import 'package:expressdelivery/design/express_tokens.dart';
import 'package:expressdelivery/marketplace_merchant_page.dart';
import 'package:expressdelivery/restaurant_print_link.dart';
import 'package:expressdelivery/restaurant_printer.dart';
import 'package:expressdelivery/restaurant_receipt.dart';
import 'package:expressdelivery/restaurant_shell.dart';
import 'package:expressdelivery/services/express_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> _detail({String method = 'mercado_pago', String paid = 'paid', String cur = 'CLP'}) => {
      'order': {
        'status': 'confirmed', 'payment_method': method, 'payment_status': paid, 'currency_code': cur,
        'created_at': '2026-12-23T15:10:00Z', 'subtotal': 23300, 'product_discount': 1000, 'coupon_discount': 1000,
        'customer_delivery_fee': 2000, 'tip_amount': 500, 'total_amount': 24800,
        'merchant_note': 'Sin cebolla, por favor', 'customer_note': null,
        'billing_profile_snapshot': {'legal_name': 'Comercial Ñuble SpA', 'tax_id': '76.000.000-0', 'country_code': cur == 'BOB' ? 'BO' : 'CL', 'email': 'no-sale@x.cl'},
      },
      'merchant': {'name': 'Pizza Tattu'},
      'items': [
        {
          'product_name': 'Hamburguesa royal', 'quantity': 2, 'line_total': 13800, 'customer_note': 'Cremas aparte',
          'selected_modifiers': [
            {'group_name': 'Salsas', 'name': 'Mayonesa'},
            {'group_name': 'Salsas', 'name': 'Ají'},
            {'group_name': 'Acompañamiento', 'name': 'Papas al hilo'},
          ],
        },
        {'product_name': 'Crujiente familiar con un nombre muy largo para el papel', 'quantity': 1, 'line_total': 9500, 'selected_modifiers': []},
      ],
    };

String _plain(List<ReceiptLine> r, {int mm = 80}) =>
    [for (final l in r) ...receiptTextRows(l, paperMm: mm)].join('\n');

void main() {
  test('la boleta lleva cliente, factura, nota, opciones, montos y pago', () {
    final t = _plain(buildReceipt(_detail(), orderId: 'c29b7d35-aaaa', customerName: 'Diego Soto'));
    for (final s in [
      '* DOCUMENTO NO FISCAL *', '#C29B7D', 'C29B7D35', 'Diego Soto', 'Facturar a: Comercial Ñuble SpA',
      'RUT: 76.000.000-0', 'Medio de pago: Mercado Pago', 'Sin cebolla, por favor', '2x Hamburguesa royal',
      '**Cremas aparte**', 'Salsas', 'Mayonesa', 'Papas al hilo', r'$ 23.300', r'- $ 1.000', r'$ 24.800',
      'MERCADO PAGO * PAGADO', 'Pizza Tattu',
    ]) {
      expect(t, contains(s));
    }
    expect(t, isNot(contains('no-sale')), reason: 'el correo del cliente no va en la boleta');
    expect('Descuento'.allMatches(t).length, 1, reason: 'el cupón ya está dentro del descuento');
  });

  test('las líneas entran en el papel de 80 y de 58 mm', () {
    for (final (mm, cols) in [(80, 48), (58, 32)]) {
      for (final l in buildReceipt(_detail(), orderId: 'c29b7d35-aaaa', customerName: 'Ana')) {
        final max = l.kind == ReceiptKind.big || l.kind == ReceiptKind.brand ? cols ~/ 2 : cols;
        for (final r in receiptTextRows(l, paperMm: mm)) {
          expect(r.length, lessThanOrEqualTo(max), reason: r);
        }
      }
    }
  });

  test('Bolivia usa NIT y Bs con centavos', () {
    final t = _plain(buildReceipt(_detail(method: 'cash', paid: 'pending', cur: 'BOB'), orderId: 'a'));
    expect(t, contains('NIT: 76.000.000-0'));
    expect(t, contains('EFECTIVO * POR COBRAR'));
    expect(receiptAmount(1234.5, 'BOB'), 'Bs 1.234,50');
  });

  test('solo se imprime sola cuando se puede preparar', () {
    Map<String, dynamic> o(String s, String m, String p) => {'status': s, 'payment_method': m, 'payment_status': p};
    expect(receiptReady(o('pending', 'cash', 'pending')), isTrue);
    expect(receiptReady(o('pending', 'mercado_pago', 'pending')), isFalse);
    expect(receiptReady(o('confirmed', 'mercado_pago', 'paid')), isTrue);
    expect(receiptReady(o('payment_review', 'transfer', 'under_review')), isFalse);
    expect(receiptReady(o('cancelled', 'cash', 'pending')), isFalse);
    expect(receiptReady(o('delivered', 'transfer', 'paid')), isFalse);
  });

  test('ESC/POS: tildes en la página 850, sin tildes si se apaga, corte solo en 80 mm', () {
    final a = receiptEscPos([const ReceiptLine('Ñandú 😀')]);
    expect(a.sublist(0, 7), [0x1B, 0x40, 0x1C, 0x2E, 0x1B, 0x74, 2]);
    expect(a, containsAllInOrder([0xA5, 0x61, 0x6E, 0x64, 0xA3, 0x0A]));
    expect(a.sublist(a.length - 4), [0x1D, 0x56, 66, 0]);
    final b = receiptEscPos([const ReceiptLine('Ñandú')], paperMm: 58, accents: false);
    expect(String.fromCharCodes(b), contains('Nandu\n'));
    expect(b.sublist(b.length - 3), [0x1B, 0x64, 4]);
  });

  test('el HTML escapa lo que escribe el cliente', () {
    final d = _detail();
    (d['order'] as Map)['merchant_note'] = '<script>alert(1)</script>';
    final h = receiptHtml([buildReceipt(d, orderId: 'a'), buildTestReceipt('X')]);
    expect(h, isNot(contains('<script>')));
    expect('<section>'.allMatches(h).length, 2);
  });

  test('se respeta el encendido o apagado que el local ya tenía', () async {
    for (final (old, mode) in [(true, PrintMode.auto), (false, PrintMode.off), (null, PrintMode.ask)]) {
      SharedPreferences.setMockInitialValues({if (old != null) 'restaurant_autoprint': old});
      await RestaurantPrinter.instance.load();
      expect(RestaurantPrinter.instance.mode, mode);
    }
    await RestaurantPrinter.instance.update(target: const PrinterTarget(PrinterKind.network, '192.168.1.5', 'Cocina'), paperMm: 58);
    await RestaurantPrinter.instance.load();
    expect(RestaurantPrinter.instance.target?.name, 'Cocina');
    expect(RestaurantPrinter.instance.paperMm, 58);
    await RestaurantPrinter.instance.update(forget: true, paperMm: 80);
  });

  testWidgets('dentro del pedido: imprimir, nota del cliente y opciones', (tester) async {
    for (final size in const [Size(360, 740), Size(1280, 900)]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        theme: ExpressTheme.light(),
        home: MarketplaceMerchantOrderPage(
            key: ValueKey(size), service: ExpressService(), orderId: 'c29b7d35-aaaa',
            summary: const {'customer_name': 'Diego Soto'}, debugDetail: _detail()),
      ));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Imprimir boleta'), findsOneWidget);
      expect(find.text('«Sin cebolla, por favor»'), findsOneWidget);
      expect(find.text('Salsas: Mayonesa, Ají'), findsOneWidget);
      expect(find.text('«Cremas aparte»'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('en el teléfono están sonido, impresión y abrir o cerrar', (tester) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: ExpressTheme.light(),
      home: RestaurantPortalShell(
        service: ExpressService(),
        access: const [{'merchant_id': 'm1', 'merchant_name': 'Pizza Tattu'}],
        onLogout: () async {},
        debugState: const {'role': 'owner', 'currency': 'CLP', 'merchant': {'open_override': true}},
        debugProfile: const {'courier_mode': 'both'},
        debugSection: RestaurantSection.home,
      ),
    ));
    await tester.pump();
    expect(tester.takeException(), isNull);
    await tester.tap(find.byIcon(Icons.print_outlined));
    await tester.pumpAndSettle();
    expect(find.text('Automática'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.byTooltip('Cerrar'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();
    expect(find.text('Recibiendo pedidos'), findsOneWidget);
  });

  for (final (name, size) in const [('teléfono', Size(360, 740)), ('web', Size(1280, 800))]) {
    testWidgets('Inicio en $name: accesos rápidos arriba, sin bajar', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        theme: ExpressTheme.light(),
        home: RestaurantPortalShell(
          service: ExpressService(),
          access: const [{'merchant_id': 'm1', 'merchant_name': 'Pizza Tattu'}],
          onLogout: () async {},
          debugState: const {'role': 'owner', 'currency': 'CLP', 'merchant': {'open_override': true}},
          debugProfile: const {'courier_mode': 'both'},
          debugSection: RestaurantSection.home,
        ),
      ));
      await tester.pump();
      expect(tester.takeException(), isNull);
      final board = tester.getTopLeft(find.text('Pedidos hoy')).dy;
      for (final label in ['Agregar producto', 'Pedir repartidor', 'Horarios', 'Reportes', 'Balance']) {
        // El último: en la web el menú lateral repite algunos nombres.
        final box = tester.getRect(find.text(label).last);
        expect(box.bottom, lessThan(board), reason: label);
        expect(box.bottom, lessThan(size.height), reason: label);
      }
      expect(find.text('Accesos rápidos'), findsNothing);
      await tester.tap(find.byIcon(Icons.insights_rounded).last);
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.text('Pedidos hoy'), findsNothing);
    });
  }

  testWidgets('la app ofrece Bluetooth, red y USB; la web explica cómo quitar la ventana', (tester) async {
    for (final direct in [true, false]) {
      await tester.pumpWidget(MaterialApp(
          home: Scaffold(body: RestaurantPrinterSettings(key: ValueKey(direct), direct: direct))));
      expect(find.text('Bluetooth'), direct ? findsOneWidget : findsNothing);
      expect(find.text('Cable USB'), direct ? findsOneWidget : findsNothing);
      expect(find.textContaining('--kiosk-printing'), direct ? findsNothing : findsOneWidget);
    }
  });

  testWidgets('en iPhone solo la impresora de red, sin selector ni Bluetooth, USB o Chrome', (tester) async {
    final before = RestaurantPrintLink.kinds;
    RestaurantPrintLink.kinds = const [PrinterKind.network];
    addTearDown(() => RestaurantPrintLink.kinds = before);
    final calls = <MethodCall>[];
    const channel = MethodChannel('express/printer');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));
    await RestaurantPrinter.instance.update(forget: true);

    await tester.pumpWidget(const MaterialApp(
        home: Scaffold(body: RestaurantPrinterSettings(direct: true))));
    expect(find.byType(ChoiceChip), findsNWidgets(2)); // solo el ancho del papel
    expect(find.text('Dirección IP'), findsOneWidget);
    for (final word in ['Bluetooth', 'USB', 'Chrome', 'kiosk', 'Vincular']) {
      expect(find.textContaining(word), findsNothing, reason: word);
    }

    await RestaurantPrintLink.bluetooth();
    await RestaurantPrintLink.usb();
    await RestaurantPrintLink.openBluetoothSettings();
    await expectLater(
        RestaurantPrintLink.send(
            const PrinterTarget(PrinterKind.bluetooth, '00:11', 'Vieja'), Uint8List(1)),
        throwsA(isA<PrinterException>()));
    expect(calls, isEmpty);
  });
}
