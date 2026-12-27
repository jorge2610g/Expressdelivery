import 'dart:io';

import 'package:expressdelivery/driver_floating_offer_data.dart';
import 'package:expressdelivery/driver_floating_offer_policy.dart';
import 'package:expressdelivery/driver_offer_amount_dialog.dart';
import 'package:expressdelivery/driver_request_card.dart';
import 'package:expressdelivery/ride_price_mode.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// «Tarifa propuesta por el conductor» (ride_request_modes_enabled).
void main() {
  String source(String path) => File(path).readAsStringSync();

  Map<String, dynamic> ride({num? fare}) => {
        'id': 'r1',
        'status': 'searching',
        'service_mode': 'taxi',
        'category': 'motorcycle',
        'currency': 'CLP',
        'dispatch_style': 'bidding',
        'pricing_mode': driverOfferPricingMode,
        'proposed_fare': fare,
        'pickup_address': 'Arturo Prat 620',
        'destination_address': 'Mall Zofri',
        'expires_at': '2030-01-01T00:00:00Z',
      };

  test('la tarjeta flotante sin precio solo abre la app, sin montos', () {
    final card = driverFloatingCardFromRow(
      ride(),
      FloatingOfferService.taxi,
      DateTime.utc(2026, 12, 27),
      formatPrice: (amount, currency) => '$currency $amount',
    )!;
    expect(card.priceLabel, 'Pon tu precio');
    expect(card.priceCaption, 'Solicitud');
    expect(card.actions, 'open_only');
    expect(card.counterLabels, isEmpty);
    expect(card.acceptLabel, isNull);
    expect(card.fareAmount, isNull);
  });

  testWidgets('solicitud sin precio: no se acepta, se ofrece el propio',
      (t) async {
    t.view.physicalSize = const Size(320, 780);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    for (final dark in [false, true]) {
      var own = 0;
      var accepted = 0;
      await t.pumpWidget(MaterialApp(
        theme: ThemeData(brightness: dark ? Brightness.dark : Brightness.light),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(1.3)),
          child: child!,
        ),
        home: Scaffold(
          body: DriverRequestView(
            title: 'Solicitud de viaje',
            ring: const SizedBox(width: 56, height: 56),
            name: 'Camila R.',
            subtitle: '4.9 (37)',
            priceLabel: '',
            price: driverOwnPriceLabel,
            fixed: false,
            from: 'Arturo Prat 620',
            to: 'Mall Zofri',
            pickupDistance: '350 m',
            tripDistance: '1,0 km',
            payment: 'Efectivo',
            fare: 0,
            steps: const [100, 200, 300],
            money: (v) => '\$ $v',
            onClose: () {},
            onAccept: () => accepted++,
            onQuickOffer: (_) => accepted++,
            onOwnPrice: () => own++,
          ),
        ),
      ));
      await t.pump();
      expect(find.text('Pon tu precio'), findsOneWidget);
      expect(find.textContaining('Aceptar'), findsNothing);
      expect(find.textContaining('\$'), findsNothing);
      expect(find.byTooltip('Ignorar oferta'), findsOneWidget);
      await t.tap(find.text('Ofrecer mi precio'));
      expect((own, accepted), (1, 0));
      expect(t.takeException(), isNull);
    }
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('«Enviar oferta» sin precio pide solo la tarifa', (t) async {
    DriverOfferInput? sent;
    await t.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () async => sent = await showDialog<DriverOfferInput>(
            context: context,
            builder: (_) => const DriverOfferDialog(
              title: 'Enviar oferta',
              fareLabel: 'Tu tarifa',
              initialFare: '',
              initialEta: '7',
              askEta: false,
            ),
          ),
          child: const Text('abrir'),
        ),
      ),
    ));
    await t.tap(find.text('abrir'));
    await t.pumpAndSettle();
    expect(find.text('Llegas en (minutos)'), findsNothing);
    await t.enterText(find.byType(TextField), '2800');
    await t.tap(find.text('Enviar'));
    await t.pumpAndSettle();
    expect((sent?.fareText, sent?.etaText), ('2800', '7'));
  });

  test('la app no manda precio, cupón ni billetera sin precio propio', () {
    final home = source('lib/video_style_home.dart');
    final service = source('lib/services/express_service.dart');
    expect(home, contains('proposedFare: confirmedDriverPrice ? null : fare,'));
    expect(home, contains('driverSetsPrice: confirmedDriverPrice,'));
    // El interruptor manda: sin él no hay fila ni oferta más baja.
    expect(home,
        contains('runtimeSettings[rideRequestModesKey] == true;'));
    expect(home,
        contains("_requestModesOn && serviceType != 'delivery' && !_fixedChosen;"));
    expect(service,
        contains("if (driverSetsPrice) 'pricing_mode': driverOfferPricingMode,"));
    expect(service, contains("'proposed_fare': proposedFare,"));
    // Ni se acepta solo, ni se muestra «Aceptar automáticamente».
    expect(home,
        contains("openRide['pricing_mode'] == driverOfferPricingMode) {"));
    expect(
      "if (widget.ride['pricing_mode'] != driverOfferPricingMode)"
          .allMatches(home),
      hasLength(2),
    );
  });

  test('el aviso al conductor no muestra un monto inventado', () {
    final push = source('supabase/functions/express-push-dispatch/index.ts');
    expect(push,
        contains('ride?.pricing_mode === "driver_offer" && ride?.proposed_fare == null'));
    expect(push, contains('price_label: ownPrice ? "Pon tu precio"'));
  });
}
