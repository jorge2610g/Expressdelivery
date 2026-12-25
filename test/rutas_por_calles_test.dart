import 'package:expressdelivery/restaurant_courier_live_map.dart';
import 'package:expressdelivery/restaurant_courier_page.dart';
import 'package:expressdelivery/restaurant_payments_page.dart';
import 'package:expressdelivery/services/express_service.dart';
import 'package:expressdelivery/shipping_data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Payments extends ExpressService {
  final saved = <(bool, bool)>[];

  @override
  Future<void> marketplaceMerchantPaymentsSet({
    required String merchantId,
    required bool cashEnabled,
    required bool transferEnabled,
  }) async =>
      saved.add((cashEnabled, transferEnabled));
}

/// Rutas falsas: las primeras [bad] devuelven la recta de respaldo, sin distancia.
class _Routes {
  _Routes(this.bad);
  int bad;
  int calls = 0;

  Future<ShippingRoute> call(LatLng a, LatLng b) async {
    calls++;
    final fail = bad > 0;
    if (fail) bad--;
    return (
      points: [a, if (!fail) LatLng(a.latitude, b.longitude), b],
      meters: fail ? null : 900.0,
      seconds: fail ? null : 600.0,
    );
  }
}

void _size(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

List<Polyline> _lines(WidgetTester tester) => [
      for (final l in tester.widgetList<PolylineLayer>(find.byType(PolylineLayer)))
        ...l.polylines,
    ];

Future<void> _wait(WidgetTester tester, int seconds) async {
  await tester.pump(Duration(seconds: seconds));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('Mis solicitudes: sin ruta no hay línea; se reintenta', (tester) async {
    _size(tester, const Size(500, 900));
    final routes = _Routes(2);
    await tester.pumpWidget(MaterialApp(
      home: CourierLiveMapDialog(
        merchantId: 'm1',
        rideRequestId: 'r1',
        fallbackName: 'Carlos',
        debugDeps: ShippingDeps(
          tiles: false,
          route: routes.call,
          rpc: (fn, params) async => {
            'active': true,
            'trip_status': 'driver_arriving',
            'driver_name': 'Carlos Pinto',
            'driver_latitude': -14.838,
            'driver_longitude': -64.906,
            'store_latitude': -14.8333,
            'store_longitude': -64.9,
            'destination_latitude': -14.82,
            'destination_longitude': -64.89,
          },
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(_lines(tester), isEmpty);
    expect(tester.widget<MarkerLayer>(find.byType(MarkerLayer)).markers, hasLength(3));
    expect(routes.calls, 2);
    await _wait(tester, 5);
    expect(_lines(tester).map((l) => l.points.length), [3, 3]);
    expect(find.text('10 min'), findsOneWidget);
    // Un temporizador vivo al terminar haría fallar la prueba.
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Solicitar repartidor: sin ruta no hay línea ni tarifa; se reintenta',
      (tester) async {
    _size(tester, const Size(500, 2200));
    final routes = _Routes(1);
    var quotes = 0;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: RestaurantCourierPage(
          merchantId: 'm1',
          debugProfile: const {
            'latitude': -14.8333,
            'longitude': -64.9,
            'country_code': 'BO',
            'currency': 'BOB',
          },
          debugDeps: ShippingDeps(
            tiles: false,
            route: routes.call,
            reverse: (p, c) async => 'Calle Sucre 10',
            rpc: (fn, params) async {
              expect(fn, 'marketplace_merchant_courier_quote');
              quotes++;
              return {'fee': 12};
            },
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.tapAt(tester.getCenter(find.byType(FlutterMap)) + const Offset(90, 60));
    await _wait(tester, 1);
    expect(routes.calls, 1);
    expect(quotes, 0);
    expect(_lines(tester), isEmpty);
    expect(find.textContaining('No se pudo calcular la ruta'), findsOneWidget);
    await _wait(tester, 5);
    expect(routes.calls, 2);
    expect(quotes, 1);
    expect(_lines(tester).single.points, hasLength(3));
    expect(find.textContaining('No se pudo calcular la ruta'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('mapa grande: el punto sin ruta se reintenta solo', (tester) async {
    _size(tester, const Size(500, 900));
    final routes = _Routes(1);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => showCourierPointPicker(
              context,
              origin: const LatLng(-14.8333, -64.9),
              country: 'bo',
              currency: 'BOB',
              initialPoint: const LatLng(-14.82, -64.89),
              tiles: false,
              fetchQuote: (p, {onRoute}) async {
                final r = await routes.call(const LatLng(-14.8333, -64.9), p);
                final ok = r.points.length > 2;
                return (
                  route: ok ? r.points : const <LatLng>[],
                  km: ok ? 2.0 : null,
                  minutes: ok ? 6.0 : null,
                  fee: ok ? 12.0 : null,
                  error: ok ? null : 'No se pudo calcular la ruta.',
                );
              },
            ),
            child: const Text('Abrir'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
    expect(_lines(tester), isEmpty);
    expect(routes.calls, 0);
    await _wait(tester, 5);
    expect(routes.calls, 1);
    expect(_lines(tester), isEmpty);
    await _wait(tester, 15);
    expect(_lines(tester).single.points, hasLength(3));
    await tester.pumpWidget(const SizedBox());
  });

  group('Pagos: aviso de cuenta bancaria', () {
    const warning = 'Tus clientes no ven Transferencia porque falta tu cuenta bancaria. '
        'Agrégala abajo.';
    const none = 'Ahora mismo tus clientes no tienen ningún método de pago disponible.';

    final service = _Payments();

    Future<void> open(WidgetTester tester,
        {bool? missing, bool cash = false, bool mp = false, bool transfer = true}) async {
      _size(tester, const Size(390, 1800));
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: RestaurantPaymentsPage(
            merchantId: 'm1',
            debugData: {
              'feature_enabled': true,
              'role': 'owner',
              'settings': {'cash_enabled': cash, 'transfer_enabled': transfer},
              'zone': const {'cash_enabled': true, 'transfer_enabled': true},
              'bank_accounts': const [],
              'quick_replies': const [],
              if (missing != null) 'transfer_missing_account': missing,
            },
            debugMpStatus: {'available': true, 'connected': mp},
            service: service,
          ),
        ),
      ));
      await tester.pump();
    }

    testWidgets('sin cuenta y sin otro método: los dos avisos', (tester) async {
      await open(tester, missing: true);
      expect(find.text(warning), findsOneWidget);
      expect(find.textContaining(none), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('con efectivo o Mercado Pago no sale «ningún método»', (tester) async {
      await open(tester, missing: true, cash: true);
      expect(find.text(warning), findsOneWidget);
      expect(find.textContaining(none), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await open(tester, missing: true, mp: true);
      expect(find.text(warning), findsOneWidget);
      expect(find.textContaining(none), findsNothing);
    });

    testWidgets('sin el campo, en false o con transferencia apagada: como antes',
        (tester) async {
      for (final missing in [null, false]) {
        await open(tester, missing: missing);
        expect(find.text(warning), findsNothing);
        expect(find.textContaining(none), findsNothing);
        await tester.pumpWidget(const SizedBox());
      }
      await open(tester, missing: true, cash: true, transfer: false);
      expect(find.text(warning), findsNothing);
    });

    testWidgets('con Mercado Pago conectado se puede cobrar solo con tarjeta', (tester) async {
      for (final mp in [true, false]) {
        await open(tester, mp: mp);
        await tester.ensureVisible(find.byType(Switch).first);
        await tester.tap(find.byType(Switch).first);
        await tester.pump();
        expect(service.saved, mp ? [(false, false)] : isEmpty);
        expect(find.text('Deja al menos un método de pago activo.'), mp ? findsNothing : findsOneWidget);
        service.saved.clear();
        await tester.pumpWidget(const SizedBox());
      }
    });
  });
}
