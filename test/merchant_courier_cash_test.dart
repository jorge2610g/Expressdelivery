import 'package:expressdelivery/merchant_courier_cash.dart';
import 'package:expressdelivery/restaurant_courier_page.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('entregar y cobrar: el cliente paga pedido + delivery y se calcula el vuelto', () {
    // Pedido 15.000 + delivery 2.500 = 17.500; el cliente paga con 20.000 → vuelto 2.500.
    final cash = MerchantCourierCash.fromRide({
      'merchant_courier': true,
      'merchant_service_type': 'collect',
      'merchant_order_amount': 15000,
      'merchant_change_for': 20000,
      'proposed_fare': 2500,
    })!;
    expect(cash.isCollect, isTrue);
    expect(cash.total, 17500);
    expect(cash.change, 2500);
  });

  test('entregar y cobrar sin billete: no hay vuelto', () {
    final cash = MerchantCourierCash.fromRide({
      'merchant_courier': true,
      'merchant_service_type': 'collect',
      'merchant_order_amount': '15000.00',
      'proposed_fare': '2500.00',
    })!;
    expect(cash.total, 17500);
    expect(cash.change, isNull);
  });

  test('pago justo: sin vuelto; monto insuficiente: sin vuelto', () {
    MerchantCourierCash c(double pays) => MerchantCourierCash.fromRide({
          'merchant_courier': true,
          'merchant_service_type': 'collect',
          'merchant_order_amount': 15000,
          'merchant_change_for': pays,
          'proposed_fare': 2500,
        })!;
    expect(c(17500).change, isNull);
    expect(c(16000).change, isNull);
  });

  test('solo entregar: no se cobra nada al cliente', () {
    final cash = MerchantCourierCash.fromRide({
      'merchant_courier': true,
      'merchant_service_type': 'deliver_only',
      'proposed_fare': 2500,
    })!;
    expect(cash.isCollect, isFalse);
    expect(cash.total, 0);
    expect(cash.fee, 2500);
    expect(cash.change, isNull);
  });

  test('un envío normal no es de restaurante', () {
    expect(MerchantCourierCash.fromRide({'merchant_courier': false, 'proposed_fare': 3000}), isNull);
    expect(MerchantCourierCash.fromRide({'proposed_fare': 3000}), isNull);
  });

  test('desglose del formulario del restaurante', () {
    final b = courierCollectBreakdown(order: 15000, fee: 2500, paysWith: 20000);
    expect(b.total, 17500);
    expect(b.change, 2500);
    expect(b.enough, isTrue);
    final short = courierCollectBreakdown(order: 15000, fee: 2500, paysWith: 15500);
    expect(short.enough, isFalse);
    expect(short.change, isNull);
    final none = courierCollectBreakdown(order: 15000, fee: 2500);
    expect(none.enough, isTrue);
    expect(none.change, isNull);
    expect(none.total, 17500);
  });

  String money(double v) => 'Bs ${v.toStringAsFixed(0)}';
  Map<String, dynamic> ride(String type, {Object? order, Object? paysWith, String extra = ''}) => {
        'merchant_courier': true,
        'merchant_service_type': type,
        'merchant_order_amount': order,
        'merchant_change_for': paysWith,
        'proposed_fare': 12,
        'created_at': '2026-12-24T20:00:00Z',
        'parcel_details': 'SOLO ENTREGAR\nCliente: Ana · +591 70000000\n'
            'Pedido de: Envíos Beni · 71111111\n'
            'El pedido estará listo en 15 min$extra',
      };

  test('antes de aceptar: cuánto adelanta o quién le paga', () {
    expect(merchantCourierOfferText(ride('collect', order: 50), money),
        'Adelantas Bs 50 al local al recoger. Al entregar cobras Bs 62.');
    expect(merchantCourierOfferText(ride('deliver_only'), money),
        'El local te paga Bs 12 al recoger. No cobres al cliente.');
    expect(merchantCourierOfferText({'proposed_fare': 12}, money), isNull);
  });

  test('en curso: el dinero de cada tramo', () {
    final cobra = ride('collect', order: 50, paysWith: 100);
    expect(merchantCourierTripText(cobra, money, toPickup: true),
        'Paga Bs 50 al local al recoger. Al entregar cobras Bs 62.');
    expect(merchantCourierTripText(cobra, money, toPickup: false),
        'Cobra Bs 62 al cliente. Paga con Bs 100: devuélvele Bs 38.');
    expect(merchantCourierTripText(ride('deliver_only'), money, toPickup: false),
        'El local ya te pagó el envío. No cobres al cliente.');
    expect(merchantCourierTripText({'proposed_fare': 12}, money, toPickup: true), isNull);
  });

  test('nota y hora que escribió el local', () {
    final r = ride('deliver_only', extra: '\nNota: Portón verde.\nNota: tocar dos veces');
    expect(merchantCourierNote(r), 'Portón verde.\nNota: tocar dos veces');
    expect(merchantCourierReadyAt(r)!.toUtc(), DateTime.utc(2026, 12, 24, 20, 15));
    expect(merchantCourierNote(ride('deliver_only')), isNull);
    // Un envío normal no muestra nada de esto, aunque el paquete tenga descripción.
    final normal = {...r, 'merchant_courier': false};
    expect(merchantCourierNote(normal), isNull);
    expect(merchantCourierReadyAt(normal), isNull);
  });

  test('sin hora si ya estaba listo', () {
    final r = ride('deliver_only');
    r['parcel_details'] = (r['parcel_details'] as String).replaceAll('15 min', '0 min');
    expect(merchantCourierReadyAt(r), isNull);
  });
}
