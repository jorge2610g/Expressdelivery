import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final sql = File(
          'supabase/migrations/20261216150000_marketplace_merchant_product_editor.sql')
      .readAsStringSync();
  final catalogue =
      File('lib/marketplace_merchant_catalogue.dart').readAsStringSync();
  final checkout = File('lib/marketplace_checkout_page.dart').readAsStringSync();
  final service = File('lib/services/express_service.dart').readAsStringSync();

  test('no crea interruptores nuevos: reutiliza el de pagos', () {
    expect(sql, isNot(contains('feature_switch_scoped_keys_v1')));
    expect(sql, isNot(contains('feature_switch_scopes')));
    expect(sql, contains('marketplace_merchant_payments_switch_on'));
    expect(sql, contains('marketplace_portal_role'));
  });

  test('no cambia la firma de marketplace_merchant_upsert_product', () {
    expect(
        sql,
        isNot(contains(
            'function public.marketplace_merchant_upsert_product(')));
    expect(sql, contains('marketplace_merchant_upsert_product_v2('));
  });

  test('columna nueva idempotente y sin tocar tablas por acceso directo', () {
    expect(sql, contains('add column if not exists free_select'));
    expect(sql, isNot(contains('grant select')));
    expect(sql, isNot(contains('grant all on table')));
  });

  test('RPC públicas autenticadas y helpers revocados', () {
    for (final f in [
      'marketplace_product_editor_get',
      'marketplace_product_editor_save',
      'marketplace_product_editor_group_upsert',
      'marketplace_product_editor_group_delete',
      'marketplace_product_editor_option_upsert',
      'marketplace_product_editor_option_delete',
      'marketplace_product_editor_groups_reorder',
      'marketplace_product_editor_set_recommended',
      'marketplace_products_require_options',
    ]) {
      expect(sql, contains('create or replace function public.$f('), reason: f);
      expect(sql, contains('revoke all on function public.$f('), reason: f);
      expect(sql, contains('grant execute on function public.$f('), reason: f);
    }
    for (final f in [
      'marketplace_product_editor_require',
      'marketplace_product_editor_check_product',
      'marketplace_product_editor_group_product',
    ]) {
      expect(sql, contains('from public, anon, authenticated;'), reason: f);
    }
  });

  test('toda función security definer fija search_path', () {
    final defs = RegExp(r'create or replace function[\s\S]*?\$\$;|'
            r'create or replace function[\s\S]*?\$function\$;')
        .allMatches(sql);
    expect(defs.length, greaterThan(8));
    for (final m in defs) {
      final t = m.group(0)!;
      if (t.contains('security definer')) {
        expect(t, contains("set search_path to 'public'"),
            reason: t.split('\n').first);
      }
    }
  });

  test('las escrituras exigen editor y validan producto/grupo del local', () {
    for (final f in [
      'marketplace_product_editor_save',
      'marketplace_product_editor_group_upsert',
      'marketplace_product_editor_group_delete',
      'marketplace_product_editor_option_upsert',
      'marketplace_product_editor_option_delete',
      'marketplace_product_editor_groups_reorder',
      'marketplace_product_editor_set_recommended',
    ]) {
      final start = sql.indexOf('create or replace function public.$f(');
      final end = sql.indexOf(r'end $$;', start);
      final body = sql.substring(start, end);
      expect(body, contains('marketplace_product_editor_require'), reason: f);
    }
    expect(sql, contains('p.merchant_id = p_merchant_id'));
    expect(sql, contains('Producto recomendado inválido'));
  });

  test('lectura con interruptor apagado devuelve feature_enabled=false', () {
    expect(sql, contains("'feature_enabled', false"));
  });

  test('descuento validado: menor al precio, CLP entero, fechas en orden', () {
    expect(sql, contains('p_promo_price >= p_price'));
    expect(sql, contains("v_currency = 'CLP' and mod(p_promo_price, 1)"));
    expect(sql, contains('p_promo_end_at <= p_promo_start_at'));
  });

  test('Flutter: el lápiz solo abre el editor con el interruptor encendido', () {
    expect(catalogue, contains("data['feature_enabled']!=true"));
    expect(catalogue, contains('RestaurantProductEditorPage('));
    expect(service, contains("'feature_enabled': false"));
  });

  test('checkout antiguo bloquea productos con opciones obligatorias', () {
    expect(checkout, contains('marketplaceProductsRequireOptions'));
    expect(checkout, contains('necesita elegir opciones'));
  });
}
