import 'package:expressdelivery/driver_request_card.dart';
import 'package:expressdelivery/driver_service_card.dart';
import 'package:expressdelivery/driver_service_sheets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

/// Servicio en curso del conductor (maqueta, pantalla 3).
void main() {
  Future<void> phone(WidgetTester t, Size size) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
  }

  Widget card({
    bool navigating = false,
    VoidCallback? onPrimary,
    VoidCallback? onCall,
  }) =>
      DriverServiceCard(
        avatar: const DriverServiceAvatar(initial: 'C'),
        title: 'Esperando al pasajero',
        subtitle: 'Camila R.',
        price: r'$ 1.500',
        notes: const [
          DriverRequestNote(
              icon: Icons.timer_rounded,
              text: 'Al pasajero le quedan 4:30 para abordar.'),
        ],
        toPickup: true,
        pointLabel: 'Recogida',
        pointAddress: '18 de Septiembre con Sotomayor',
        actions: [
          DriverServiceAction(
              icon: Icons.navigation_rounded, label: 'Waze', onTap: () {}),
          DriverServiceAction(
              icon: Icons.phone_rounded, label: 'Llamar', onTap: onCall ?? () {}),
        ],
        help: 'Pide al pasajero el PIN de 4 dígitos antes de iniciar el viaje.',
        from: '18 de Septiembre con Sotomayor',
        to: 'Vivar con Serrano',
        primaryLabel: 'Iniciar viaje',
        onPrimary: onPrimary ?? () {},
        navigating: navigating,
        navSummary: '2 min (300 m)',
        onExitNavigation: () {},
      );

  Widget host(Widget child, {double text = 1, double max = 540}) => MaterialApp(
        builder: (context, w) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(text)),
          child: w!,
        ),
        home: Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: max),
              child: child,
            ),
          ),
        ),
      );

  for (final (size, text) in [
    (const Size(390, 844), 1.0),
    (const Size(320, 568), 1.0),
    (const Size(360, 640), 1.6),
  ]) {
    testWidgets('el botón principal siempre se ve (${size.width}, letra $text)',
        (t) async {
      await phone(t, size);
      var taps = 0;
      await t.pumpWidget(host(card(onPrimary: () => taps++),
          text: text, max: size.height * .64));
      expect(t.takeException(), isNull);
      // La dirección a la que va está sin tener que desplegar.
      expect(find.text('18 de Septiembre con Sotomayor'), findsWidgets);
      await t.tap(find.text('Iniciar viaje'));
      expect(taps, 1);
    });
  }

  testWidgets('se abre al tocar y al arrastrar, y se cierra', (t) async {
    await phone(t, const Size(390, 844));
    await t.pumpWidget(host(card()));
    final closed = t.getSize(find.byType(DriverServiceCard)).height;
    await t.tap(find.textContaining('Desliza'));
    await t.pumpAndSettle();
    expect(t.getSize(find.byType(DriverServiceCard)).height,
        greaterThan(closed + 40));
    expect(find.text('Desliza hacia abajo para ocultar'), findsOneWidget);
    await t.drag(find.text('Esperando al pasajero'), const Offset(0, 200));
    await t.pumpAndSettle();
    expect(t.getSize(find.byType(DriverServiceCard)).height, closed);
  });

  testWidgets('navegando queda corta: tiempo, Salir y el paso', (t) async {
    await phone(t, const Size(390, 844));
    await t.pumpWidget(host(card(navigating: true)));
    expect(find.text('2 min (300 m)'), findsOneWidget);
    expect(find.text('Salir'), findsOneWidget);
    expect(find.text('Iniciar viaje'), findsOneWidget);
    expect(find.text('Waze'), findsNothing);
  });

  test('la ruta no queda bajo la tarjeta ni bajo los botones del mapa', () {
    const screen = Size(390, 844);
    const route = [
      LatLng(-20.2208, -70.1490),
      LatLng(-20.2193, -70.1520),
      LatLng(-20.2140, -70.1460),
    ];
    for (final rotation in [0.0, -35.0, 140.0]) {
      final camera = MapCamera(
        crs: const Epsg3857(),
        center: route.first,
        zoom: 14,
        rotation: rotation,
        nonRotatedSize: screen,
      );
      for (final height in [220.0, 330.0, 420.0]) {
        final fitted = driverRouteFit(
          points: route,
          viewport: screen,
          safeArea: const EdgeInsets.only(top: 40, bottom: 20),
          cardHeight: height,
          topInset: 64,
          rightInset: 78,
          gap: 76,
        )!
            .fit(camera);
        for (final p in route) {
          final at = fitted.latLngToScreenOffset(p);
          expect(at.dy, lessThanOrEqualTo(844 - 20 - 12 - height - 75));
          expect(at.dy, greaterThanOrEqualTo(104));
          expect(at.dx, inInclusiveRange(37, 390 - 77));
        }
      }
    }
  });

  Future<void> open(WidgetTester t, void Function(BuildContext) show) async {
    await phone(t, const Size(390, 844));
    await t.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
              onPressed: () => show(context), child: const Text('abrir')),
        ),
      ),
    ));
    await t.tap(find.text('abrir'));
    await t.pumpAndSettle();
  }

  testWidgets('el código se escribe con el teclado de la hoja', (t) async {
    String? code;
    await open(
      t,
      (context) => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (_) => SingleChildScrollView(
          child: DriverCodeForm(
            title: 'PIN de abordaje',
            message: 'Pide al pasajero su PIN de 4 dígitos.',
            length: 4,
            okLabel: 'Iniciar viaje',
            incompleteError: 'El PIN debe tener 4 dígitos.',
            onDone: (value) => code = value,
            onCancel: () {},
          ),
        ),
      ),
    );
    for (final digit in ['4', '8', '9']) {
      await t.tap(find.text(digit).last);
      await t.pump();
    }
    await t.tap(find.byIcon(Icons.backspace_outlined));
    await t.pump();
    await t.tap(find.text('Iniciar viaje'));
    await t.pump();
    expect(find.text('El PIN debe tener 4 dígitos.'), findsOneWidget);
    expect(code, isNull);
    for (final digit in ['2', '6', '7']) {
      await t.tap(find.text(digit).last);
      await t.pump();
    }
    await t.tap(find.text('Iniciar viaje'));
    await t.pump();
    expect(code, '4826');
  });

  testWidgets('cancelar sin motivo queda a nombre del conductor', (t) async {
    String? reason;
    await open(t, (context) async {
      reason = await showDriverCancelReason(context, 'envío');
    });
    expect(find.text('Cancelar envío'), findsOneWidget);
    await t.tap(find.text('Cancelar ahora'));
    await t.pumpAndSettle();
    expect(reason, 'Cancelado por el conductor');
  });

  testWidgets('si la calificación falla, avisa y no se cierra', (t) async {
    var fail = true;
    bool? saved;
    await open(t, (context) async {
      saved = await showDriverRatingSheet(
        context,
        title: 'Califica al pasajero',
        submit: (score, comment) async {
          expect(score, 4);
          return fail ? 'No se pudo guardar' : null;
        },
      );
    });
    await t.tap(find.byTooltip('4 estrellas'));
    await t.pump();
    await t.tap(find.text('Enviar calificación'));
    await t.pumpAndSettle();
    expect(find.text('No se pudo guardar'), findsOneWidget);
    fail = false;
    await t.tap(find.text('Enviar calificación'));
    await t.pumpAndSettle();
    expect(saved, isTrue);
  });
}
