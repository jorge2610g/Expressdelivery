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
    });

    test(
      'la página usa el estado en vivo en menú, producto, carrito y pago',
      () {
        expect(page, contains('MarketMerchantLive.start(supabase)'));
        expect(page, contains('MarketMerchantLive.stop()'));
        expect(page, contains('MarketClosedDim'));
        expect(page, contains('const MarketClosedNotice()'));
        expect(page, contains('kMarketClosedButton'));
        expect(page, contains('marketClosedLast'));
        expect(page, contains('placing || closed ? null : _placeOrder'));
        expect(page, contains('closed ? null : _checkout'));
      },
    );
  });
}
