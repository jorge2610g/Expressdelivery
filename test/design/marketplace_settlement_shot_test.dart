import 'dart:io';

import 'package:expressdelivery/design/express_tokens.dart';
import 'package:expressdelivery/marketplace_settlement_cards.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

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

/// Capturas de la cuenta con el local; solo con EXPRESS_GOLDEN=1.
final bool _skipShots = Platform.environment['EXPRESS_GOLDEN'] != '1';

void main() {
  if (_skipShots) return;
  setUpAll(() async {
    await _fonts();
    ExpressType.family = 'Roboto';
  });
  Map<String, dynamic> view(String collector) => {
        'applies': true,
        'collector': collector,
        'currency': 'CLP',
        'total': 13000,
        'take': 2500,
        'merchant_receives_from_driver': collector == 'driver' ? 10500 : 0,
        'merchant_pays_driver': collector == 'merchant' ? 2500 : 0,
        'commission_percent': 10,
        'commission_amount': 1000,
        'service_fee': 500,
        'checks': <String, dynamic>{},
      };
  Future<void> shot(WidgetTester t, Widget child, String file) async {
    t.view.physicalSize = const Size(390, 300) * 2;
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ExpressTheme.light(),
      home: Scaffold(
        backgroundColor: ExpressColors.ground,
        body: Align(
          alignment: Alignment.topCenter,
          child: Padding(padding: const EdgeInsets.all(16), child: child),
        ),
      ),
    ));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/$file'));
  }

  testWidgets('portal · efectivo', (t) async {
    await shot(t, MerchantSettlementCard(view: view('driver'), changeTo: 'transfer', onChangePayment: (_) {}),
        'restaurante_cuenta_efectivo.png');
  });
  testWidgets('portal · cobra el local', (t) async {
    await shot(t, MerchantSettlementCard(view: {
          ...view('merchant'),
          'checks': {'merchant_paid_me': {'ok': true}}
        }),
        'restaurante_cuenta_cobra_local.png');
  });
  testWidgets('repartidor · efectivo al retirar', (t) async {
    await shot(
        t,
        DriverSettlementCard(
            orderId: 'x', deliveryStatus: 'accepted', debugView: view('driver')),
        'repartidor_cuenta_efectivo_retiro.png');
  });
  testWidgets('repartidor · efectivo al entregar', (t) async {
    await shot(
        t,
        DriverSettlementCard(
            orderId: 'x',
            deliveryStatus: 'in_transit',
            debugView: {
              ...view('driver'),
              'checks': {'paid_merchant': {'ok': true}}
            }),
        'repartidor_cuenta_efectivo_entrega.png');
  });
  testWidgets('repartidor · cobra el local', (t) async {
    await shot(
        t,
        DriverSettlementCard(
            orderId: 'x', deliveryStatus: 'accepted', debugView: view('merchant')),
        'repartidor_cuenta_cobra_local.png');
  });
}
