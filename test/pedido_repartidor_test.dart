import 'dart:io';

import 'package:expressdelivery/design/express_tokens.dart';
import 'package:expressdelivery/marketplace_merchant_page.dart';
import 'package:expressdelivery/merchant_order_courier.dart';
import 'package:expressdelivery/restaurant_ui.dart';
import 'package:expressdelivery/services/express_service.dart';
import 'package:expressdelivery/shipping_controller.dart';
import 'package:expressdelivery/shipping_data.dart';
import 'package:expressdelivery/shipping_detail.dart';
import 'package:expressdelivery/shipping_tracking.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import 'design/restaurant_shot_fonts.dart';
import 'shipping_fake.dart';

class _Service implements ExpressService {
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

final _now = DateTime(2026, 12, 24, 14, 5);

/// Respuesta de `marketplace_order_courier_v1`.
Map<String, dynamic> _courier(
  String status, {
  bool live = true,
  String? phone = '+591 700 40121',
  double? lat = -14.8380,
  double? lng = -64.9060,
  int age = 0,
}) {
  final moving = const {'driver_assigned', 'picked_up', 'delivering'}.contains(status);
  return {
    'status': status,
    'driver': {
      'name': 'Carlos Pinto',
      'rating': 4.9,
      'vehicle_type': 'motorcycle',
      'vehicle': 'Roja Honda CB125',
      'plate': '4821 KTR',
      'phone': moving ? phone : null,
    },
    'events': [
      {'key': 'assigned', 'at': '2026-12-24T13:48:00'},
      if (status != 'driver_assigned') {'key': 'picked_up', 'at': '2026-12-24T14:01:00'},
      if (status == 'delivered') {'key': 'delivered', 'at': '2026-12-24T14:12:00'},
    ],
    'live_enabled': live,
    'live': live && moving
        ? {
            'driver_latitude': lat,
            'driver_longitude': lng,
            'driver_heading': 0,
            'driver_updated_at':
                _now.subtract(Duration(minutes: age)).toIso8601String(),
            'store_latitude': -14.8333,
            'store_longitude': -64.9,
            'destination_latitude': -14.82,
            'destination_longitude': -64.89,
          }
        : null,
  };
}

class _Fake {
  _Fake(this.answer);
  Object? answer;
  int calls = 0;

  /// Las próximas rutas que fallan (el proveedor devuelve la recta de 2 puntos).
  int badRoutes = 0;
  int routes = 0;
  final opened = <Uri>[];

