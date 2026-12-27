import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String _read(String path) => File(path).readAsStringSync();

void main() {
  final sql = _read(
      'supabase/migrations/20270102000000_devolucion_automatica_mercado_pago.sql');

  test('interruptor por alcance: solo nace encendido en Prueba', () {
    expect(sql, contains("'marketplace_auto_refund_enabled'"));
    expect(sql,
        contains("select 'marketplace_auto_refund_enabled', 'preview', null, null, true"));
    expect(sql, isNot(contains("'production'")));
    expect(sql, contains("feature_switch_enabled_v1('marketplace_auto_refund_enabled'"));
  });

  test('cancelar: firma nueva, sin la anterior, y la devolución antes del estado', () {
    expect(sql,
        contains('drop function if exists public.marketplace_merchant_cancel_order_v1(uuid, text);'));
    expect(sql, contains('p_order_id uuid, p_reason text, p_refund text default null'));
    final cancel = sql.substring(
        sql.indexOf('function public.marketplace_merchant_cancel_order_v1'),
        sql.indexOf('function public.marketplace_refund_cancel_text_v1'));
    expect(cancel.indexOf('insert into public.marketplace_order_refunds'),
        lessThan(cancel.indexOf("set status = 'cancelled'")));
    expect(cancel, contains('on conflict (order_id) do nothing'));
  });

  test('las funciones del envío son solo del servidor', () {
    for (final f in [
      'service_order_refund_claim_v1(uuid)',
      'service_order_refund_result_v1(uuid, text, text, text)',
    ]) {
      expect(sql, contains('revoke all on function public.$f from public, anon, authenticated;'));
      expect(sql, contains('grant execute on function public.$f to service_role;'));
    }
    for (final f in ['marketplace_refund_send_v1(uuid)', 'marketplace_refund_tick_v1()']) {
      expect(sql, contains('revoke all on function public.$f from public, anon, authenticated;'));
    }
    expect(sql, contains("cron.schedule('marketplace-refund-tick', '* * * * *'"));
  });

  test('las funciones Edge comparten la lógica y el aviso no marca pagado lo devuelto', () {
    final worker = _read('supabase/functions/marketplace-refund-worker/index.ts');
    final admin = _read('supabase/functions/admin-order-refund/index.ts');
    final webhook = _read('supabase/functions/merchant-mercadopago-webhook/index.ts');
    for (final edge in [worker, admin]) {
      expect(edge, contains('runRefund'));
      expect(edge, contains('service_order_refund_result_v1'));
    }
    expect(worker, contains('x-express-push-secret'));
    expect(worker, contains('timingSafeEqual'));
    expect(webhook, contains("order.payment_status === 'refunded') return ok();"));
    expect(webhook.indexOf("p_result: 'confirmed'"),
        lessThan(webhook.indexOf('marketplace_order_mark_paid')));
  });
}
