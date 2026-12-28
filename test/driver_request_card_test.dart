import 'dart:io';

import 'package:expressdelivery/driver_request_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

String _money(num v) => '\$ ${v.toStringAsFixed(0)}';

DriverRequestView _view({
  bool fixed = false,
  List<Widget> notes = const [],
  String? schedule,
  Widget? ring,
  VoidCallback? onClose,
  VoidCallback? onAccept,
  ValueChanged<num>? onQuickOffer,
  Widget Function(Widget)? wrapCard,
  ({String name, String? logoUrl})? merchant,
}) =>
    DriverRequestView(
      title: 'Solicitud de viaje',
      ring: ring ??
          DriverRequestRing(
            deadline: DateTime.now().add(const Duration(seconds: 28)),
            fixedTurn: fixed,
            windowSeconds: fixed ? 15 : 30,
          ),
      name: 'Camila',
      verified: true,
      subtitle: '★ 4.9 (37)',
      priceLabel: fixed ? 'Precio fijo' : 'Ofrece',
      price: _money(1500),
      fixed: fixed,
      category: 'Mototaxi',
      notes: notes,
      from: '18 de Septiembre con Sotomayor',
      to: 'Vivar con Serrano',
      pickupDistance: '350 m',
      tripDistance: '1,0 km',
      payment: 'Efectivo',
      fare: 1500,
      steps: const [250, 500, 750],
      money: _money,
      scheduleLabel: schedule,
      onClose: onClose ?? () {},
      onAccept: onAccept ?? () {},
      onQuickOffer: onQuickOffer ?? (_) {},
      wrapCard: wrapCard,
      merchant: merchant,
    );

Future<void> _pump(WidgetTester t, Widget child,
    {Size size = const Size(390, 844), double text = 1, bool dark = false}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(
    theme: ThemeData(brightness: dark ? Brightness.dark : Brightness.light),
    home: MediaQuery(
      data: MediaQueryData(size: size, textScaler: TextScaler.linear(text)),
      child: Scaffold(body: child),
    ),
  ));
  await t.pump();
}

