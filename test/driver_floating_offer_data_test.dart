import 'package:expressdelivery/driver_floating_offer_data.dart';
import 'package:expressdelivery/driver_floating_offer_policy.dart';
import 'package:expressdelivery/driver_floating_offers.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime.utc(2026, 10, 15, 16);
  String money(Object value, String currency) => '$currency $value';
  final ride = <String, dynamic>{
    'id': 'r1',
    'expires_at': now.add(const Duration(minutes: 2)).toIso8601String(),
    'status': 'pending',
    'proposed_fare': 3500,
    'currency': 'CLP',
    'pickup_address': 'Centro',
    'destination_address': 'Aeropuerto',
  };
  final delivery = <String, dynamic>{
    'id': 'd1',
    // Real delivery_requests rows do not have expires_at.
    'created_at': now.subtract(const Duration(minutes: 1)).toIso8601String(),
    'status': 'searching',
    'proposed_fare': 2400,
    'currency': 'CLP',
    'pickup_address': 'Sucursal',
    'dropoff_address': 'Plaza Central, Calle Sucre 124',
  };

  test('Taxi uses its actual price, currency, route and expiry', () {
    final card = driverFloatingCardFromRow(
        ride, FloatingOfferService.taxi, now, formatPrice: money)!;
    expect(card.offerId, 'r1');
    expect(card.priceLabel, 'CLP 3500');
    expect(card.routeLabel, 'Centro → Aeropuerto');
    expect(card.expiresAt.isAfter(now), true);
  });

  test('ride_requests with service_mode parcel use Envíos and original route', () {
    final card = firstDriverFloatingCard(
      rides: [{...ride, 'service_mode': 'parcel'}],
      deliveries: [], now: now, formatPrice: money,
    )!;
    expect(card.service, FloatingOfferService.delivery);
    expect(card.routeLabel, 'Centro → Aeropuerto');
  });

  test('Envíos uses a descriptive dropoff, not the Taxi destination field', () {
    final card = driverFloatingCardFromRow(
        delivery, FloatingOfferService.delivery, now, formatPrice: money)!;
    expect(card.routeLabel, 'Sucursal → Plaza Central, Calle Sucre 124');
    expect(card.priceLabel, 'CLP 2400');
    expect(card.expiresAt, now.add(const Duration(minutes: 2)));
  });

  test('Envíos card never survives three minutes without a server expiry', () {
    final stale = {...delivery,
      'created_at': now.subtract(const Duration(minutes: 3)).toIso8601String()};
    expect(driverFloatingCardFromRow(
        stale, FloatingOfferService.delivery, now, formatPrice: money), isNull);
    expect(driverFloatingOfferMatches(
        stale, 'd1', FloatingOfferService.delivery, now), false);
  });

  test('rejects expired, cancelled or malformed rows', () {
    for (final bad in <Map<String, dynamic>>[
      {...ride, 'expires_at': null},
      {...ride, 'id': ''},
      {...ride, 'expires_at': now.toIso8601String()},
      {...ride, 'status': 'cancelled'},
      {...ride, 'status': 'assigned'},
    ]) {
      expect(driverFloatingCardFromRow(
          bad, FloatingOfferService.taxi, now, formatPrice: money), isNull);
    }
  });

  test('uses safe address labels when route, currency or price is missing', () {
    final card = driverFloatingCardFromRow(
        {...ride, 'currency': null, 'pickup_address': null,
         'destination_address': ''},
        FloatingOfferService.taxi, now, formatPrice: money)!;
    expect(card.priceLabel, 'Precio no disponible');
    expect(card.routeLabel,
        'Ubicación de recogida → Ubicación de destino');
  });

  test('el precio de la barra es el mismo texto que la oferta de la app', () {
    final card = driverFloatingCardFromRow(
        {...ride, 'currency': 'BOB', 'proposed_fare': 15},
        FloatingOfferService.taxi, now,
        formatPrice: (value, currency) => 'Bs $value')!;
    expect(card.priceLabel, 'Bs 15');
  });

  test('precio fijo uno a uno usa el turno del conductor, como la app', () {
    final turn = now.add(const Duration(seconds: 20));
    final card = driverFloatingCardFromRow(
        {...ride, 'dispatch_style': 'sequential',
         'fixed_attempt_expires_at': turn.toIso8601String()},
        FloatingOfferService.taxi, now, formatPrice: money)!;
    expect(card.expiresAt, turn);
    expect(driverFloatingCardFromRow(
        {...ride, 'dispatch_style': 'sequential'},
        FloatingOfferService.taxi, now, formatPrice: money), isNull);
  });

  group('pedido de restaurante o supermercado', () {
    final turn = now.add(const Duration(seconds: 25));
    final order = <String, dynamic>{
      ...delivery,
      'marketplace_order_id': 'm1',
      'merchant_name': 'La Caleta',
      'merchant_category': 'restaurants',
      'dispatch_style': 'sequential',
      'fixed_attempt_expires_at': turn.toIso8601String(),
      'route_distance_km': 0.8,
      'payment_method': 'cash',
    };

    test('sale en la tarjeta: local, precio fijo y aceptar', () {
      final card = firstDriverFloatingCard(
        rides: const [], deliveries: [order], now: now,
        formatPrice: (a, c) => '\$ $a',
        pickupDistanceKmOf: (_) => 0.2,
        paymentLabel: (_) => 'Efectivo',
      )!;
      expect(card.service, FloatingOfferService.market);
      expect(card.toMap()['service'], 'market');
      expect(card.expiresAt, turn);
      expect(card.personName, 'La Caleta');
      expect(card.personSub, 'Recoger un pedido');
      expect(card.serviceTag, 'Restaurante');
      expect(card.priceCaption, 'Tarifa del pedido');
      expect(card.pickupDistanceLabel, '200 m');
      expect(card.tripLabel, '0,8 km');
      expect(card.paymentLabel, 'Efectivo');
      expect(card.actions, 'full');
      expect(card.acceptLabel, 'Aceptar · \$ 2400');
      expect(card.counterLabels, isEmpty);
      expect(card.counterTotals, isEmpty);
    });

    test('un supermercado se nombra y sin turno no sale', () {
      expect(driverFloatingCardFromRow(
          {...order, 'merchant_category': 'markets'},
          FloatingOfferService.delivery, now, formatPrice: money)!.serviceTag,
          'Supermercado');
      expect(driverFloatingCardFromRow(
          {...order, 'fixed_attempt_expires_at': null},
          FloatingOfferService.delivery, now, formatPrice: money), isNull);
      expect(driverFloatingOfferMatches(
          order, 'd1', FloatingOfferService.delivery, now), isTrue);
    });
  });

  test('el reloj de un turno anterior no vale para el nuevo', () {
    final turn = now.add(const Duration(seconds: 30));
    final old = FloatingOfferDisplayState(
        deadline: now.subtract(const Duration(seconds: 30)));
    expect(old.isOverAt(now), isTrue);
    expect(old.belongsToTurn(turn), isFalse);
    expect(old.belongsToTurn(null), isTrue);
    expect(FloatingOfferDisplayState(deadline: turn).belongsToTurn(turn), isTrue);
  });

  test('selects first eligible offer after an expired Taxi row', () {
    expect(firstDriverFloatingCard(
      rides: [{...ride, 'expires_at': now.toIso8601String()}],
      deliveries: [delivery], now: now, formatPrice: money,
    )?.offerId, 'd1');
  });

  test('a tap is recoverable for 2 minutes but never indefinitely', () {
    final accepted = now;
    expect(driverFloatingActionIsRecent(accepted,
        now.add(const Duration(seconds: 3))), isTrue);
    expect(driverFloatingActionIsRecent(accepted,
        now.add(const Duration(seconds: 90))), isTrue);
    expect(driverFloatingActionIsRecent(accepted,
        now.add(const Duration(seconds: 121))), isFalse);
    expect(driverFloatingActionIsRecent(accepted,
        now.subtract(const Duration(seconds: 1))), isFalse);
  });

  test('a newly expired offer is rejected by revalidation', () {
    expect(driverFloatingOfferMatches(
        ride, 'r1', FloatingOfferService.taxi, now), true);
    expect(driverFloatingOfferMatches(
        ride, 'r1', FloatingOfferService.taxi,
        now.add(const Duration(minutes: 3))), false);
  });

  group('tarjeta inferior', () {
    String payLabel(String v) => v == 'cash' ? 'Efectivo' : v;
    final bidding = <String, dynamic>{
      ...ride,
      'currency': 'BOB',
      'proposed_fare': 15,
      'category': 'motorcycle',
      'route_distance_km': 6.84,
      'payment_method': 'cash',
      'passenger_first_name': 'María',
      'passenger_rating': 4.9,
      'passenger_rating_count': 12,
    };

    test('ofertado: chip, casillas, contraofertas y aceptar', () {
      final card = driverFloatingCardFromRow(
        bidding, FloatingOfferService.taxi, now,
        formatPrice: (a, c) => 'Bs $a',
        pickupDistanceKm: 0.9,
        paymentLabel: payLabel,
      )!;
      expect(card.pickupLabel, 'Centro');
      expect(card.destinationLabel, 'Aeropuerto');
      expect(card.passengerChip, 'MOTO EXPRESS · ★ 4,9 · MARÍA');
      expect(card.dispatchStyle, 'bidding');
      expect(card.tripLabel, '6,8 km');
      expect(card.pickupDistanceLabel, '900 m');
      expect(card.paymentLabel, 'Efectivo');
      expect(card.fareAmount, '15');
      expect(card.counterLabels, ['+ Bs 1.0', '+ Bs 2.0', '+ Bs 3.0']);
      expect(card.acceptLabel, 'Aceptar · Bs 15');
      expect(card.counterTotals, ['Bs 16.0', 'Bs 17.0', 'Bs 18.0']);
      expect(card.personName, 'María');
      expect(card.personSub, '★ 4.9 (12)');
      expect(card.priceCaption, 'Ofrece');
      expect(card.serviceTag, 'motorcycle');
      expect(card.actions, 'full');
      final map = card.toMap();
      expect(map['actions'], 'full');
      expect(map['counterLabels'], hasLength(3));
    });

    test('precio fijo uno a uno: sin contraoferta y chip PRECIO FIJO', () {
      final card = driverFloatingCardFromRow(
        {
          ...bidding,
          'dispatch_style': 'sequential',
          'fixed_attempt_expires_at':
              now.add(const Duration(seconds: 20)).toIso8601String(),
        },
        FloatingOfferService.taxi, now,
        formatPrice: (a, c) => 'Bs $a',
      )!;
      expect(card.dispatchStyle, 'sequential');
      expect(card.counterLabels, isEmpty);
      expect(card.passengerChip, startsWith('PRECIO FIJO · '));
      expect(card.actions, 'full');
      expect(card.toMap().containsKey('counterLabels'), isFalse);
    });

    test('cupón fijo, cupón gratis y pasos del servidor', () {
      final rules = driverCounterOfferRules({
        ...bidding,
        'quick_offer_steps': [2, 4, 6],
      });
      expect(rules.allowed, isTrue);
      expect(rules.steps, [2, 4, 6]);
      expect(driverCounterOfferRules({
        ...bidding,
        'pricing_mode': 'fixed',
        'benefit_discount_amount': 3,
      }).allowed, isFalse);
      expect(driverCounterOfferRules({
        ...bidding,
        'pricing_mode': 'fixed',
        'benefit_discount_amount': 0,
        'benefit_user_coupon_id': 'c1',
      }).couponFree, isTrue);
      expect(driverCounterOfferRules({...bidding, 'currency': 'CLP'}).steps,
          [250, 500, 750]);
      expect(driverCounterOfferRules({
        ...bidding,
        'dispatch_style': 'sequential',
      }).allowed, isFalse);
    });

    test('envío de delivery_requests y filas sin datos solo abren', () {
      final card = driverFloatingCardFromRow(
        delivery, FloatingOfferService.delivery, now, formatPrice: money)!;
      expect(card.actions, 'open_only');
      expect(card.counterLabels, isEmpty);
      expect(card.acceptLabel, isNull);
      expect(card.tripLabel, isNull);
      expect(card.pickupDistanceLabel, isNull);
      expect(card.paymentLabel, isNull);
    });

    test('distancias: km con coma y metros', () {
      expect(driverFloatingPickupLabel(1.234), '1,2 km');
      expect(driverFloatingPickupLabel(0.35), '350 m');
      expect(driverFloatingKmLabel(10), '10,0 km');
    });

    test('firstDriverFloatingCard calcula la distancia por fila', () {
      final card = firstDriverFloatingCard(
        rides: [bidding], deliveries: const [], now: now,
        formatPrice: (a, c) => 'Bs $a',
        pickupDistanceKmOf: (row) => 1.5,
        paymentLabel: payLabel,
      )!;
      expect(card.pickupDistanceLabel, '1,5 km');
      expect(card.actions, 'full');
    });
  });
}
