import 'dart:io';

import 'package:expressdelivery/marketplace_checkout_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final sql = File(
          'supabase/migrations/20261216120000_marketplace_merchant_payment_settings.sql')
      .readAsStringSync();

  test('clave nueva en scoped keys y preview=true', () {
    expect(sql, contains("'marketplace_merchant_payments_enabled'\n  ]::text[]"));
    expect(
        sql,
        contains(
            "values ('marketplace_merchant_payments_enabled','preview',true)"));
    expect(sql, isNot(contains("'production',true")));
  });

  test('tablas con RLS y revoke, sin acceso directo', () {
    for (final t in [
      'marketplace_merchant_payment_settings',
      'marketplace_merchant_bank_accounts',
      'marketplace_merchant_quick_replies',
    ]) {
      expect(sql, contains('alter table public.$t enable row level security;'));
      expect(sql, contains('revoke all on table public.$t from anon, authenticated;'));
    }
  });

  test('efectivo por local apagado por defecto y transferencia encendida', () {
    expect(sql, contains('cash_enabled boolean not null default false'));
    expect(sql, contains('transfer_enabled boolean not null default true'));
  });

  test('toda función security definer fija search_path', () {
    final defs = RegExp(r'create or replace function[\s\S]*?\$\$;|create or replace function[\s\S]*?\$function\$;')
        .allMatches(sql);
    for (final m in defs) {
      final t = m.group(0)!;
      if (t.contains('security definer')) {
        expect(t, contains("set search_path to 'public'"), reason: t.split('\n').first);
      }
    }
  });

  test('el parche de cotización solo cambia flags dentro del interruptor', () {
    final patch = sql.substring(sql.indexOf(r'do $patch$'));
    expect(patch, contains("pg_get_functiondef('public.marketplace_compute_quote'::regproc)"));
    // Cada flag nuevo respeta la zona Y solo restringe si el interruptor está encendido.
    expect(patch, contains('v_cfg.cash_enabled and (not public.marketplace_merchant_payments_switch_on(p_merchant_id,p_customer_id,p_channel)'));
    expect(patch, contains('v_cfg.transfer_enabled and (not public.marketplace_merchant_payments_switch_on(p_merchant_id,p_customer_id,p_channel)'));
    expect(patch, contains('s.cash_enabled from public.marketplace_merchant_payment_settings s where s.merchant_id=p_merchant_id),false)'));
    expect(patch, contains('s.transfer_enabled from public.marketplace_merchant_payment_settings s where s.merchant_id=p_merchant_id),true)'));
    // No se toca online ni se redefinen quotes/creates.
    expect(patch, isNot(contains('online_enabled')));
    expect(sql, isNot(contains('function public.marketplace_quote_order')));
    expect(sql, isNot(contains('function public.marketplace_create_order')));
  });

  test('editar exige owner/manager y el interruptor', () {
    expect(sql, contains("v_role not in ('owner', 'manager')"));
    expect(sql, contains("marketplace_merchant_payments_switch_on(p_merchant_id, auth.uid(), p_channel)"));
  });

  testWidgets('tarjeta bank_details copia el N.º de cuenta', (tester) async {
    const body = 'Banco: BancoEstado\nTipo: Vista\nN.º de cuenta: 12345678\nTitular: X';
    await tester.pumpWidget(const MaterialApp(
        home: Scaffold(body: MarketplaceBankDetailsCard(body: body))));
    expect(find.text('Copiar'), findsOneWidget);
    expect(find.text('Copiar N.º de cuenta'), findsOneWidget);
    expect(const MarketplaceBankDetailsCard(body: body).accountNumber, '12345678');
    expect(const MarketplaceBankDetailsCard(body: 'hola').accountNumber, isNull);
  });
}
