import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('conductor: pago completo con billetera dice no cobrar al pasajero', () {
    final home = File('lib/video_style_home.dart').readAsStringSync();
    expect(home, contains("final fullWallet = !isParcel && payment == 'wallet' && !freeByCoupon;"));
    expect(home, contains("'Pagó con su billetera Express: "));
    expect(home, contains('driver-wallet-full-line'));
  });
  walletBalanceCheckContract();
  driverFreeCouponContract();
  mixedWalletContract();
  giftCouponClaimContract();
  test('Delivery customer profile has coupons and no merchant portal', () {
    final source = File('lib/express_delivery_v2_page.dart').readAsStringSync();
    final profile = source.substring(
      source.indexOf('class _DeliveryProfileTab'),
      source.indexOf('Future<void> _editBilling', source.indexOf('class _DeliveryProfileTab')),
    );
    expect(profile, contains("'Mis cupones'"));
    expect(profile, contains('DeliveryCustomerCouponsPage(service: service)'));
    expect(profile, contains("'Express Plus'"));
    expect(profile, isNot(contains("title: Text('Panel del comercio')")));
  });

  test('coupon wallet saves server-side, respects account channel, and checks redemptions', () {
    final sql = File('supabase/migrations/20261014051500_delivery_saved_coupons.sql')
        .readAsStringSync();
    final page = File('lib/delivery_customer_coupons_page.dart').readAsStringSync();
    final api = File('lib/services/express_service.dart').readAsStringSync();
    expect(sql, contains('auth.uid()'));
    expect(sql, contains('admin_user_runtime_environment(v_uid)'));
    expect(sql, contains("v_channel not in ('preview','production')"));
    expect(sql, contains('marketplace_coupon_redemptions'));
    expect(sql, contains('create policy delivery_saved_coupons_select_own'));
    expect(sql, contains('on conflict (user_id,coupon_id,channel) do nothing'));
    expect(page, contains('Agregar nuevo cupón'));
    expect(page, contains('Copiar código'));
    expect(page, contains('¿Cómo uso un cupón?'));
    expect(api, contains("supabase.rpc('delivery_save_coupon'"));
    expect(api, contains("supabase.rpc('delivery_my_coupons'"));
  });

  test('Plus has reference-inspired benefits and real checkout, no mock cards', () {
    final plus = File('lib/marketplace_checkout_page.dart').readAsStringSync();
    expect(plus, contains('Más beneficios en cada pedido'));
    expect(plus, contains('Tus beneficios Plus'));
    expect(plus, contains('Elige tu plan'));
    expect(plus, contains('Total del plan'));
    expect(plus, contains('marketplaceCreatePlusPayment('));
    expect(plus, contains('marketplaceVerifyPlusPayment('));
    expect(plus, contains("selected['monthly_price']"));
    expect(plus, contains("selected['free_delivery'] == true"));
    expect(plus, isNot(contains("Text('VISA")));
    expect(plus, isNot(contains("Text('MASTERCARD")));
  });

  test('Plus y la entrega prioritaria apagados no se muestran', () {
    final page = File('lib/express_delivery_v2_page.dart').readAsStringSync();
    final cover = File('lib/market_cover.dart').readAsStringSync();
    expect(
      page.indexOf("if (quote?['priority_enabled'] == true) ...["),
      allOf(greaterThan(0), lessThan(page.indexOf("'Entrega prioritaria'"))),
    );
    expect(page, isNot(contains("quote?['priority_enabled'] == false")));
    expect(
      cover,
      contains("if (_plus || merchants.any((m) => m['plus_enabled'] == true))"),
    );
  });

  test('Delivery labels use Restaurantes, not Mercado', () {
    final page = File('lib/express_delivery_v2_page.dart').readAsStringSync();
    final marketLegacy =
        File('lib/express_marketplace_page.dart').readAsStringSync();
    expect(page, contains("label: 'Restaurantes'"));
    expect(page, isNot(contains("label: 'Mercados'")));
    expect(marketLegacy, isNot(contains("'Express Market'")));
  });
}

void driverFreeCouponContract() {
  test('el conductor no cobra un viaje cubierto por cupón', () {
    final src = File('lib/video_style_home.dart').readAsStringSync();
    expect(src, contains("trip['passenger_due_amount']"));
    expect(src, contains('No cobrar al pasajero'));
    expect(src, contains('No recibas dinero del pasajero.'));
  });
}

