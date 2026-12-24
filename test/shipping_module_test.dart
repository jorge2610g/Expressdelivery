import 'dart:async';

import 'package:expressdelivery/restaurant_shell.dart';
import 'package:expressdelivery/restaurant_ui.dart';
import 'package:expressdelivery/services/express_service.dart';
import 'package:expressdelivery/shipping_data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'shipping_fake.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
        url: 'http://127.0.0.1:1',
        publishableKey: 'x',
        authOptions: const FlutterAuthClientOptions(detectSessionInUri: false));
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
  }

  Future<void> open(WidgetTester tester, FakeShipping fake, RestaurantSection section,
      {Size size = const Size(1440, 2200), String category = 'companies'}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(
      theme: RUi.theme(),
      home: RestaurantPortalShell(
        service: ExpressService(),
        access: const [
          {'merchant_id': 'm1', 'merchant_name': 'Envíos Rápidos Trinidad'}
        ],
        onLogout: () async {},
        debugState: {
          'role': 'owner',
          'merchant': {'category_key': category},
        },
        debugProfile: {...fakeProfile, 'category_key': category},
        debugOrders: const [],
        debugSection: section,
        shipping: fake.deps(),
      ),
    ));
    await settle(tester);
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    // El primero: en el escritorio la tarjeta va antes que el detalle abierto.
    await tester.ensureVisible(finder.first);
    await tester.tap(finder.first);
    await settle(tester);
  }

  Finder field(String label) => find.byWidgetPredicate((w) =>
      w is TextField &&
      (w.decoration?.labelText == label || w.decoration?.hintText == label));

  testWidgets('una empresa ve su menú y nada de restaurante', (tester) async {
    await open(tester, FakeShipping(), RestaurantSection.home);
    for (final t in [
      'Nuevo envío',
      'Mis envíos',
      'Direcciones de recogida',
      'Reportes',
      'Soporte',
      'Tablero de envíos',
    ]) {
      expect(find.text(t), findsWidgets, reason: t);
    }
    for (final t in ['Abierto', 'Cerrado', 'Menú', 'Horarios', 'Solicitar repartidor']) {
      expect(find.text(t), findsNothing, reason: t);
    }
    await close(tester);
  });

  testWidgets('un restaurante no ve nada de envíos', (tester) async {
    final fake = FakeShipping();
    await open(tester, fake, RestaurantSection.profile, category: 'Pollo asado');
    for (final t in ['Nuevo envío', 'Mis envíos', 'Direcciones de recogida', 'Mi empresa']) {
      expect(find.text(t), findsNothing, reason: t);
    }
    expect(fake.calls, isEmpty);
    await close(tester);
  });

  testWidgets('tablero: columnas, línea de estado y un toque abre el seguimiento',
      (tester) async {
    final fake = FakeShipping();
    await open(tester, fake, RestaurantSection.home);
    for (final t in ['Buscando repartidor', 'Por recoger', 'Envíos hoy', 'Ver todos']) {
      expect(find.text(t), findsWidgets, reason: t);
    }
    expect(find.text('Recibió Paula · 11:36'), findsOneWidget);
    expect(find.text('Carlos te espera'), findsNothing);
    expect(find.text('Luis te espera'), findsOneWidget);
    await tap(tester, find.text('#EN-1041'));
    expect(find.text('RECORRIDO'), findsOneWidget);
    expect(find.text('Compartir seguimiento'), findsOneWidget);
    await close(tester);
  });

  testWidgets('tablero: error con reintento', (tester) async {
    final fake = FakeShipping()..failList = StateError('SocketException');
    await open(tester, fake, RestaurantSection.home);
    expect(find.text('Reintentar'), findsOneWidget);
    fake.failList = null;
    await tap(tester, find.text('Reintentar'));
    expect(find.text('Tablero de envíos'), findsOneWidget);
    await close(tester);
  });

  testWidgets('lista: filtros, búsqueda y vacío', (tester) async {
    await open(tester, FakeShipping(), RestaurantSection.shipments);
    for (final t in [
      'Todos · 10',
      'En proceso · 4',
      'Entregados · 5',
      'Cancelados · 1',
      'Sin repartidor · 0'
    ]) {
      expect(find.text(t), findsOneWidget, reason: t);
    }
    await tap(tester, find.text('Cancelados · 1'));
    expect(find.text('MOTIVO'), findsOneWidget);
    expect(find.text('Repetir envío'), findsOneWidget);
    await tap(tester, find.text('Sin repartidor · 0'));
    expect(find.text('No hay envíos con esta búsqueda o este estado.'), findsOneWidget);
    await tap(tester, find.text('Todos · 10'));
    await tester.enterText(field('Nombre, teléfono o número'), 'EN-1038');
    await settle(tester);
    expect(find.text('#EN-1041'), findsNothing);
    expect(find.text('FOTOS DEL ENVÍO'), findsOneWidget);
    await close(tester);
  });

  testWidgets('lista vacía', (tester) async {
    await open(tester, FakeShipping()..empty = true, RestaurantSection.shipments);
    expect(find.text('Todavía no tienes envíos.'), findsOneWidget);
    await close(tester);
  });

  testWidgets('seguimiento: acción según la etapa', (tester) async {
    final fake = FakeShipping();
    await open(tester, fake, RestaurantSection.shipments);
    await tap(tester, find.text('#EN-1042'));
    expect(find.text('Cancelar envío'), findsOneWidget);
    expect(find.text('1:24'), findsOneWidget);
    expect(find.text('REPARTIDOR'), findsNothing);
    await tap(tester, find.text('#EN-1040'));
    expect(find.textContaining('hasta el destinatario'), findsOneWidget);
    expect(find.text('En vivo'), findsOneWidget);
    await tap(tester, find.text('#EN-1039'));
    expect(find.text('esperando el paquete'), findsOneWidget);
    await tap(tester, find.text('Compartir seguimiento'));
    expect(find.text('Enviar por WhatsApp'), findsOneWidget);
    expect(find.textContaining('?trip_share=tok123'), findsOneWidget);
    await tap(tester, find.text('Cerrar'));
    await tap(tester, find.text('Chat · 2'));
    await tap(tester, find.text('Espera 5 min'));
    expect(fake.calledWith('send').single['body'], 'Espera 5 min');
    await close(tester);
  });

  for (final size in const [Size(1440, 2200), Size(390, 2600)]) {
    testWidgets('fotos de recogida y entrega a ${size.width.toInt()}', (tester) async {
      final fake = FakeShipping();
      await open(tester, fake, RestaurantSection.shipments, size: size);
      Future<void> see(String code) async {
        if (size.width < 900 && find.byTooltip('Volver').evaluate().isNotEmpty) {
          await tap(tester, find.byTooltip('Volver'));
        }
        final all = find.textContaining('Todos · ');
        if (all.evaluate().isNotEmpty) await tap(tester, all);
        await tap(tester, find.text('#$code'));
      }

      final pickup = find.byKey(const ValueKey('foto-Al recoger'));
      final delivery = find.byKey(const ValueKey('foto-Al entregar'));
      await see('EN-1040'); // en camino
      expect(pickup, findsOneWidget);
      expect(delivery, findsNothing);
      await see('EN-1038'); // entregado: las dos, lado a lado, con hora
      expect(tester.getTopLeft(pickup).dy, tester.getTopLeft(delivery).dy);
      expect(tester.getTopLeft(pickup).dx, lessThan(tester.getTopLeft(delivery).dx));
      expect(find.text('Hoy a las 11:18'), findsOneWidget);
      expect(find.text('Hoy a las 11:36'), findsOneWidget);
      await tap(tester,
          find.bySemanticsLabel('Ver la foto al entregar en grande'));
      expect(find.byType(InteractiveViewer), findsOneWidget);
      await tap(tester, find.byTooltip('Cerrar'));
      await see('EN-1037'); // no pudo tomar la de recogida
      expect(find.text('Sin foto: La cámara no funciona'), findsOneWidget);
      expect(delivery, findsOneWidget);
      await see('EN-1035'); // app anterior: sin hueco
      expect(find.text('FOTOS DEL ENVÍO'), findsNothing);
      await close(tester);
    });
  }

  testWidgets('seguimiento: cancelar mientras se busca', (tester) async {
    final fake = FakeShipping();
    await open(tester, fake, RestaurantSection.shipments);
    await tap(tester, find.text('#EN-1042'));
    await tap(tester, find.text('Cancelar envío'));
    await tap(tester, find.widgetWithText(FilledButton, 'Cancelar envío'));
    expect(fake.calledWith('marketplace_merchant_cancel_courier').single['p_request_id'],
        's1042');
    expect(find.text('Envío cancelado'), findsOneWidget);
    await close(tester);
  });

  testWidgets('seguimiento: sin repartidor ofrece volver a pedir', (tester) async {
    final fake = FakeShipping()..stages[1042] = 'expired';
    await open(tester, fake, RestaurantSection.shipments);
    await tap(tester, find.text('Sin repartidor · 1'));
    await tap(tester, find.text('Volver a pedir'));
    expect(find.text('¿Dónde lo recogemos?'), findsOneWidget);
    expect(find.text('Documentos del contrato'), findsOneWidget);
    await close(tester);
  });

  testWidgets('seguimiento con el mapa en vivo apagado: ruta y horas, sin avisos',
      (tester) async {
    await open(tester, FakeShipping(live: false), RestaurantSection.shipments);
    await tap(tester, find.text('#EN-1040'));
    expect(find.text('En vivo'), findsNothing);
    expect(find.textContaining('disponible'), findsNothing);
    expect(find.text('RECORRIDO'), findsOneWidget);
    await close(tester);
  });

  testWidgets('teléfono: abre el envío en pantalla completa y «Volver»', (tester) async {
    await open(tester, FakeShipping(), RestaurantSection.shipments,
        size: const Size(390, 2400));
    await tap(tester, find.text('#EN-1041'));
    expect(find.text('Envío #EN-1041'), findsOneWidget);
    await tap(tester, find.byTooltip('Volver'));
    expect(find.text('Envío #EN-1041'), findsNothing);
    expect(find.text('En proceso · 4'), findsOneWidget);
    await close(tester);
  });

  Future<void> fillForm(WidgetTester tester) async {
    await tester.enterText(field('Dirección de entrega *'), 'Panamericana');
    await settle(tester);
    await tap(tester, find.widgetWithText(ListTile, 'Av. Panamericana 850, Trinidad'));
    await tester.enterText(field('Nombre de quien recibe *'), 'Sofía Montero');
    await tester.enterText(field('Teléfono de quien recibe *'), '+591 718 33204');
    await tester.enterText(field('Descripción corta *'), 'Repuesto de motor');
  }

  for (final (name, recipient, value, lines) in [
    ('paga la empresa', false, null, ['En la recogida: el envío']),
    ('paga el destinatario', true, null, ['En la entrega: cobra']),
    (
      'empresa y valor del paquete',
      false,
      180,
      ['En la recogida: el envío', 'En la recogida: te paga el paquete', 'En la entrega: cobra']
    ),
    (
      'destinatario y valor del paquete',
      true,
      180,
      ['En la recogida: te paga el paquete', 'En la entrega: cobra']
    ),
  ]) {
    testWidgets('formulario: $name', (tester) async {
      final fake = FakeShipping();
      await open(tester, fake, RestaurantSection.newShipment,
          size: const Size(1440, 2600));
      await fillForm(tester);
      if (recipient) await tap(tester, find.text('Lo paga el destinatario'));
      if (value != null) {
        await tap(tester, find.byType(RSwitch));
        await tester.enterText(field('Valor del paquete (Bs) *'), '$value');
      }
      await settle(tester);
      for (final l in [
        'En la recogida: el envío',
        'En la recogida: te paga el paquete',
        'En la entrega: cobra'
      ]) {
        expect(find.text(l), lines.contains(l) ? findsOneWidget : findsNothing, reason: l);
      }
      expect(find.textContaining('por km'), findsNothing);
      await tap(tester, find.text('Pedir repartidor'));
      final p = fake.calledWith('merchant_shipment_create_v1').single['p'] as Map;
      expect(p['payer'], recipient ? 'recipient' : 'company');
      expect(p['package_value'], value);
      expect(p['origin_id'], 'd0');
      expect(p['client_id'], isNotEmpty);
      expect(p['distance_km'], 2.1);
      expect(p['size'], 'medium');
      await close(tester);
    });
  }

  testWidgets('formulario: faltan datos y doble toque', (tester) async {
    final gate = Completer<void>();
    final fake = FakeShipping()
      ..addresses = [
        {
          'id': null, 'title': 'Mi local', 'address': 'Calle 1', 'lat': -14.83, //
          'lng': -64.9, 'is_default': true,
        }
      ]
      ..holdCreate = gate.future;
    await open(tester, fake, RestaurantSection.newShipment, size: const Size(1440, 2600));
    await tap(tester, find.text('Pedir repartidor'));
    expect(fake.calledWith('merchant_shipment_create_v1'), isEmpty);
    await fillForm(tester);
    await settle(tester);
    await tester.tap(find.text('Pedir repartidor'));
    await tester.pump(const Duration(milliseconds: 20));
    await tester.tap(find.text('Pedir repartidor'), warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 20));
    gate.complete();
    await settle(tester);
    final p = fake.calledWith('merchant_shipment_create_v1').single['p'] as Map;
    // La ubicación de la empresa no es una dirección guardada.
    expect(p.containsKey('origin_id'), isFalse);
    await close(tester);
  });

  testWidgets('direcciones: agregar, editar y eliminar', (tester) async {
    final fake = FakeShipping();
    await open(tester, fake, RestaurantSection.addresses);
    expect(find.text('Principal'), findsOneWidget);
    await tap(tester, find.text('Agregar'));
    await tap(tester, find.text('Guardar'));
    expect(find.text('Escribe el nombre y la dirección.'), findsOneWidget);
    await tester.enterText(field('Nombre (ej. Oficina central)'), 'Depósito');
    await tester.enterText(field('Dirección'), 'Panamericana');
    await settle(tester);
    await tap(tester, find.widgetWithText(ListTile, 'Av. Panamericana 850, Trinidad'));
    await tap(tester, find.text('Guardar'));
    expect(find.text('Depósito'), findsOneWidget);
    await tap(tester, find.byTooltip('Eliminar').last);
    expect(find.text('¿Eliminar «Depósito»?'), findsOneWidget);
    await tap(tester, find.widgetWithText(FilledButton, 'Eliminar'));
    expect(find.text('Depósito'), findsNothing);
    await close(tester);
  });

  testWidgets('reportes y perfil', (tester) async {
    final fake = FakeShipping();
    await open(tester, fake, RestaurantSection.reports);
    for (final t in ['214', '205', 'Bs 1.684', '32 min', '96%']) {
      expect(find.text(t), findsOneWidget, reason: t);
    }
    await close(tester);
    await open(tester, fake, RestaurantSection.profile);
    expect(find.text('Mi empresa'), findsOneWidget);
    expect(find.text('envios@ejemplo.bo'), findsOneWidget);
    await close(tester);
  });

  test('dinero según la zona y archivo de reportes', () {
    expect(shipMoney(1684, 'BOB'), 'Bs 1.684');
    expect(shipMoney(2500, 'CLP'), r'$ 2.500');
    expect(shipmentShareText('Luis Vaca', 'abc'), contains('Hola, Luis Vaca.'));
  });
}
