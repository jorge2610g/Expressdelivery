import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:expressdelivery/market_merchant_open.dart';

void main() {
  group('marketMerchantClosed', () {
    test('el estado en vivo manda sobre open_override', () {
      expect(marketMerchantClosed({'id': 'a'}, {'a': false}), isTrue);
      expect(
        marketMerchantClosed({'id': 'a', 'open_override': false}, {'a': true}),
        isFalse,
      );
    });

    test('sin estado en vivo usa open_override de la lista', () {
      expect(
        marketMerchantClosed({'id': 'a', 'open_override': false}, {}),
        isTrue,
      );
      expect(
        marketMerchantClosed({'id': 'a', 'open_override': true}, {}),
        isFalse,
      );
      expect(marketMerchantClosed({'id': 'a'}, {}), isFalse);
      expect(marketMerchantClosed({'id': 'a'}, {'b': false}), isFalse);
    });

    test('por id y orden de cerrados al final', () {
      expect(marketMerchantIdClosed('a', {'a': false}), isTrue);
      expect(marketMerchantIdClosed(null, {'a': false}), isFalse);
      // Respaldo: open_override del detalle solo si el vivo no tiene el id.
      expect(marketMerchantIdClosed('a', {}, openOverride: false), isTrue);
      expect(marketMerchantIdClosed('a', {}, openOverride: true), isFalse);
      expect(marketMerchantIdClosed('a', {}), isFalse);
      expect(
        marketMerchantIdClosed('a', {'a': true}, openOverride: false),
        isFalse,
      );
      final sorted = marketClosedLast(
        [
          {'id': 'a'},
          {'id': 'b'},
          {'id': 'c'},
        ],
        {'a': false},
      );
      expect(sorted.map((m) => m['id']), ['b', 'c', 'a']);
    });
  });

  group('contrato', () {
    final mig = File(
      'supabase/migrations/20261220020000_market_local_cerrado.sql',
    ).readAsStringSync();
    final page = File('lib/express_delivery_v2_page.dart').readAsStringSync();

    test('la migración rechaza local cerrado y expone el estado en vivo', () {
      expect(mig, contains('v_merchant.open_override is false'));
      expect(mig, contains('El local está cerrado por el momento'));
      expect(mig, contains('pg_get_functiondef'));
      expect(mig, contains('marketplace_category_feed_v2'));
      expect(
        mig,
        contains('create table if not exists public.marketplace_merchant_live'),
      );
      expect(mig, contains('enable row level security'));
      expect(mig, contains('create policy marketplace_merchant_live_read'));
      expect(
        mig,
        contains(
          'alter publication supabase_realtime add table public.marketplace_merchant_live',
        ),
      );
      expect(mig, contains('set search_path = public'));
      expect(mig, contains('for select to authenticated\n'));
      expect(mig, isNot(contains('to authenticated, anon')));
      expect(mig, contains("raise warning 'marketplace_merchant_live: %', sqlerrm;"));
      expect(mig, isNot(contains('exception when others then\n    null')));
    });

    test(
      'la página usa el estado en vivo en menú, producto, carrito y pago',
      () {
        expect(page, contains('MarketMerchantLive.start(supabase)'));
        expect(page, contains('MarketMerchantLive.stop()'));
        expect(page, contains('MarketClosedDim'));
        expect(page, contains('const MarketClosedNotice()'));
        expect(page, contains('kMarketClosedButton'));
      expect(page, contains('late final String _merchantId'));
      expect(page, contains('openOverride: merchantDetail'));
        expect(page, contains('marketClosedLast'));
        // Cerrado, enviando o sin métodos de pago: el botón queda apagado.
        expect(
          page,
          contains(
            RegExp(
              r'placing \|\|\s*closed \|\|\s*missing != null \|\|\s*paymentMethod\.isEmpty\s*\? null\s*: _placeOrder',
            ),
          ),
        );
        expect(
          page,
          contains(RegExp(r'closed \|\| missing != null \? null : _checkout')),
        );
      },
    );
  });

  test('el canal recarga al (re)conectar y no pisa eventos nuevos', () {
    final src = File('lib/market_merchant_open.dart').readAsStringSync();
    expect(src, contains('RealtimeSubscribeStatus.subscribed'));
    expect(src, contains('generation != _generation'));
    expect(src, contains('_eventIds'));
  });
}