void mixedWalletContract() {
  test('pago mixto: la app envía la billetera y el conductor ve lo que cobra', () {
    final src = File('lib/video_style_home.dart').readAsStringSync();
    final svc = File('lib/services/express_service.dart').readAsStringSync();
    expect(svc, contains("'wallet_apply_requested': true"));
    expect(svc, contains('passenger_mixed_wallet_status_v1'));
    expect(src, contains("trip['wallet_paid_amount']"));
    expect(src, contains('Cobra solo'));
    expect(File('lib/passenger_route_card.dart').readAsStringSync(),
        contains('Usar mi billetera'));
  });
}

void giftCouponClaimContract() {
  test('el cupón de regalo se carga en la cuenta antes de validarse', () {
    final svc = File('lib/benefits_service.dart').readAsStringSync();
    final src = File('lib/video_style_home.dart').readAsStringSync();
    expect(svc, contains("'claim_gift_coupon_v1'"));
    expect(src, contains('claimGiftCoupon(result)'));
    expect(src, contains('Cupón de regalo guardado en tu cuenta.'));
    expect(src.indexOf('claimGiftCoupon(result)'),
        lessThan(src.indexOf('await _validateBenefitCoupon(result, announce: true);')));
  });

  test('el conductor ve el aviso de viaje gratis antes de aceptar', () {
    final src = File('lib/video_style_home.dart').readAsStringSync();
    // La regla del cupón gratis vive ahora en una función pura compartida con la tarjeta nativa.
    final rules = File('lib/driver_floating_offer_data.dart').readAsStringSync();
    expect(rules, contains('final couponFree = ride[\'pricing_mode\'] == \'fixed\''));
    expect(src, contains('final couponFree = counterRules.couponFree;'));
    expect(rules, contains("'Express te paga'"));
    expect(src, contains('free-coupon-offer-line'));
    expect(src, contains('Viaje gratis con cupón: no cobres. '));
    expect(src, contains('fixed: fixedCoupon || couponFree || sequentialFixed || marketplaceOrder,'));
  });

  test('la ventana de cupones muestra el puesto, los demás y deja quitar o cambiar', () {
    final src = File('lib/video_style_home.dart').readAsStringSync();
    expect(src, contains('class _CouponSheet extends StatefulWidget'));
    expect(src, contains('showModalBottomSheet<String>('));
    expect(src, contains("'Puesto en este viaje'"));
    expect(src, contains("'Otros cupones tuyos'"));
    expect(src, contains("actionLabel: 'Quitar'"));
    expect(src, contains("return 'REGALO';"));
    final sql = File('supabase/migrations/20261211010000_available_coupons_source.sql')
        .readAsStringSync();
    expect(sql, contains("'source', r.source"));
    expect(sql, contains("'expires_at', r.expires_at"));
  });
}

