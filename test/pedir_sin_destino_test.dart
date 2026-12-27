import 'dart:io';

import 'package:expressdelivery/driver_floating_offer_data.dart';
import 'package:expressdelivery/driver_floating_offer_policy.dart';
import 'package:expressdelivery/driver_request_card.dart';
import 'package:expressdelivery/passenger_home_view.dart';
import 'package:expressdelivery/ride_price_mode.dart';
import 'package:expressdelivery/video_style_home.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// «Pedir sin destino» (`pricing_mode = agreed`): Express solo conecta.
void main() {
  String source(String path) => File(path).readAsStringSync();

  Future<void> show(WidgetTester t, Widget child, {bool dark = false}) async {
    t.view.physicalSize = const Size(390, 1000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        theme: ThemeData(brightness: dark ? Brightness.dark : Brightness.light),
        home: Scaffold(body: SingleChildScrollView(child: child)),
      ),
    );
    await t.pump();
  }

  const moto = {
    'service_key': 'motorcycle',
    'name': 'Moto Express',
    'vehicle_type': 'motorcycle',
    'capacity': 1,
  };

  testWidgets('el botón del inicio lleva moto y sin él no hay nada', (t) async {
    var taps = 0;
    Widget home(VoidCallback? onNoDestination) => SizedBox(
      height: 900,
      child: PassengerHomeView(
        onSearch: () {},
        onNoDestination: onNoDestination,
        places: const [],
        services: const ['ride'],
        onService: (_) {},
        artBuilder: (_) => const SizedBox(),
      ),
    );
    await show(t, home(null));
    expect(find.text('Pedir sin destino'), findsNothing);
    await show(t, home(() => taps++));
    expect(find.byIcon(Icons.two_wheeler_rounded), findsOneWidget);
    expect(
      find.text('Un conductor cercano te recoge y acuerdan el viaje'),
      findsOneWidget,
    );
    await t.tap(find.text('Pedir sin destino'));
    expect(taps, 1);
  });

  testWidgets('con un solo servicio no hay carrusel', (t) async {
    const note =
        'Destino y precio: los acuerdas con el conductor. Le pagas directo.';
    await show(t, PassengerFlowPreview.agreedPickupExtra(const [moto]));
    expect(find.text(note), findsOneWidget);
    expect(find.byKey(const ValueKey('agreed-pickup-carousel')), findsNothing);
    await show(
      t,
      PassengerFlowPreview.agreedPickupExtra([
        moto,
        {...moto, 'service_key': 'motorcycle_comfort', 'name': 'Moto Plus'},
      ]),
    );
    expect(
      find.byKey(const ValueKey('agreed-pickup-carousel')),
      findsOneWidget,
    );
  });

  testWidgets('buscando: sin aceptar automáticamente ni montos', (t) async {
    await show(t, PassengerFlowPreview.searching(agreed: true));
    expect(find.text('Buscando conductor'), findsOneWidget);
    expect(find.textContaining('automáticamente'), findsNothing);
    expect(find.textContaining('\$'), findsNothing);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('tarjeta del pasajero: sin PIN, tarifa ni destino', (t) async {
    for (final dark in [false, true]) {
      for (final status in [
        'driver_arriving',
        'driver_waiting',
        'in_progress',
      ]) {
        await show(
          t,
          PassengerFlowPreview.trip(status: status, agreed: true),
          dark: dark,
        );
        expect(find.text(agreedTalkNotice), findsOneWidget, reason: status);
        expect(find.textContaining('PIN'), findsNothing);
        expect(find.textContaining('\$'), findsNothing);
        expect(find.textContaining('Mall Zofri'), findsNothing);
        expect(find.textContaining('null'), findsNothing);
        expect(t.takeException(), isNull);
      }
    }
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('al terminar solo se califica', (t) async {
    final summary = PassengerArrivalSummary.of(
      const {'trip_id': 't1'},
      const {
        'ride_requests': {'pricing_mode': agreedPricingMode},
      },
    );
    expect(summary.agreed, isTrue);
    await show(
      t,
      SizedBox(
        height: 900,
        child: PassengerArrivedPage(
          summary: summary,
          askUmbrella: false,
          onRate: (_) async {},
        ),
      ),
    );
    expect(find.text('Viaje finalizado'), findsOneWidget);
    expect(find.textContaining('\$'), findsNothing);
    expect(find.textContaining('Llegaste'), findsNothing);
  });

  testWidgets('tarjeta del conductor: llegar y finalizar, sin PIN ni montos', (
    t,
  ) async {
    for (final dark in [false, true]) {
      await show(
        t,
        PassengerFlowPreview.driverTrip(status: 'driver_arriving'),
        dark: dark,
      );
      expect(find.text(agreedTalkNotice), findsOneWidget);
      expect(find.textContaining('\$'), findsNothing);
      expect(find.textContaining('null'), findsNothing);
      await show(
        t,
        PassengerFlowPreview.driverTrip(status: 'driver_waiting'),
        dark: dark,
      );
      expect(find.text('Viaje en curso'), findsOneWidget);
      expect(find.text('Finalizar viaje'), findsOneWidget);
      expect(
        find.text('Ya puedes finalizar aquí o al dejar al pasajero.'),
        findsOneWidget,
      );
      expect(find.textContaining('PIN'), findsNothing);
      expect(find.textContaining('Cancelar'), findsNothing);
      expect(t.takeException(), isNull);
    }
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('solicitud del conductor: aceptar, sin destino ni montos', (
    t,
  ) async {
    var accepted = 0;
    t.view.physicalSize = const Size(320, 780);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DriverRequestView(
            agreed: true,
            title: 'Solicitud de viaje',
            ring: const SizedBox(width: 56, height: 56),
            name: 'Camila R.',
            subtitle: '4.9 (37)',
            priceLabel: 'Precio:',
            price: agreedPriceLabel,
            fixed: false,
            from: 'Arturo Prat 620',
            to: agreedDestinationLabel,
            pickupDistance: '350 m',
            tripDistance: '—',
            payment: '—',
            fare: 0,
            steps: const [100, 200, 300],
            money: (v) => '\$ $v',
            onClose: () {},
            onAccept: () => accepted++,
            onQuickOffer: (_) {},
          ),
        ),
      ),
    );
    await t.pump();
    expect(find.text('Sin destino'), findsOneWidget);
    expect(find.text('A recoger'), findsOneWidget);
    expect(find.text('Viaje'), findsNothing);
    expect(find.text('Pago'), findsNothing);
    expect(find.textContaining('\$'), findsNothing);
    await t.tap(find.text('Aceptar'));
    expect(accepted, 1);
    await t.pumpWidget(const SizedBox());
  });

  test('la tarjeta flotante solo abre la app, sin montos ni destino', () {
    final card = driverFloatingCardFromRow(
      const {
        'id': 'r2',
        'status': 'searching',
        'service_mode': 'taxi',
        'category': 'motorcycle',
        'currency': 'CLP',
        'dispatch_style': 'bidding',
        'pricing_mode': agreedPricingMode,
        'payment_method': 'cash',
        'pickup_address': 'Arturo Prat 620',
        'expires_at': '2030-01-01T00:00:00Z',
      },
      FloatingOfferService.taxi,
      DateTime.utc(2026, 12, 27),
      formatPrice: (amount, currency) => '$currency $amount',
    )!;
    expect(card.destinationLabel, agreedDestinationLabel);
    expect(card.priceLabel, agreedPriceLabel);
    expect(card.actions, 'open_only');
    expect(card.acceptLabel, isNull);
    expect(card.paymentLabel, isNull);
    expect(card.fareAmount, isNull);
  });

  // Los puntos en pantalla se prueban en street_corners_test.dart.
  test('el punto de encuentro es la pantalla del viaje normal', () {
    final home = source('lib/video_style_home.dart');
    final request = home.substring(home.indexOf('Future<void> _requestAgreedRide()'),
        home.indexOf('Future<void> _chooseHomeSchedule()'));
    expect(request, contains('PickupConfirmationPage('));
    expect(request, isNot(contains('LocationPickerPage(')));
    expect(request, contains('pickupPointKind: from.pointKind'));
    expect(request, contains('beforeConfirm: ensurePassengerVerified'));
  });

  test('el interruptor manda y aceptar usa la función propia', () {
    final home = source('lib/video_style_home.dart');
    final service = source('lib/services/express_service.dart');
    expect(
      home,
      contains("_requestModesOn && widget.homeServices.contains('ride')"),
    );
    expect(
      home,
      contains('if (rideIsAgreed(ride)) return _acceptAgreedRide(ride);'),
    );
    expect(service, contains("'driver_accept_agreed_ride_v1'"));
    expect(service, contains("if (agreed) 'pricing_mode': agreedPricingMode,"));
    final sql = source(
      'supabase/migrations/20270104000000_pedir_sin_destino.sql',
    );
    expect(sql, contains('driver_ride_block_v1'));
    expect(sql, contains('for update'));
  });
}
