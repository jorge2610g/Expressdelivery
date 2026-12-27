import 'dart:io';

import 'package:expressdelivery/passenger_home_view.dart';
import 'package:expressdelivery/ride_price_mode.dart';
import 'package:expressdelivery/services/express_service.dart';
import 'package:expressdelivery/video_style_home.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Recorrido del pasajero según docs/maquetas/flujo-pasajero.
class _SaldoDePrueba extends ExpressService {
  @override
  Future<Map<String, dynamic>> passengerMixedWalletStatus(num fare,
          {String? zoneId}) async =>
      {'enabled': true, 'available': 1200};

  @override
  Future<Map<String, dynamic>> passengerWalletBalance(num? fare,
          {String? zoneId}) async =>
      {'enabled': true, 'available': 1200, 'mixed': false};
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(url: 'http://127.0.0.1:1', anonKey: 'x');
  });

  Future<void> show(WidgetTester t, Widget child,
      {double width = 390, double scale = 1, bool dark = false}) async {
    t.view.physicalSize = Size(width, 1100);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
      theme: ThemeData(brightness: dark ? Brightness.dark : Brightness.light),
      builder: (context, page) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(scale)),
        child: page!,
      ),
      home: Scaffold(body: SingleChildScrollView(child: child)),
    ));
    await t.pump(const Duration(milliseconds: 400));
  }

  Future<void> close(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 50));
  }

  testWidgets('inicio: solo los servicios activos y la búsqueda', (t) async {
    final opened = <String>[];
    var search = 0;
    await show(
      t,
      SizedBox(
        height: 900,
        child: PassengerHomeView(
          whenLabel: 'Ahora',
          onWhen: () {},
          onSearch: () => search++,
          places: const [],
          services: const ['ride', 'delivery'],
          onService: opened.add,
          artBuilder: (_) => const SizedBox(height: 40),
        ),
      ),
    );
    expect(find.text('Viajes'), findsOneWidget);
    expect(find.text('Envíos'), findsOneWidget);
    expect(find.text('Restaurante'), findsNothing);
    await t.tap(find.text('¿A dónde vas?'));
    await t.tap(find.text('Envíos'));
    expect(search, 1);
    expect(opened, ['delivery']);
    await close(t);
  });

  testWidgets('viaje sin cupón: solo «Tú eliges tu precio»', (t) async {
    await show(t, PassengerFlowPreview.routeCard());
    expect(find.byKey(const ValueKey('route-card-offer')), findsOneWidget);
    expect(find.byKey(const ValueKey('route-card-fixed')), findsNothing);
    expect(find.text('Precio fijo'), findsNothing);
    expect(find.text('Disfruta los cupones disponibles'), findsOneWidget);
    expect(find.text('Confirmar · ofreces \$ 2.500'), findsOneWidget);
    await show(t, PassengerFlowPreview.routeCard(offerOnly: true));
    expect(find.byKey(const ValueKey('route-card-coupon')), findsNothing);
    await close(t);
  });

  testWidgets('viaje con cupón: solo precio fijo con el descuento', (t) async {
    await show(
        t,
        PassengerFlowPreview.routeCard(
            priceChoice: 'fixed',
            couponCode: 'BIENVENIDA',
            couponDiscount: 1000));
    expect(find.byKey(const ValueKey('route-card-fixed')), findsOneWidget);
    expect(find.byKey(const ValueKey('route-card-offer')), findsNothing);
    expect(find.text('Tú eliges tu precio'), findsNothing);
    expect(find.byKey(const ValueKey('route-card-plus')), findsNothing);
    expect(find.text('Cupón BIENVENIDA · −\$ 1.000'), findsOneWidget);
    expect(find.text('Cambiar'), findsOneWidget);
    expect(find.text('−\$ 1.000'), findsOneWidget);
    expect(find.text('Confirmar · pagas \$ 1.500'), findsOneWidget);
    await close(t);
  });

  testWidgets('quitar el cupón vuelve a la oferta', (t) async {
    // La tarjeta redibujada con la regla real al quitar el cupón (en la app se
    // quita desde la hoja que abre esta barra).
    var coupon = true;
    await show(
      t,
      StatefulBuilder(
        builder: (context, setState) => PassengerFlowPreview.routeCard(
          priceChoice: ridePriceMode(
              coupon: coupon,
              wallet: false,
              scheduledFixed: false,
              motoPlus: false),
          couponCode: coupon ? 'BIENVENIDA' : '',
          couponDiscount: coupon ? 1000 : 0,
          onCoupon: () => setState(() => coupon = false),
        ),
      ),
    );
    expect(find.byKey(const ValueKey('route-card-fixed')), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('route-card-coupon')));
    await t.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const ValueKey('route-card-fixed')), findsNothing);
    expect(find.byKey(const ValueKey('route-card-offer')), findsOneWidget);
    expect(find.byKey(const ValueKey('route-card-plus')), findsOneWidget);
    expect(find.text('Disfruta los cupones disponibles'), findsOneWidget);
    await close(t);
  });

  testWidgets('«Precio fijo» no sale solo, aunque sea más barato', (t) async {
    for (final fixed in [2200.0, 2500.0, 3000.0]) {
      await show(
          t, PassengerFlowPreview.routeCard(fixedQuoteAmount: fixed));
      expect(find.byKey(const ValueKey('route-card-offer')), findsOneWidget);
      expect(find.byKey(const ValueKey('route-card-fixed')), findsNothing);
      // Sin el interruptor no hay fila del conductor ni se baja del mínimo.
      expect(find.byKey(const ValueKey('route-card-driver')), findsNothing);
      expect(find.text('Mototaxi · mínimo \$ 2.000'), findsOneWidget);
    }
    await show(
        t,
        PassengerFlowPreview.routeCard(
            serviceType: 'delivery',
            parcelMode: 'both',
            fixedQuoteAmount: 2200,
            onPriceMode: (_) {}));
    expect(find.byKey(const ValueKey('route-card-fixed')), findsOneWidget);
    expect(find.byKey(const ValueKey('route-card-offer')), findsNothing);
    expect(find.byKey(const ValueKey('route-card-driver')), findsNothing);
    await close(t);
  });

  testWidgets('con un motivo se ve solo «Precio fijo», sin las otras filas',
      (t) async {
    for (final motive in ['cupón', 'billetera', 'Moto Plus']) {
      await show(t, const SizedBox());
      await show(
        t,
        PassengerFlowPreview.routeCard(
          priceChoice: ridePriceMode(
              coupon: motive == 'cupón',
              wallet: motive == 'billetera',
              scheduledFixed: false,
              motoPlus: motive == 'Moto Plus'),
          couponCode: motive == 'cupón' ? 'BIENVENIDA' : '',
          couponDiscount: motive == 'cupón' ? 1000 : 0,
          payment: motive == 'billetera' ? 'wallet' : 'cash',
          onPriceMode: (_) {},
        ),
      );
      expect(find.byKey(const ValueKey('route-card-fixed')), findsOneWidget,
          reason: motive);
      expect(find.byKey(const ValueKey('route-card-offer')), findsNothing,
          reason: motive);
      expect(find.byKey(const ValueKey('route-card-driver')), findsNothing,
          reason: motive);
    }
    await close(t);
  });

  testWidgets('tarifa propuesta por el conductor: sin ningún monto',
      (t) async {
    var driver = false;
    var created = 0;
    await show(
      t,
      StatefulBuilder(
        builder: (context, setState) => PassengerFlowPreview.routeCard(
          lowFareAllowed: true,
          driverPrice: driver,
          onPriceMode: (mode) => setState(() => driver = mode == 'driver'),
          onCreate: () => created++,
        ),
      ),
    );
    expect(find.text('Tarifa propuesta por el conductor'), findsOneWidget);
    expect(find.text('Mototaxi · sugerido \$ 2.000'), findsOneWidget);
    await t.tap(find.text('Tarifa propuesta por el conductor'));
    await t.pump(const Duration(milliseconds: 400));
    expect(driver, isTrue);
    expect(find.text('Pedir viaje'), findsOneWidget);
    expect(find.byKey(const ValueKey('route-card-plus')), findsNothing);
    expect(find.byKey(const ValueKey('route-card-coupon')), findsNothing);
    expect(find.byKey(const ValueKey('mixed-wallet-toggle')), findsNothing);
    expect(find.byKey(const ValueKey('passenger-demand-meter')), findsNothing);
    expect(find.textContaining('sugerido'), findsNothing);
    await t.tap(find.byKey(const ValueKey('route-card-confirm')));
    expect(created, 1);

    // Cerrada: solo la fila elegida.
    await t.tap(find.byKey(const ValueKey('route-card-handle')));
    await t.pumpAndSettle();
    expect(find.text('Tarifa propuesta por el conductor').hitTestable(),
        findsOneWidget);
    expect(find.text('Tú eliges tu precio').hitTestable(), findsNothing);

    await t.tap(find.byKey(const ValueKey('route-card-handle')));
    await t.pumpAndSettle();
    await t.tap(find.text('Tú eliges tu precio'));
    await t.pump(const Duration(milliseconds: 400));
    expect(driver, isFalse);
    expect(find.byKey(const ValueKey('route-card-plus')), findsOneWidget);
    await close(t);
  });

  testWidgets('menos de lo sugerido: avisa sin bloquear y «Usar» lo repone',
      (t) async {
    const notice = 'Está por debajo de lo sugerido. Súbelo si quieres que más '
        'conductores se animen.';
    final fares = <num>[];
    var created = 0;
    for (final dark in [false, true]) {
      await show(t, const SizedBox());
      await show(
        t,
        PassengerFlowPreview.routeCard(
          fare: 1900,
          lowFareAllowed: true,
          onFare: fares.add,
          onCreate: () => created++,
          onPriceMode: (_) {},
        ),
        width: 320,
        scale: 1.3,
        dark: dark,
      );
      expect(find.text(notice), findsOneWidget);
      expect(t.takeException(), isNull);
    }
    await t.tap(find.byKey(const ValueKey('route-card-minus')));
    await t.tap(find.text('Usar \$ 2.000'));
    await t.tap(find.byKey(const ValueKey('route-card-confirm')));
    expect(fares, [1800, 2000]);
    expect(created, 1);

    // El «−» se detiene en un paso de la moneda.
    fares.clear();
    await show(t, const SizedBox());
    await show(
        t,
        PassengerFlowPreview.routeCard(
            fare: 100, lowFareAllowed: true, onFare: fares.add));
    await t.tap(find.byKey(const ValueKey('route-card-minus')));
    expect(fares, isEmpty);

    // Con el interruptor apagado no hay aviso.
    await show(t, const SizedBox());
    await show(t, PassengerFlowPreview.routeCard(fare: 1900));
    expect(find.text(notice), findsNothing);
    await close(t);
  });

  testWidgets('envío: una sola fila a precio fijo, sin cupones ni − / +',
      (t) async {
    for (final mode in ['fixed', 'both']) {
      await show(
          t,
          PassengerFlowPreview.routeCard(
              serviceType: 'delivery',
              parcelMode: mode,
              couponCode: 'BIENVENIDA',
              couponDiscount: 1000));
      expect(find.byKey(const ValueKey('route-card-fixed')), findsOneWidget);
      expect(find.byKey(const ValueKey('route-card-offer')), findsNothing);
      expect(find.byKey(const ValueKey('route-card-plus')), findsNothing);
      expect(find.byKey(const ValueKey('route-card-coupon')), findsNothing);
      expect(find.text('\$ 2.500'), findsOneWidget);
      expect(find.text('Ingresar detalles'), findsOneWidget);
    }
    // Ciudad todavía en «ofertado»: se muestra lo que admite el servidor.
    await show(
        t,
        PassengerFlowPreview.routeCard(
            serviceType: 'delivery', parcelMode: 'offer'));
    expect(find.byKey(const ValueKey('route-card-offer')), findsOneWidget);
    expect(find.byKey(const ValueKey('route-card-fixed')), findsNothing);
    await close(t);
  });

  testWidgets('llegada y demanda: una línea, también angosto y con letra grande',
      (t) async {
    for (final (width, scale) in [(390.0, 1.0), (320.0, 1.0), (320.0, 1.6)]) {
      await show(t, PassengerFlowPreview.routeCard(),
          width: width, scale: scale);
      expect(find.textContaining('9 min · 3.4 km · Llegada '), findsOneWidget);
      for (final key in ['route-stats-pill', 'passenger-demand-meter']) {
        expect(t.getSize(find.byKey(ValueKey(key))).height, 32);
      }
      final error = t.takeException();
      expect(error, isNull, reason: error is FlutterError ? error.toStringDeep() : null);
    }
    await close(t);
  });

  testWidgets('billetera: se ve como un cupón y solo con precio fijo',
      (t) async {
    final changes = <bool>[];
    Widget card(String mode,
            {bool on = false,
            double coupon = 0,
            bool offerOnly = false,
            String payment = 'cash'}) =>
        PassengerFlowPreview.routeCard(
          priceChoice: mode,
          offerOnly: offerOnly,
          payment: payment,
          couponCode: coupon > 0 ? 'UNO' : '',
          couponDiscount: coupon,
          service: _SaldoDePrueba(),
          useWallet: on,
          onUseWallet: changes.add,
        );
    final toggle = find.byKey(const ValueKey('mixed-wallet-toggle'));
    bool isOn() => t.widget<SwitchListTile>(toggle).value;

    // Con la oferta está apagada; prenderla pasa el viaje a precio fijo.
    await show(t, card('offer', on: true));
    await t.pump();
    expect(isOn(), isFalse);
    expect(find.text('El viaje pasa a precio fijo'), findsOneWidget);
    expect(find.text('Confirmar · ofreces \$ 2.500'), findsOneWidget);
    await t.tap(toggle);
    expect(changes, [true]);

    await show(t, const SizedBox());
    await show(t, card('fixed', on: true), width: 320, scale: 1.3);
    await t.pump();
    expect(isOn(), isTrue);
    expect(find.text('Pagarás '), findsOneWidget);
    expect(find.text('−\$ 1.200'), findsOneWidget);
    expect(find.text('Confirmar · pagas \$ 1.300'), findsOneWidget);
    expect(t.takeException(), isNull);

    // Cupón y billetera: la etiqueta suma los dos.
    await show(t, const SizedBox());
    await show(t, card('fixed', on: true, coupon: 750));
    await t.pump();
    expect(find.text('−\$ 1.950'), findsOneWidget);
    expect(find.text('Confirmar · pagas \$ 550'), findsOneWidget);

    // Viaje ya gratis por el cupón: no se ofrece y se apaga.
    changes.clear();
    await show(t, const SizedBox());
    await show(t, card('fixed', on: true, coupon: 2500));
    await t.pump();
    expect(toggle, findsNothing);
    expect(changes, contains(false));

    // Servicio con solo precio ofertado: no hay billetera.
    await show(t, const SizedBox());
    await show(t, card('offer', offerOnly: true));
    await t.pump();
    expect(toggle, findsNothing);

    // Pagar todo con billetera sin saldo suficiente.
    await show(t, const SizedBox());
    await show(t, card('fixed', payment: 'wallet'));
    await t.pump();
    expect(find.text('Saldo insuficiente · tienes \$ 1.200'), findsOneWidget);
    await close(t);
  });

  testWidgets('tu ruta: la oferta con − / + y confirmar', (t) async {
    final fares = <num>[];
    var created = 0;
    await show(
      t,
      PassengerFlowPreview.routeCard(
        onFare: fares.add,
        onCreate: () => created++,
      ),
    );
    expect(find.text('Mototaxi'), findsOneWidget);
    expect(find.text('Tú eliges tu precio'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('route-card-plus')));
    expect(fares, [2600]);
    await t.tap(find.byKey(const ValueKey('route-card-confirm')));
    expect(created, 1);
    await close(t);
  });

  testWidgets('envío: los datos del paquete siguen con «Continuar»', (t) async {
    var created = 0;
    await show(
        t, PassengerFlowPreview.parcelDetails(onCreate: () => created++));
    await t.tap(find.text('Continuar'));
    expect(created, 1);
    expect(find.text('Solicitar envío'), findsNothing);
    await close(t);
  });

  testWidgets('la sombrilla solo se ve dentro de su horario', (t) async {
    await show(t, PassengerFlowPreview.offers());
    expect(find.text('Moto con sombrilla'), findsOneWidget);
    expect(find.text('Moto sin sombrilla'), findsOneWidget);
    await show(t, PassengerFlowPreview.offers(umbrellaHours: false));
    expect(find.textContaining('sombrilla'), findsNothing);
    await close(t);
  });

  testWidgets('programado: antes y después de que lo acepten', (t) async {
    await show(t, PassengerFlowPreview.scheduled());
    expect(find.text('Viaje programado'), findsOneWidget);
    expect(find.text('Cancelar viaje programado'), findsOneWidget);
    await show(t, PassengerFlowPreview.scheduled(accepted: true));
    expect(
        find.text('Juan Pérez aceptó tu viaje programado'), findsOneWidget);
    await close(t);
  });

  testWidgets('llegaste: «Listo» espera las estrellas y la sombrilla',
      (t) async {
    t.view.physicalSize = const Size(390, 1100);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    int? score;
    bool? umbrella;
    bool? result;
    await t.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () async {
            result = await Navigator.push<bool>(
              context,
              MaterialPageRoute(
                builder: (_) => PassengerArrivedPage(
                  summary: const PassengerArrivalSummary(
                    destination: 'Mall Zofri',
                    parcel: false,
                    fare: 2500,
                    couponDiscount: 2500,
                    walletPaid: 0,
                    total: 0,
                    currency: 'CLP',
                  ),
                  askUmbrella: true,
                  onRate: (value) async => score = value,
                  onUmbrella: (had) async => umbrella = had,
                ),
              ),
            );
          },
          child: const Text('abrir'),
        ),
      ),
    ));
    await t.tap(find.text('abrir'));
    await t.pumpAndSettle();
    expect(find.text('Llegaste a Mall Zofri'), findsOneWidget);
    expect(find.text('Viaje gratis'), findsOneWidget);
    FilledButton done() =>
        t.widget<FilledButton>(find.byKey(const ValueKey('arrived-done')));
    expect(done().onPressed, isNull);
    await t.tap(find.byKey(const ValueKey('arrived-star-4')));
    await t.pump();
    expect(done().onPressed, isNull);
    await t.tap(find.text('Sí, tenía'));
    await t.pump();
    await t.tap(find.byKey(const ValueKey('arrived-done')));
    await t.pumpAndSettle();
    expect((score, umbrella, result), (4, true, true));
  });

  test('resumen: tarifa, cupón, billetera y total salen del viaje real', () {
    final s = PassengerArrivalSummary.of(
      const {'amount': 2500, 'destination_address': 'X'},
      const {
        'final_fare': 2500,
        'passenger_due_amount': 1000,
        'promotion_credit_amount': 1000,
        'wallet_paid_amount': 500,
        'ride_requests': {
          'destination_address': 'Mall Zofri',
          'currency': 'CLP',
          'service_mode': 'ride',
        },
      },
    );
    expect((s.fare, s.couponDiscount, s.walletPaid, s.total),
        (2500, 1000, 500, 1000));
    expect((s.destination, s.parcel, s.currency), ('Mall Zofri', false, 'CLP'));
  });

  test('el panel del conductor conserva su espacio inferior', () {
    final home = File('lib/video_style_home.dart').readAsStringSync();
    final start = home.indexOf('class _DriverBottomPanel');
    final body = home.substring(start, start + 4500);
    expect(
        body,
        contains('driverRequestCardMargin + '
            'MediaQuery.viewPaddingOf(context).bottom'));
  });

  for (final dark in [false, true]) {
    testWidgets(
        'entra en 320 px con letra 1.3 (${dark ? 'oscuro' : 'claro'})',
        (t) async {
      for (final piece in [
        PassengerFlowPreview.routeCard(),
        PassengerFlowPreview.routeCard(
            priceChoice: 'fixed',
            couponCode: 'BIENVENIDA',
            couponDiscount: 1000),
        PassengerFlowPreview.routeCard(serviceType: 'delivery'),
        PassengerFlowPreview.routeCard(fixedQuoteAmount: 2200),
        PassengerFlowPreview.routeCard(
            priceChoice: 'fixed', fixedQuoteAmount: 2200),
        PassengerFlowPreview.parcelDetails(complete: false),
        PassengerFlowPreview.searching(),
        PassengerFlowPreview.offers(),
        PassengerFlowPreview.trip(status: 'driver_waiting'),
        PassengerFlowPreview.trip(status: 'in_progress', parcel: true),
        PassengerFlowPreview.scheduled(accepted: true),
        PassengerFlowPreview.coupons(),
      ]) {
        await show(t, piece, width: 320, scale: 1.3, dark: dark);
        expect(t.takeException(), isNull);
        final handle = find.text('Desliza hacia arriba para ver más');
        if (handle.evaluate().isNotEmpty) {
          await t.tap(handle);
          await t.pump();
          await t.pump(const Duration(milliseconds: 400));
          expect(t.takeException(), isNull);
        }
        await t.pumpWidget(const SizedBox());
      }
      await close(t);
    });
  }
}