void walletBalanceCheckContract() {
  test('billetera: el servidor revisa el saldo y la app lo muestra', () {
    final home = File('lib/video_style_home.dart').readAsStringSync();
    final service = File('lib/services/express_service.dart').readAsStringSync();
    final sql = File('supabase/migrations/20261211020000_wallet_balance_check.sql')
        .readAsStringSync();
    expect(service, contains("'passenger_wallet_balance_v1'"));
    expect(home, contains("passengerWalletBalance(walletFare, zoneId: zoneId)"));
    expect(home, contains("wallet-balance-line"));
    expect(home, contains("!walletEnough &&"));
    expect(sql, contains("'wallet_balance_check_enabled'"));
    expect(sql, contains('zzzzzzz_wallet_balance_guard'));
    expect(sql, contains("'preview', true"));
  });

  test('billetera: solo con precio fijo, en la app y en el servidor', () {
    final home = File('lib/video_style_home.dart').readAsStringSync();
    final sql = File('supabase/migrations/20261223020000_billetera_solo_precio_fijo.sql')
        .readAsStringSync();
    expect(home, contains('useWalletMixed &&\n              _fixedChosen &&'));
    expect(home, contains("'Solo con precio fijo'"));
    expect(sql, contains("new.pricing_mode is distinct from 'fixed'"));
    expect(sql, contains('mixed_wallet_guard'));
    expect(sql, contains('wallet_balance_guard'));
  });

  test('conductor: ve la billetera y el cobro antes de aceptar y durante el viaje', () {
    final home = File('lib/video_style_home.dart').readAsStringSync();
    final sql = File('supabase/migrations/20261211070000_driver_feed_wallet_apply_amount.sql')
        .readAsStringSync();
    expect(home, contains('String? _driverWalletNote'));
    expect(home, contains("driver-wallet-offer-line"));
    expect(home, contains("driver-wallet-full-line"));
    expect(home, contains('Billetera · no cobrar'));
    expect(home, contains("'Mixto · cobras "));
    expect(home, contains('driverMoneyNote('));
    expect(sql, contains("'wallet_apply_amount'"));
  });

  test('cupón de regalo: se acepta sin guiones y en minúsculas', () {
    final sql = File('supabase/migrations/20261211080000_gift_coupon_code_without_dashes.sql')
        .readAsStringSync();
    expect(sql, contains("regexp_replace(v_code, '[^A-Z0-9]', '', 'g')"));
    expect(sql, contains('v_candidate'));
    expect(sql, contains("'not_gift'"));
  });

  test('billetera con precio fijo y pago mixto si el saldo no alcanza', () {
    final home = File('lib/video_style_home.dart').readAsStringSync();
    final sql = File('supabase/migrations/20261211060000_wallet_fixed_price.sql')
        .readAsStringSync();
    expect(home, contains("payment == 'wallet' && walletFixedPrice"));
    expect(home, contains('_refreshWalletFixedPrice'));
    expect(home, contains("walletStatus['mixed'] == true"));
    expect(sql, contains("'wallet_fixed_price_enabled'"));
    expect(sql, contains('zy_wallet_fixed_price'));
    expect(sql, contains("new.pricing_mode := 'fixed'"));
    expect(sql, contains('new.wallet_apply_requested := true'));
    expect(sql, contains("'preview', true"));
  });
  test('conductor: solicitud programada con etiqueta, hora y contador a la salida', () {
    final home = File('lib/video_style_home.dart').readAsStringSync();
    expect(home, contains('_driverScheduledAt(ride)'));
    expect(home, contains('Viaje programado: sale a las \$scheduleLabel.'));
    expect(home, contains('driver-scheduled-offer-line'));
    expect(home, contains('driver-scheduled-trip-line'));
    expect(home, contains('scheduleLabel'));
  });

  test('viaje programado con precio fijo: el conductor acepta y queda asignado', () {
    final home = File('lib/video_style_home.dart').readAsStringSync();
    final service = File('lib/services/express_service.dart').readAsStringSync();
    final sql = File('supabase/migrations/20261211090000_scheduled_fixed_price.sql')
        .readAsStringSync();
    expect(home, contains('_refreshScheduledFixedPrice'));
    expect(home, contains('scheduledFor != null && scheduledFixedPrice'));
    expect(service, contains("'scheduled_fixed_price_enabled_v1'"));
    expect(sql, contains("'scheduled_fixed_price_enabled'"));
    expect(sql, contains('zy_scheduled_fixed_price'));
    expect(sql, contains('scheduled_published_at is null then'));
    expect(sql, contains('r.scheduled_published_at is not null'));
    expect(sql, contains('fixed_dispatch_advance_v1(v_id)'));
    expect(sql, contains("'preview', true"));
  });

  test('viaje programado = reserva: aviso al pasajero y espera del conductor', () {
    final home = File('lib/video_style_home.dart').readAsStringSync();
    final service = File('lib/services/express_service.dart').readAsStringSync();
    final sql = File('supabase/migrations/20261211100000_scheduled_reservation.sql')
        .readAsStringSync();
    expect(home, contains('passenger-scheduled-reserved'));
    expect(home, contains('aceptó tu viaje programado'));
    expect(home, contains('driver-scheduled-reservation'));
    expect(home, contains('Liberar viaje'));
    expect(home, contains('Aún no puedes iniciar el viaje'));
    expect(service, contains('driver_release_scheduled_ride_v1'));
    expect(service, contains('driver_scheduled_reservation_v1'));
    expect(sql, contains("interval '3 minutes'"));
    expect(sql, contains('scheduled_fixed_price_enabled'));
    expect(sql, contains('activate_scheduled_reservations_v1'));
  });

  test('viaje programado cotiza con la tarifa de la hora del viaje', () {
    final home = File('lib/video_style_home.dart').readAsStringSync();
    final service = File('lib/services/express_service.dart').readAsStringSync();
    final sql = File('supabase/migrations/20261211190000_scheduled_fare_at_trip_time.sql')
        .readAsStringSync();
    expect(service, contains('quote_service_fare_for_location_at_v1'));
    expect(service, contains("'p_at'"));
    expect('scheduledFor: scheduledFor,'.allMatches(home).length,
        greaterThanOrEqualTo(3));
    expect(home, contains('if (routeConfirmed) unawaited(_refreshFareQuote());'));
    expect(sql, contains('fare_quote_at_v1()'));
    expect(sql, contains('a00_set_fare_at'));
  });
}
