import 'dart:async';

import 'package:expressdelivery/express_delivery_v2_page.dart';
import 'package:expressdelivery/services/express_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _Fake implements ExpressService {
  _Fake(this.quote, {this.realQr = false});

  /// Null = la cotización falla.
  Map<String, dynamic>? quote;
  final bool realQr;

  @override
  Future<Map<String, dynamic>> marketplaceQuoteV2({
    required String merchantId,
    required List<Map<String, dynamic>> items,
    double distanceKm = 0,
    double tip = 0,
    bool priority = false,
    String? couponCode,
    double donation = 0,
  }) async {
    final value = quote;
    if (value == null) throw StateError('local cerrado');
    return value;
  }

  @override
  Future<Map<String, dynamic>> marketplaceMerchantDetailV2(String merchantId) async => {};

  @override
  Future<bool> marketplaceVeripagosRealTestEnabled({String? zoneId}) async => realQr;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Map<String, dynamic> _quote({bool cash = true, bool transfer = true, bool mp = false}) => {
      'cash_enabled': cash,
      'transfer_enabled': transfer,
      'mercado_pago_enabled': mp,
      'currency_code': 'CLP',
      'subtotal': 1000,
      'total_amount': 1500,
    };

void main() {
  Future<void> open(WidgetTester tester, _Fake service, {String channel = 'production'}) async {
    tester.view.physicalSize = const Size(900, 3000);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: marketCheckoutPage(
        service: service,
        items: [
          DeliveryCartItem(
            product: {'id': 'p', 'merchant_id': 'm', 'name': 'Pizza'},
            modifierIds: const [],
            modifiers: const [],
            note: '',
            quantity: 1,
            unitPrice: 1000,
          ),
        ],
        home: {
          'zone': {'id': 'z', 'country_code': 'CL', 'currency_code': 'CLP'},
          'selected_address': {'id': 'a', 'address': 'Calle 1'},
          'channel': channel,
        },
      ),
    ));
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  void expectMethods(List<String> shown) {
    for (final label in ['Efectivo', 'Transferencia', 'QR Veripagos', 'Mercado Pago']) {
      expect(find.text(label), shown.contains(label) ? findsOneWidget : findsNothing,
          reason: label);
    }
  }

  FilledButton confirm(WidgetTester tester) => tester.widget<FilledButton>(
      find.ancestor(of: find.textContaining('Confirmar'), matching: find.byType(FilledButton)));

  testWidgets('cotización fallida: ningún método, no se confirma y se reintenta',
      (tester) async {
    final service = _Fake(null);
    await open(tester, service);
    expectMethods(const []);
    expect(find.text('No pudimos cargar los métodos de pago'), findsOneWidget);
    expect(confirm(tester).onPressed, isNull);
    service.quote = _quote(cash: false, mp: true);
    await tester.tap(find.text('Reintentar'));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 5));
    expectMethods(const ['Transferencia', 'Mercado Pago']);
    expect(confirm(tester).onPressed, isNotNull);
    expect(find.textContaining('El local ya no acepta'), findsNothing);
  });

  testWidgets('efectivo apagado: exactamente transferencia y Mercado Pago', (tester) async {
    await open(tester, _Fake(_quote(cash: false, mp: true)));
    expectMethods(const ['Transferencia', 'Mercado Pago']);
  });

  testWidgets('Prueba con Veripagos se ve igual que antes', (tester) async {
    await open(tester, _Fake(_quote(), realQr: true), channel: 'preview');
    expectMethods(const ['Efectivo', 'QR Veripagos']);
    expect(find.text('Prueba real · 1 Bs'), findsOneWidget);
  });

  testWidgets('mientras carga no hay métodos ni se puede confirmar', (tester) async {
    final service = _Slow();
    tester.view.physicalSize = const Size(900, 3000);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: marketCheckoutPage(service: service, items: [
        DeliveryCartItem(
          product: {'id': 'p', 'merchant_id': 'm'},
          modifierIds: const [],
          modifiers: const [],
          note: '',
          quantity: 1,
          unitPrice: 1,
        ),
      ], home: const {}),
    ));
    await tester.pump(const Duration(milliseconds: 100));
    expectMethods(const []);
    expect(find.text('No pudimos cargar los métodos de pago'), findsNothing);
    expect(confirm(tester).onPressed, isNull);
    await tester.pumpWidget(const SizedBox());
  });
}

class _Slow extends _Fake {
  _Slow() : super(null);

  @override
  Future<Map<String, dynamic>> marketplaceMerchantDetailV2(String merchantId) =>
      Completer<Map<String, dynamic>>().future;
}
