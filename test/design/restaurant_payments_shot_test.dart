import 'dart:io';

import 'package:expressdelivery/design/express_tokens.dart';
import 'package:expressdelivery/restaurant_payments_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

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

/// Captura de la sección «Pagos»; solo con EXPRESS_GOLDEN=1.
final bool _skipShots = Platform.environment['EXPRESS_GOLDEN'] != '1';

void main() {
  if (_skipShots) return;
  setUpAll(() async {
    await _fonts();
    ExpressType.family = 'Roboto';
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(url: 'http://127.0.0.1:1', anonKey: 'x');
  });

  Map<String, dynamic> data({String role = 'owner', bool zoneCash = true}) => {
        'feature_enabled': true,
        'role': role,
        'settings': {'cash_enabled': false, 'transfer_enabled': true},
        'zone': {'cash_enabled': zoneCash, 'transfer_enabled': true},
        'bank_accounts': [
          {
            'id': 'a1',
            'label': 'BancoEstado',
            'bank_name': 'BancoEstado',
            'account_type': 'Cuenta vista',
            'account_number': '12345678',
            'holder_name': 'Go Pollos SpA',
            'active': true
          },
          {
            'id': 'a2',
            'label': 'Banco Unión',
            'account_type': 'Caja de ahorro',
            'account_number': '1000123456',
            'holder_name': 'Rhosse Pérez',
            'active': false
          },
        ],
        'quick_replies': [
          {'id': 'q1', 'body': 'Recibimos tu comprobante, lo revisamos en un momento.'},
          {'id': 'q2', 'body': 'Tu pedido ya está en preparación.'},
        ],
      };

  const mpOff = <String, dynamic>{'available': true, 'connected': false};
  const mpOn = <String, dynamic>{
    'available': true,
    'connected': true,
    'last4': '1234',
    'nickname': 'GOPOLLOS',
    'site_id': 'MLC'
  };
  final cases = <(String, Size, Map<String, dynamic>, Map<String, dynamic>?)>[
    ('escritorio', const Size(1100, 1100), data(), null),
    ('movil_solo_lectura', const Size(390, 1500),
        data(role: 'staff', zoneCash: false), null),
    ('mp_desconectado', const Size(1100, 1200), data(), mpOff),
    ('mp_conectado', const Size(1100, 1200), data(), mpOn),
  ];
  for (final (name, size, d, mp) in cases) {
    testWidgets('portal restaurantes · pagos · $name', (tester) async {
      tester.view.physicalSize = size * 2;
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ExpressTheme.light(),
        home: Scaffold(
            backgroundColor: ExpressColors.ground,
            body: RestaurantPaymentsPage(
                merchantId: 'm1', debugData: d, debugMpStatus: mp)),
      ));
      await tester.pump(const Duration(milliseconds: 300));
      await expectLater(find.byType(MaterialApp),
          matchesGoldenFile('goldens/restaurante_pagos_$name.png'));
    });
  }
}
