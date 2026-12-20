import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// El local libera el pedido antes del retiro (2026-12-20), con interruptor por
/// alcance `marketplace_pickup_release_enabled`.
void main() {
  final mig = File(
          'supabase/migrations/20261220030000_market_local_libera_pedido.sql')
      .readAsStringSync();

  List<String> keysOf(String sql) {
    final start = sql.indexOf('select array[');
    final end = sql.indexOf(']::text[]', start);
    return RegExp(r"'([a-z0-9_]+)'")
        .allMatches(sql.substring(start, end))
        .map((m) => m.group(1)!)
        .toList();
  }

  test('la clave nueva se suma a la lista anterior, que queda intacta', () {
    final previous = keysOf(File(
            'supabase/migrations/20261219200000_market_pedidos_precio_fijo_uno_a_uno.sql')
        .readAsStringSync());
    final next = keysOf(mig);
    expect(previous, isNotEmpty);
    expect(next.sublist(0, previous.length), previous);
    expect(next.length, previous.length + 1);
    expect(next.last, 'marketplace_pickup_release_enabled');
  });

  test('Prueba encendido; Producción sin regla (apagado)', () {
    expect(
        mig,
        contains("values ('marketplace_pickup_release_enabled','preview',true)"));
    expect(mig, isNot(contains("'production',true")));
  });

  test('guardia en delivery_requests y en marketplace_orders', () {
    expect(mig, contains('before update of status on public.delivery_requests'));
    expect(mig, contains('before update of status on public.marketplace_orders'));
    expect(mig, contains("new.status = 'picked_up'"));
    expect(mig, contains('El local todavía no libera el pedido: debe liberarlo desde su panel antes del retiro.'));
    expect(mig, isNot(contains('create or replace function public.advance_delivery')));
  });

  test('columnas, RPC, search_path y permisos', () {
    for (final c in ['released_at timestamptz', 'released_by uuid', 'release_mode text']) {
      expect(mig, contains(c));
    }
    for (final f in [
      'marketplace_order_release_state_v1(uuid)',
      'marketplace_merchant_release_order_v1(uuid, text)',
      'marketplace_merchant_change_payment_v1(uuid, text)',
    ]) {
      expect(mig, contains('revoke all on function public.$f from public, anon;'));
      expect(mig, contains('grant execute on function public.$f to authenticated;'));
    }
    final defs = RegExp(r'create or replace function public\.\w+').allMatches(mig).length;
    final withPath = 'set search_path = public'.allMatches(mig).length;
    expect(withPath, greaterThanOrEqualTo(defs - 1)); // la lista de claves es SQL puro
    expect(mig, contains("sender_role, message_type, body"));
    expect(mig, contains('El local liberó el pedido: ya pagó el envío al repartidor'));
    expect(mig, contains('El local liberó el pedido: el cliente paga en efectivo'));
    expect(mig, contains("'El local cambió el pago de '"));
  });

  test('cambio de pago: recalcula cobrador, finanzas y entrega; anula la liberación', () {
    expect(mig, contains("collector = case when p_method = 'cash' then 'driver' else 'merchant' end"));
    expect(mig, contains('released_at = null, released_by = null, release_mode = null'));
    expect(mig, contains('marketplace_release_recalc_financials'));
    expect(mig, contains('update public.delivery_requests'));
    expect(mig, contains('delete from public.marketplace_order_driver_checks where order_id = p_order_id'));
    expect(mig, contains('marketplace_settlement_amount_text'));
  });

  test('el repartidor asignado puede escuchar el aviso en vivo', () {
    expect(mig, contains('marketplace_is_order_driver(order_id)'));
  });

  test('la app llama a las tres RPC y muestra los textos', () {
    final svc = File('lib/services/express_service.dart').readAsStringSync();
    for (final r in [
      'marketplace_order_release_state_v1',
      'marketplace_merchant_release_order_v1',
      'marketplace_merchant_change_payment_v1',
    ]) {
      expect(svc, contains("'$r'"));
    }
    final cards = File('lib/marketplace_settlement_cards.dart').readAsStringSync();
    expect(cards, contains('Liberar pedido al repartidor'));
    expect(cards, contains('Ya le pagué el envío'));
    expect(cards, contains('El cliente paga en efectivo'));
    expect(cards, contains('Cambiar a efectivo'));
    expect(cards, contains('Cambiar a transferencia'));
    final page = File('lib/marketplace_merchant_page.dart').readAsStringSync();
    expect(page, contains('MerchantReleaseCard('));
    expect(page, contains('owesDriver && !busy && !releaseOn'));
    expect(page, contains('if (owesDriver && !settlementOn && !releaseOn)'));
    final home = File('lib/video_style_home.dart').readAsStringSync();
    expect(home, contains('Esperando que el local libere el pedido'));
    expect(home, contains("2 when waitingRelease => 'Esperando al local'"));
    expect(home, contains('final pickedUp = await widget.onPickedUp();'));
    expect(home, contains('if (pickedUp && (cash || merchantPays))'));
    expect(home, contains('identityHashCode(this)'));
    expect(home, contains('gen != _loadGen'));
    expect(page, contains('_dialogOpen'));
    expect(page, contains('Úsalo solo si el cliente no transfirió'));
    expect(page, contains("_release['can_release'] == true"));
    expect(cards, contains("method == 'transfer'"));
    expect(cards, contains('!released && !canRelease'));
    expect(home, contains('2 when waitingRelease => null'));
    expect(home, contains("table: 'marketplace_order_live'"));
  });
}
