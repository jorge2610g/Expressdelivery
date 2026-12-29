import 'dart:io';

import 'package:expressdelivery/restaurant_payments_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _data({String role = 'owner'}) => {
      'feature_enabled': true,
      'role': role,
      'settings': {'cash_enabled': false, 'transfer_enabled': true},
      'zone': {'cash_enabled': true, 'transfer_enabled': true},
      'bank_accounts': <Map<String, dynamic>>[],
      'quick_replies': <Map<String, dynamic>>[],
    };

Future<void> _pump(WidgetTester tester, Map<String, dynamic> data,
    Map<String, dynamic>? mp) async {
  tester.view.physicalSize = const Size(1100, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(MaterialApp(
      home: Scaffold(
          body: RestaurantPaymentsPage(
              merchantId: 'm1', debugData: data, debugMpStatus: mp))));
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  final sql = File(
          'supabase/migrations/20261216130000_marketplace_merchant_mercadopago.sql')
      .readAsStringSync();
  final payments =
      File('supabase/functions/marketplace-payments/index.ts').readAsStringSync();
  final connect =
      File('supabase/functions/merchant-mercadopago/index.ts').readAsStringSync();
  final webhook = File('supabase/functions/merchant-mercadopago-webhook/index.ts')
      .readAsStringSync();

  group('migración', () {
    test('no crea interruptores nuevos y reutiliza el existente', () {
      expect(sql, isNot(contains('feature_switch_scoped_keys_v1')));
      expect(sql, isNot(contains('feature_switch_scopes')));
      expect(sql, contains('marketplace_merchant_payments_switch_on'));
    });

    test('tabla con RLS, sin acceso público y token en Vault', () {
      expect(sql,
          contains('alter table public.marketplace_merchant_mp_credentials enable row level security;'));
      expect(sql,
          contains('revoke all on table public.marketplace_merchant_mp_credentials from public, anon, authenticated;'));
      expect(sql, contains('vault.create_secret'));
      expect(sql, contains('vault.update_secret'));
      expect(RegExp(r'\n\s+access_token\s+text').hasMatch(sql), isFalse);
    });

    test('funciones service_* solo para service_role', () {
      for (final f in ['save', 'get', 'delete']) {
        expect(sql, contains('grant execute on function public.service_marketplace_merchant_mp_$f('));
        expect(sql, contains('to service_role;'));
      }
      expect(sql, isNot(contains('merchant_mp_get(uuid) to authenticated')));
    });

    test('toda función security definer fija search_path', () {
      final defs = RegExp(r'create or replace function[\s\S]*?\$\$;|create or replace function[\s\S]*?\$function\$;')
          .allMatches(sql);
      expect(defs, isNotEmpty);
      for (final m in defs) {
        final t = m.group(0)!;
        if (t.contains('security definer')) {
          expect(t, contains('set search_path to'), reason: t.split('\n').first);
        }
      }
    });

    test('el estado para el portal no devuelve el token', () {
      final fn = sql.substring(sql.indexOf('function public.marketplace_merchant_mp_status'),
          sql.indexOf('function public.marketplace_merchant_mp_authorize'));
      expect(fn, isNot(contains('vault')));
      expect(fn, isNot(contains('access_token')));
      expect(fn, contains("'last4'"));
      expect(fn, contains("'nickname'"));
    });

    test('collector merchant solo si conectado; sin conectar no se rechaza', () {
      final t = sql.substring(sql.indexOf('function public.marketplace_prepare_merchant_mp_order'),
          sql.indexOf('create trigger marketplace_orders_prepare_merchant_mp'));
      expect(t, contains("new.payment_method = 'mercado_pago'"));
      expect(t, contains('marketplace_merchant_payments_switch_on'));
      expect(t, contains("new.collector := 'merchant'"));
      expect(t, isNot(contains('raise exception')));
    });

    test('financieros siguen la regla del cobrador local', () {
      expect(sql, contains('new.merchant_owes_driver := new.driver_payout + new.driver_tip'));
      expect(sql, contains('new.merchant_owes_express := greatest(new.express_margin, 0)'));
      expect(sql, contains('new.express_owes_driver := 0'));
    });

    test('parche de cotización: clave nueva, online_enabled intacto, idempotente', () {
      final patch = sql.substring(sql.indexOf(r'do $patch$'));
      expect(patch, contains("pg_get_functiondef('public.marketplace_compute_quote'::regproc)"));
      expect(patch, contains("position('marketplace_merchant_mp_connected' in d) > 0"));
      expect(patch, contains("'''online_enabled'',v_cfg.online_enabled,'"));
      expect(patch, contains("''mercado_pago_enabled'',(v_cfg.online_enabled and public.marketplace_merchant_payments_switch_on(p_merchant_id,p_customer_id,p_channel) and public.marketplace_merchant_mp_connected(p_merchant_id)),"));
      expect(patch, contains('raise exception'));
    });
  });

  group('edge functions', () {
    test('connect: valida con /users/me y exige rol, interruptor y CLP', () {
      expect(connect, contains('https://api.mercadopago.com/users/me'));
      expect(connect, contains('marketplace_merchant_mp_authorize'));
      expect(connect, contains("currency !== 'CLP'"));
      expect(connect, contains('validateAccount'));
      expect(connect, isNot(contains('console.log')));
    });

    test('webhook vuelve a consultar el pago con el token del local', () {
      expect(webhook, contains('service_marketplace_merchant_mp_get'));
      expect(webhook, contains('https://api.mercadopago.com/v1/payments/'));
      expect(webhook, contains("order.collector !== 'merchant'"));
      expect(webhook, contains('validatePayment'));
      expect(webhook, contains('marketplace_order_mark_paid'));
    });

    test('marketplace-payments usa el token del local con collector merchant', () {
      expect(payments, contains("order.collector !== 'merchant'"));
      expect(payments, contains('service_marketplace_merchant_mp_get'));
      expect(payments, contains('merchant-mercadopago-webhook?order_id='));
      expect(payments, contains('merchantPays ? String(cfg.mp_user_id) : null'));
    });
  });

  group('checkout', () {
    test('la opción solo aparece con mercado_pago_enabled', () {
      final v2 = File('lib/express_delivery_v2_page.dart').readAsStringSync();
      final v1 = File('lib/marketplace_checkout_page.dart').readAsStringSync();
      expect(v2, contains('marketPaymentMethodsOf(quote)'));
      expect(File('lib/market_payment_methods.dart').readAsStringSync(),
          contains("quote?['mercado_pago_enabled'] == true) 'mercado_pago'"));
      expect(v1, contains("q['mercado_pago_enabled'] == true"));
      expect(v2, contains('marketplaceCreateOnlinePayment'));
      expect(v1, contains('marketplaceCreateOnlinePayment'));
    });
  });

  group('portal', () {
    testWidgets('desconectado: campo de clave y botón conectar', (tester) async {
      await _pump(tester, _data(), {'available': true, 'connected': false});
      expect(find.text('Conectar con Mercado Pago'), findsOneWidget);
      expect(find.byType(TextField), findsOneWidget);
      expect(tester.widget<TextField>(find.byType(TextField)).obscureText, isTrue);
    });

    testWidgets('con la aplicación lista: botón de autorizar, sin pedir clave', (tester) async {
      await _pump(tester, _data(),
          {'available': true, 'connected': false, 'oauth_available': true});
      expect(find.text('Conectar con Mercado Pago'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
    });

    testWidgets('autorizado: cuenta conectada, sin clave', (tester) async {
      await _pump(tester, _data(), {
        'available': true,
        'connected': true,
        'oauth_available': true,
        'connection_type': 'oauth',
        'nickname': 'GOPOLLOS',
      });
      expect(find.textContaining('Express aparta su parte en cada cobro'), findsOneWidget);
      expect(find.text('Cambiar clave'), findsNothing);
      expect(find.text('Desconectar'), findsOneWidget);
    });

    testWidgets('conectado: muestra últimos 4 y apodo, nunca token', (tester) async {
      await _pump(tester, _data(), {
        'available': true,
        'connected': true,
        'last4': '1234',
        'nickname': 'GOPOLLOS',
      });
      expect(find.text('Cuenta conectada · ****1234 · GOPOLLOS'), findsOneWidget);
      expect(find.text('Cambiar clave'), findsOneWidget);
      expect(find.text('Desconectar'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
    });

    testWidgets('personal: solo lectura', (tester) async {
      await _pump(tester, _data(role: 'staff'), {
        'available': true,
        'connected': true,
        'last4': '1234',
        'nickname': 'GOPOLLOS',
      });
      expect(find.text('Cuenta conectada · ****1234 · GOPOLLOS'), findsOneWidget);
      expect(find.text('Cambiar clave'), findsNothing);
      expect(find.text('Desconectar'), findsNothing);
      expect(find.byType(TextField), findsNothing);
    });

    testWidgets('zona sin Mercado Pago (BOB): tarjeta oculta', (tester) async {
      await _pump(tester, _data(), {'available': false, 'connected': false});
      expect(find.text('Mercado Pago'), findsNothing);
    });
  });
}