void main() {
  for (final width in [320.0, 390.0]) {
    testWidgets('Pedido de un local: su logo o sus iniciales a $width', (t) async {
      await _pump(t, _view(fixed: true, merchant: (name: 'La Caleta', logoUrl: null)),
          size: Size(width, 700), text: 1.3);
      expect(find.byKey(const Key('driver-request-merchant-logo')), findsOneWidget);
      expect(find.text('LC'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('ofertado: sin monto acepta, con monto contraoferta', (t) async {
    var accepted = 0;
    num? offered;
    await _pump(t,
        _view(onAccept: () => accepted++, onQuickOffer: (v) => offered = v));
    await t.tap(find.text('Aceptar · \$ 1500'));
    expect(accepted, 1);
    await t.tap(find.text('+ \$ 500'));
    await t.pump();
    expect(find.text('Aceptar · \$ 1500'), findsNothing);
    await t.tap(find.text('Contraofertar · \$ 2000'));
    expect(offered, 2000);
    // Tocar el mismo monto otra vez vuelve al precio del pasajero.
    await t.tap(find.text('+ \$ 500'));
    await t.pump();
    expect(find.text('Aceptar · \$ 1500'), findsOneWidget);
  });

  testWidgets('precio fijo: solo aceptar o rechazar', (t) async {
    var closed = 0;
    await _pump(t, _view(fixed: true, onClose: () => closed++));
    expect(find.textContaining('+ \$'), findsNothing);
    await t.tap(find.byTooltip('Rechazar'));
    expect(closed, 1);
  });

  testWidgets('el turno de precio fijo avisa una sola vez al terminar',
      (t) async {
    var expired = 0;
    await _pump(
      t,
      DriverRequestRing(
        deadline: DateTime.now().subtract(const Duration(seconds: 1)),
        fixedTurn: true,
        windowSeconds: 15,
        onExpired: () => expired++,
      ),
    );
    await t.pump(const Duration(seconds: 2));
    expect(expired, 1);
  });

  testWidgets('una solicitud a más de una hora dice «Abierta»', (t) async {
    await _pump(
      t,
      DriverRequestRing(
          deadline: DateTime.now().add(const Duration(hours: 3))),
    );
    expect(find.text('Abierta'), findsOneWidget);
  });

  testWidgets('con letra grande y pantalla chica nada se corta ni tapa',
      (t) async {
    for (final (size, text) in const [
      (Size(390, 844), 1.0),
      (Size(320, 568), 1.0),
      (Size(360, 640), 1.45),
      (Size(390, 844), 2.0),
    ]) {
      for (final dark in [false, true]) {
        await _pump(
          t,
          _view(
            schedule: '18:30',
            notes: const [
              DriverRequestNote(
                icon: Icons.event_rounded,
                text: 'Sale a las 18:30. Viaje programado: el contador llega a la hora del viaje.',
              ),
            ],
            wrapCard: (card) =>
                KeyedSubtree(key: const ValueKey('card'), child: card),
          ),
          size: size,
          text: text,
          dark: dark,
        );
        expect(t.takeException(), isNull, reason: '$size letra $text');
        final card = t.getRect(find.byKey(const ValueKey('card')));
        expect(
            card.height,
            lessThanOrEqualTo(
                driverCardMaxHeight(t.element(find.byType(Scaffold))) + .5));
        // Aceptar queda siempre visible dentro de la tarjeta.
        final accept = t.getRect(find.byType(FilledButton));
        expect(accept.bottom, lessThanOrEqualTo(card.bottom));
        expect(accept.height, greaterThanOrEqualTo(48));
      }
    }
  });

  testWidgets('la ruta completa queda en el espacio libre, también girada',
      (t) async {
    const points = [
      LatLng(-20.2140, -70.1520),
      LatLng(-20.2150, -70.1490),
      LatLng(-20.2210, -70.1400),
      LatLng(-20.2330, -70.1450),
    ];
    const size = Size(390, 844);
    for (final rotation in [0.0, 40.0, -135.0]) {
      for (final height in [260.0, 420.0, 523.0]) {
        final controller = MapController();
        await _pump(
          t,
          FlutterMap(
            key: UniqueKey(),
            mapController: controller,
            options: MapOptions(
                initialCenter: const LatLng(-20.3, -70.1),
                initialZoom: 12,
                initialRotation: rotation),
            children: const [SizedBox()],
          ),
          size: size,
        );
        controller.fitCamera(driverRouteFit(
          points: points,
          viewport: size,
          safeArea: const EdgeInsets.only(top: 30, bottom: 16),
          cardHeight: height,
          titleVisible: true,
        )!);
        await t.pump();
        final cardTop = size.height - 16 - driverRequestCardMargin - height;
        for (final p in points) {
          final o = controller.camera.latLngToScreenOffset(p);
          final where = 'giro $rotation, tarjeta $height, punto $o';
          expect(o.dy, lessThan(cardTop - 10), reason: where);
          expect(o.dy, greaterThan(30 + 56 + 40), reason: where);
          expect(o.dx, inInclusiveRange(30, size.width - 30), reason: where);
        }
      }
    }
  });

  testWidgets('la espera muestra el monto ofertado', (t) async {
    await _pump(t,
        const DriverOfferWaitingCard(remainingSeconds: 29, amount: '\$ 2.000'));
    expect(find.text('Tu oferta: \$ 2.000'), findsOneWidget);
    expect(find.text('29'), findsOneWidget);
  });

  testWidgets('la lista abre la solicitud tocada y avisa si está vacía',
      (t) async {
    var opened = 0;
    await _pump(
      t,
      DriverRequestList(onClose: () {}, rows: [
        (
          icon: Icons.two_wheeler_rounded,
          title: 'Mototaxi',
          near: 'A 350 m de ti',
          price: '\$ 1.500',
          from: '18 de Septiembre con Sotomayor',
          to: 'Vivar con Serrano',
          chips: [(icon: Icons.route_rounded, label: '1,0 km')],
          onTap: () => opened++,
        ),
      ]),
    );
    await t.tap(find.text('Mototaxi'));
    expect(opened, 1);
    await _pump(t, DriverRequestList(onClose: () {}, rows: const []));
    expect(find.text('No hay solicitudes activas'), findsOneWidget);
  });

  test('la tarjeta y la lista usan las reglas de siempre', () {
    final src = File('lib/video_style_home.dart').readAsStringSync();
    expect(src, contains('final counterRules = driverCounterOfferRules(ride);'));
    expect(
        src,
        contains(
            'fixed: fixedCoupon || couponFree || sequentialFixed || marketplaceOrder'));
    // El encuadre ya no usa un alto supuesto para la solicitud.
    expect(src, isNot(contains('EdgeInsets.fromLTRB(34, 94, 34, 340)')));
    expect(src, isNot(contains('EdgeInsets.fromLTRB(34,94,34,340)')));
  });
}