  ShippingDeps get deps => ShippingDeps(
        tiles: false,
        now: () => _now,
        rpc: (fn, params) async {
          expect(fn, 'marketplace_order_courier_v1');
          expect(params, {'p_order_id': 'a1b2c3d4-0000'});
          calls++;
          final a = answer;
          if (a is Exception) throw a;
          return a;
        },
        route: (a, b) async {
          routes++;
          final bad = badRoutes > 0;
          if (bad) badRoutes--;
          return (
            points: [a, if (!bad) LatLng(a.latitude, b.longitude), b],
            meters: bad ? null : 900.0,
            seconds: bad ? null : 200.0,
          );
        },
        open: (uri) async {
          opened.add(uri);
          return true;
        },
      );
}

const _phone = Size(360, 780);
const _web = Size(1280, 800);

Future<_Fake> _open(WidgetTester tester, String status, Object? answer,
    {Size size = _phone, int badRoutes = 0}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final fake = _Fake(answer)..badRoutes = badRoutes;
  final page = MarketplaceMerchantOrderPage(
    service: _Service(),
    orderId: 'a1b2c3d4-0000',
    embedded: size == _web,
    debugDetail: {
      'order': {
        'status': status,
        'currency_code': 'BOB',
        'payment_method': 'cash',
        'payment_status': 'pending',
        'total_amount': 48,
        'dropoff_address': 'Calle Cochabamba 452',
      },
      'customer': {'name': 'María Suárez', 'phone': '+591 721 30455'},
    },
    debugPayments: const {},
    debugPhoto: const {},
    debugCourierDeps: fake.deps,
  );
  await tester.pumpWidget(MaterialApp(
    theme: RUi.theme(),
    // En web el detalle va a la derecha de la lista (400 px) y el menú.
    home: size == _web
        ? Scaffold(body: Row(children: [const SizedBox(width: 656), Expanded(child: page)]))
        : page,
  ));
  await tester.pumpAndSettle();
  return fake;
}

/// Quita la pantalla: el sondeo se detiene al salir.
Future<void> _close(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
}

void main() {
  setUpAll(() async {
    await loadPortalShotFonts();
    ExpressType.family = 'Roboto';
  });

  group('contrato de la migración', () {
    final sql = File(
            'supabase/migrations/20261230090000_repartidor_en_pedido_del_local.sql')
        .readAsStringSync();

    test('va después de todas las anteriores', () {
      final versions = [
        for (final f in Directory('supabase/migrations').listSync())
          f.uri.pathSegments.last.split('_').first,
      ];
      expect(versions.where((v) => v == '20261230090000'), hasLength(1));
    });

    test('solo miembros activos del local, con las condiciones de la foto', () {
      expect(sql, contains('stable\nsecurity definer\nset search_path to \'public\''));
      expect(sql, contains('from public, anon;'));
      expect(sql, contains('to authenticated;'));
      final photo = File('supabase/migrations/20261228080000_fotos_de_pedidos.sql')
          .readAsStringSync();
      final from = photo.indexOf('  v_local := exists (');
      expect(sql, contains(photo.substring(from, photo.indexOf(';', from) + 1)));
      expect(sql, contains(
          "if v_order.id is null or not v_local then raise exception 'No autorizado'"));
      expect(sql, isNot(contains('customer_id')));
    });

    test('teléfono solo con el pedido activo y las llamadas encendidas', () {
      expect(sql, contains(
          "v_active := v_order.status in ('driver_assigned', 'picked_up', 'delivering');"));
      expect(sql, contains("""
      'phone', case when v_active and (
           public.feature_switch_enabled_v1('call_normal_enabled', auth.uid())
           or public.feature_switch_enabled_v1('call_whatsapp_enabled', auth.uid()))
         then nullif(trim(u.phone), '') end)"""));
      expect(sql, contains("v_order.status in ('cancelled', 'rejected')"));
    });

    test('las coordenadas van detrás del interruptor existente y sin tocar su valor', () {
      expect(sql, contains('public.marketplace_courier_live_enabled_v1('
          'v_order.merchant_id, v_order.channel)'));
      final start = sql.indexOf('if v_live and v_active then');
      final end = sql.indexOf('end if;', start);
      for (final word in ['driver_latitude', 'store_latitude', 'destination_latitude']) {
        expect(sql.indexOf("'$word'"), inExclusiveRange(start, end), reason: word);
      }
      expect(sql, isNot(contains('insert into')));
      expect(sql, isNot(contains('update public.')));
      expect(sql, isNot(contains('delivery_code')));
    });
  });

  for (final size in [_phone, _web]) {
    testWidgets('asignado, con mapa, a ${size.width.toInt()} px', (tester) async {
      final fake =
          await _open(tester, 'driver_assigned', _courier('driver_assigned'), size: size);
      expect(find.text('REPARTIDOR'), findsOneWidget);
      expect(find.text('Carlos Pinto'), findsOneWidget);
      expect(find.text('★ 4.9 · Roja Honda CB125 · Placa 4821 KTR'), findsOneWidget);
      expect(find.text('SEGUIMIENTO'), findsOneWidget);
      expect(find.byType(ShipTrackingMap), findsOneWidget);
      expect(find.textContaining('Va camino al local · unos'), findsOneWidget);
      expect(find.text('hasta el local'), findsOneWidget);
      expect(find.text('En vivo'), findsOneWidget);
      final map = tester.widget<ShipTrackingMap>(find.byType(ShipTrackingMap));
      expect(map.toPickup, hasLength(3));
      // El repartidor entra en el encuadre aunque venga de fuera de la ruta.
      expect(map.alsoFit, [const LatLng(-14.8380, -64.9060)]);
      // Arriba, a la vista sin bajar.
      expect(tester.getTopLeft(find.text('SEGUIMIENTO')).dy, lessThan(size.height));
      expect(tester.takeException(), isNull);

      final driver = find.byType(ShipDriverCard);
      await tester.tap(find.descendant(of: driver, matching: find.text('Llamar')));
      await tester.tap(find.descendant(of: driver, matching: find.text('WhatsApp')));
      expect(fake.opened.map((u) => '$u'),
          ['tel:+591%20700%2040121', 'https://wa.me/59170040121']);
      expect(find.descendant(of: driver, matching: find.textContaining('Chat')), findsNothing);

      await tester.ensureVisible(find.text('Ver mapa grande'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ver mapa grande'));
      await tester.pumpAndSettle();
      expect(find.text('Pedido #A1B2C3'), findsOneWidget);
      expect(find.byType(ShipTrackingMap), findsNWidgets(2));
      expect(tester.takeException(), isNull);
      await _close(tester);
    });
  }

  testWidgets('sin ruta por calles no hay línea; se reintenta y aparece', (tester) async {
    final fake = await _open(tester, 'driver_assigned', _courier('driver_assigned'),
        badRoutes: 4);
    expect(find.byType(PolylineLayer), findsNothing);
    expect(tester.widget<MarkerLayer>(find.byType(MarkerLayer)).markers, hasLength(3));
    expect(fake.routes, 2);
    // 5 s y después 15 s para cada tramo.
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(fake.routes, 4);
    expect(find.byType(PolylineLayer), findsNothing);
    await tester.pump(const Duration(seconds: 14));
    expect(fake.routes, 4);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(fake.routes, 6);
    final lines = tester.widget<PolylineLayer>(find.byType(PolylineLayer)).polylines;
    expect(lines.map((l) => l.points.length), [3, 3]);
    await _close(tester);
  });

  testWidgets('el reintento espera con la app oculta y no sobrevive a la pantalla',
      (tester) async {
    final fake = await _open(tester, 'delivering', _courier('delivering'), badRoutes: 99);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump(const Duration(seconds: 120));
    expect(fake.routes, 1);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump(const Duration(seconds: 5));
    expect(fake.routes, 2);
    // Con un temporizador vivo al terminar, la prueba fallaría.
    await _close(tester);
  });

  testWidgets('una ruta buena se conserva aunque falle la siguiente', (tester) async {
    var now = _now;
    var fail = false;
    final route = ShipRoadRoute(
      deps: ShippingDeps(
        now: () => now,
        route: (a, b) async => (
          points: [a, if (!fail) LatLng(a.latitude, b.longitude), b],
          meters: fail ? null : 900.0,
          seconds: null,
        ),
      ),
      active: () => true,
      visible: () => true,
      onRoute: () {},
    );
    const a = LatLng(-14.8, -64.9), b = LatLng(-14.81, -64.91), c = LatLng(-14.82, -64.92);
    route.request(a, c);
    await tester.pump();
    expect(route.points, hasLength(3));
    fail = true;
    now = now.add(const Duration(seconds: 40));
    route.request(b, c, every: const Duration(seconds: 30));
    await tester.pump();
    expect(route.points.first, a);
    expect(route.points, hasLength(3));
    route.dispose();
  });

  testWidgets('envíos: tampoco dibuja rectas y reintenta', (tester) async {
    tester.view.physicalSize = const Size(390, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final server = FakeShipping(live: true);
    var fail = true;
    final deps = server.deps();
    final controller = ShippingController(
      repo: ShippingRepo(
        ShippingDeps(
          tiles: false,
          rpc: deps.rpc,
          now: deps.now,
          messages: deps.messages,
          route: (a, b) async => (
            points: [a, if (!fail) LatLng(a.latitude, b.longitude), b],
            meters: fail ? null : 900.0,
            seconds: null,
          ),
        ),
        'm1',
      ),
      profile: fakeProfile,
    );
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
          body: ShippingDetail(controller: controller, id: 's1041', onRepeat: (_) {})),
    ));
    await tester.pumpAndSettle();
    expect(find.byType(ShipTrackingMap), findsOneWidget);
    expect(find.byType(PolylineLayer), findsNothing);
    fail = false;
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(tester.widget<PolylineLayer>(find.byType(PolylineLayer)).polylines, hasLength(2));
    await tester.pumpWidget(const SizedBox());
    controller.dispose();
  });

  testWidgets('en camino: ruta al cliente', (tester) async {
    await _open(tester, 'delivering', _courier('delivering'));
    expect(find.textContaining('Va camino al cliente · unos'), findsOneWidget);
    expect(find.textContaining('hasta el cliente · '), findsOneWidget);
    expect(tester.widget<ShipTrackingMap>(find.byType(ShipTrackingMap)).toPickup, isNull);
    await _close(tester);
  });

  testWidgets('junto al local: «En el local»', (tester) async {
    await _open(tester, 'driver_assigned',
        _courier('driver_assigned', lat: -14.8334, lng: -64.9001));
    expect(find.text('En el local'), findsNWidgets(2));
    await _close(tester);
  });

  testWidgets('posición vieja o sin llegar: se dice y no se calculan minutos', (tester) async {
    await _open(tester, 'driver_assigned', _courier('driver_assigned', age: 12));
    expect(find.text('Ubicación actualizada hace 12 min'), findsOneWidget);
    expect(find.text('En vivo'), findsNothing);
    expect(find.textContaining('unos'), findsNothing);
    await _close(tester);

    await _open(tester, 'picked_up', _courier('picked_up', lat: null, lng: null));
    expect(find.text('Esperando la ubicación del repartidor…'), findsOneWidget);
    expect(find.text('En vivo'), findsNothing);
    expect(tester.takeException(), isNull);
    await _close(tester);
  });

  testWidgets('con el mapa apagado solo está la tarjeta del repartidor', (tester) async {
    await _open(tester, 'driver_assigned', _courier('driver_assigned', live: false));
    expect(find.byType(ShipDriverCard), findsOneWidget);
    expect(find.text('SEGUIMIENTO'), findsNothing);
    expect(find.byType(ShipTrackingMap), findsNothing);
    expect(find.textContaining('disponible'), findsNothing);
    await _close(tester);
  });

  testWidgets('sin repartidor el pedido se ve como antes y no hay sondeo', (tester) async {
    final fake = await _open(tester, 'searching_driver', {'driver': null});
    expect(find.text('REPARTIDOR'), findsNothing);
    expect(find.text('CLIENTE'), findsOneWidget);
    await tester.pump(const Duration(seconds: 20));
    expect(fake.calls, 1);
  });

  testWidgets('entregado: repartidor sin teléfono, recorrido y sin sondeo', (tester) async {
    final fake = await _open(tester, 'delivered', _courier('delivered'));
    final driver = find.byType(ShipDriverCard);
    expect(driver, findsOneWidget);
    expect(find.descendant(of: driver, matching: find.byType(OutlinedButton)), findsNothing);
    expect(find.byType(ShipTrackingMap), findsNothing);
    expect(find.byType(ShipTimelineStep), findsNWidgets(3));
    expect(find.text('14:12'), findsOneWidget);
    await tester.pump(const Duration(seconds: 20));
    expect(fake.calls, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('cancelado: ni repartidor ni consulta', (tester) async {
    final fake = await _open(tester, 'cancelled', _courier('driver_assigned'));
    expect(find.byType(ShipDriverCard), findsNothing);
    expect(fake.calls, 0);
  });

  testWidgets('si la función falla o no existe, el pedido se ve igual', (tester) async {
    await _open(tester, 'driver_assigned', Exception('PGRST202'));
    expect(find.text('REPARTIDOR'), findsNothing);
    expect(find.text('SEGUIMIENTO'), findsNothing);
    expect(find.text('CLIENTE'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('se refresca cada 5 s, avisa si falla y para con la app oculta', (tester) async {
    final fake = await _open(tester, 'driver_assigned', _courier('driver_assigned'));
    expect(fake.calls, 1);
    await tester.pump(const Duration(seconds: 5));
    expect(fake.calls, 2);

    fake.answer = Exception('sin red');
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.text('No se pudo actualizar el mapa. Reintentando…'), findsOneWidget);
    expect(find.byType(ShipTrackingMap), findsOneWidget);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    final before = fake.calls;
    await tester.pump(const Duration(seconds: 15));
    expect(fake.calls, before);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await _close(tester);
    await tester.pump(const Duration(seconds: 15));
    expect(fake.calls, before);
  });

  testWidgets('si el repartidor ya entregó, se pide recargar el pedido una vez', (tester) async {
    final fake = _Fake(_courier('delivered'));
    var reloads = 0;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ListView(children: [
          MerchantOrderCourier(
            orderId: 'a1b2c3d4-0000',
            code: 'A1B2C3',
            detail: const {},
            status: 'delivering',
            deps: fake.deps,
            onStatusChanged: () => reloads++,
          ),
        ]),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(reloads, 1);
    await _close(tester);
  });
}
