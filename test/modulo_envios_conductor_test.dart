import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:expressdelivery/delivery_photo_card.dart';
import 'package:expressdelivery/driver_service_sheets.dart';
import 'package:expressdelivery/driver_shipment_proof.dart';
import 'package:expressdelivery/merchant_courier_cash.dart';
import 'package:expressdelivery/public_trip_share_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

String money(double v) => 'Bs ${v.toStringAsFixed(0)}';

/// Como lo guarda `merchant_shipment_create_v1`: C = 11 y, si hay, V = 180.
Map<String, dynamic> ride(String payer, double? value) {
  final collect = (value ?? 0) + (payer == 'recipient' ? 11 : 0);
  return {
    'merchant_courier': true,
    'merchant_service_type': collect > 0 ? 'collect' : 'deliver_only',
    'merchant_order_amount': collect > 0 ? collect - 11 : null,
    'proposed_fare': 11,
    'created_at': '2026-12-24T20:00:00Z',
    'parcel_sender_name': 'Carla Suárez',
    'parcel_sender_phone': '+591 71245890',
    'parcel_details': 'ENVÍO DE EMPRESA EN-1001\nEl paquete estará listo en 15 min',
    'merchant_shipment': {
      'payer': payer,
      'package_value': value,
      'description': 'Documentos',
      'size': 'small',
      'reference': 'Portón verde',
      'notes': 'Tocar dos veces',
    },
  };
}

void main() {
  const cases = [
    (
      'company',
      null,
      'La empresa te paga Bs 11 al recoger. No cobres al destinatario.',
      'La empresa te paga Bs 11 al recoger. No cobres al destinatario.',
      'La empresa ya te pagó el envío. No cobres al destinatario.',
      0.0,
    ),
    (
      'recipient',
      null,
      'No hay pagos al recoger. Al entregar cobras Bs 11 al destinatario.',
      'No hay pagos al recoger. Al entregar cobras Bs 11 al destinatario.',
      'Cobra Bs 11 al destinatario.',
      11.0,
    ),
    (
      'company',
      180.0,
      'Al recoger la empresa te paga Bs 11 y tú le pagas Bs 180 del paquete. Al entregar cobras Bs 180.',
      'Al recoger la empresa te paga Bs 11 y tú le pagas Bs 180 del paquete. Al entregar cobras Bs 180.',
      'Cobra Bs 180 al destinatario.',
      180.0,
    ),
    (
      'recipient',
      180.0,
      'Adelantas Bs 180 del paquete a la empresa al recoger. Al entregar cobras Bs 191.',
      'Paga Bs 180 del paquete a la empresa al recoger. Al entregar cobras Bs 191.',
      'Cobra Bs 191 al destinatario.',
      191.0,
    ),
  ];

  for (final (payer, value, offer, pickup, delivery, total) in cases) {
    test('dinero: paga $payer, paquete ${value ?? 'sin valor'}', () {
      final r = ride(payer, value);
      expect(merchantCourierOfferText(r, money), offer);
      expect(merchantCourierTripText(r, money, toPickup: true), pickup);
      expect(merchantCourierTripText(r, money, toPickup: false), delivery);
      final cash = MerchantCourierCash.fromRide(r)!;
      expect(cash.total, total);
      expect(cash.fee, 11, reason: 'la ganancia es siempre el envío');

      // Una app vieja solo lee el tipo y el monto del pedido: mismo total a cobrar.
      final old = MerchantCourierCash.fromRide({...r}..remove('merchant_shipment'))!;
      expect(old.total, total);
      // Y lo que entrega en la recogida (neto) coincide: V - lo que le paga la empresa.
      if (old.isCollect) expect(old.order, (value ?? 0) - cash.companyPays);
    });
  }

  test('datos del envío para el conductor', () {
    final r = ride('company', null);
    expect(merchantShipmentSender(r), 'Recoge de Carla Suárez · +591 71245890');
    expect(merchantShipmentParcel(r), 'Documentos · Sobre');
    expect(merchantShipmentReference(r), 'Portón verde');
    expect(merchantCourierNote(r), 'Tocar dos veces');
    expect(merchantCourierReadyAt(r)!.toUtc(), DateTime.utc(2026, 12, 24, 20, 15));
    final local = {...r}..remove('merchant_shipment');
    expect(merchantShipmentSender(local), isNull);
    expect(merchantShipmentParcel(local), isNull);
  });

  Future<ShipmentPhotoResult> capture({
    required Future<int?> Function() take,
    Future<void> Function(int)? save,
    List<String>? skipped,
    List<String?> choices = const [],
    Future<bool?> Function(int)? review,
    List<bool> retries = const [],
  }) {
    var c = 0, r = 0;
    return captureShipmentPhoto<int>(
      take: take,
      review: review ?? (_) async => true,
      save: save ?? (_) async {},
      skip: (reason) async => skipped?.add(reason),
      noPhoto: () async => choices[c++],
      retryUpload: () async => retries[r++],
    );
  }

  test('foto: sin cámara se elige un motivo y se sigue', () async {
    final skipped = <String>[];
    var takes = 0;
    final result = await capture(
      take: () async => ++takes == 1 ? null : throw StateError('sin cámara'),
      skipped: skipped,
      choices: ['', 'La cámara no funciona'],
    );
    expect(result.proceed, isTrue);
    expect(takes, 2);
    expect(skipped, ['La cámara no funciona']);
  });

  test('foto: «Cerrar» no avanza ni guarda motivo', () async {
    final skipped = <String>[];
    final result = await capture(take: () async => null, skipped: skipped, choices: [null]);
    expect(result.proceed, isFalse);
    expect(skipped, isEmpty);
  });

  test('foto: sin red reintenta la misma y no traba el envío', () async {
    var takes = 0, sends = 0, reviews = 0;
    final skipped = <String>[];
    final result = await capture(
      take: () async => ++takes,
      review: (_) async => ++reviews > 0,
      save: (photo) async {
        expect(photo, 1);
        if (++sends < 3) throw StateError('sin red');
      },
      skipped: skipped,
      retries: [true, false],
    );
    expect(result.proceed, isTrue);
    expect(takes, 1);
    expect(reviews, 1, reason: 'reintentar el envío no repite la revisión');
    expect(skipped, ['No hay señal']);
    await retryShipmentPhoto(result.sendLater!, waits: const [Duration.zero]);
    expect(sends, 3);
    expect(reviews, 1);
  });

  test('revisión: «Usar esta foto» la guarda una sola vez', () async {
    var takes = 0;
    final saved = <int>[], seen = <int>[];
    final result = await capture(
      take: () async => ++takes,
      review: (photo) async {
        expect(saved, isEmpty, reason: 'nada se envía antes de verla');
        seen.add(photo);
        return true;
      },
      save: (photo) async => saved.add(photo),
    );
    expect(result.proceed, isTrue);
    expect(seen, [1]);
    expect(saved, [1]);
  });

  test('revisión: «Quitar y tomar otra» guarda la segunda y nunca la primera', () async {
    var takes = 0;
    final saved = <int>[], seen = <int>[];
    final result = await capture(
      take: () async => ++takes,
      review: (photo) async {
        seen.add(photo);
        return photo == 2;
      },
      save: (photo) async => saved.add(photo),
    );
    expect(result.proceed, isTrue);
    expect(seen, [1, 2]);
    expect(saved, [2]);
  });

  test('revisión: cancelar o fallar la segunda cámara vuelve a la primera', () async {
    for (final fails in [false, true]) {
      var takes = 0;
      final saved = <int>[], seen = <int>[];
      final result = await capture(
        take: () async {
          if (++takes == 1) return 1;
          if (fails) throw StateError('sin cámara');
          return null;
        },
        review: (photo) async {
          seen.add(photo);
          return seen.length > 1;
        },
        save: (photo) async => saved.add(photo),
      );
      expect(result.proceed, isTrue);
      expect(takes, 2);
      expect(seen, [1, 1]);
      expect(saved, [1]);
    }
  });

  test('revisión: cerrar no guarda ni avanza', () async {
    final skipped = <String>[];
    var saves = 0;
    final result = await capture(
      take: () async => 1,
      review: (_) async => null,
      save: (_) async => saves++,
      skipped: skipped,
    );
    expect(result.proceed, isFalse);
    expect(result.sendLater, isNull);
    expect(saves, 0);
    expect(skipped, isEmpty);
  });

  for (final brightness in Brightness.values) {
    testWidgets('hoja de revisión en 320x568 con letra grande (${brightness.name})',
        (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      // Foto vertical, como la de la cámara.
      final photo = (await tester.runAsync(() async {
        final recorder = ui.PictureRecorder();
        Canvas(recorder).drawColor(const Color(0xFF8899AA), BlendMode.src);
        final image = await recorder.endRecording().toImage(1200, 1600);
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        return data!.buffer.asUint8List();
      }))!;
      late BuildContext context;
      await tester.pumpWidget(MaterialApp(
        theme: ThemeData(brightness: brightness),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(1.3)),
          child: child!,
        ),
        home: Builder(builder: (c) {
          context = c;
          return const Scaffold();
        }),
      ));
      for (final (bytes, label, expected) in [
        (photo, 'Usar esta foto', true),
        (photo, 'Quitar y tomar otra', false),
        (Uint8List.fromList([1, 2, 3]), 'Usar esta foto', true),
      ]) {
        final result = showDriverPhotoReview(context,
            title: 'Revisa la foto de recogida',
            message: 'Comprueba que se vea bien el paquete.',
            photo: bytes);
        await tester.pump();
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('Comprueba que se vea bien el paquete.'), findsOneWidget);
        if (bytes.length > 3) {
          final size = tester.getSize(find.byType(Image));
          expect(size.height, greaterThan(100));
          expect(size.width / size.height, closeTo(.75, .02), reason: 'entera, sin recortar');
        } else {
          expect(find.text('No se puede ver la vista previa de la foto.'), findsOneWidget);
        }
        for (final button in ['Usar esta foto', 'Quitar y tomar otra']) {
          expect(tester.getRect(find.text(button)).bottom, lessThanOrEqualTo(568));
        }
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
        expect(await result, expected);
      }
    });
  }

  test('foto de recogida antes de iniciar y de entrega antes de terminar', () {
    final home = File('lib/video_style_home.dart').readAsStringSync();
    final pickup = home.indexOf('ShipmentPhotoStage.pickup');
    final delivery = home.indexOf('ShipmentPhotoStage.delivery');
    expect(delivery, lessThan(home.indexOf("advanceTrip(trip['id'].toString(), 'completed')")));
    expect(pickup, greaterThan(home.indexOf("title: 'Confirmar recogida'")));
    expect(File('lib/driver_shipment_proof.dart').readAsStringSync(),
        isNot(contains('ImageSource.gallery')));
  });

  test('fotos en todo envío, también en pedidos de restaurante; no en viajes ni fletes', () {
    expect(shipmentNeedsPhotos({'service_mode': 'parcel'}), isTrue);
    expect(shipmentNeedsPhotos({'service_mode': 'parcel', 'merchant_courier': false}), isTrue);
    expect(shipmentNeedsPhotos({'service_mode': 'parcel', 'merchant_courier': true,
      'merchant_service_type': 'collect', 'merchant_shipment': {'payer': 'company'}}), isTrue);
    expect(shipmentNeedsPhotos({'service_mode': 'parcel', 'merchant_courier': true,
      'merchant_service_type': 'collect'}), isTrue);
    expect(shipmentNeedsPhotos({'service_mode': 'ride'}), isFalse);
    expect(shipmentNeedsPhotos({'service_mode': 'freight'}), isFalse);
    expect(shipmentNeedsPhotos(null), isFalse);
  });

  testWidgets('pasajero: foto de la entrega, y sin foto no deja hueco', (tester) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Column(children: [
      DeliveryPhotoCard(key: const ValueKey('none'), load: () async => null),
      DeliveryPhotoCard(load: () async => (url: 'https://x.invalid/a.jpg', at: DateTime(2026, 12, 24, 11, 36))),
    ]))));
    await tester.pumpAndSettle();
    tester.takeException();
    expect(tester.getSize(find.byKey(const ValueKey('none'))).height, 0);
    expect(find.text('Foto de la entrega · 11:36'), findsOneWidget);
  });

  test('la notificación dice lo mismo que la app en los cuatro casos', () {
    final fn = File('supabase/functions/express-push-dispatch/index.ts').readAsStringSync();
    for (final part in [
      'merchant_order_amount,merchant_shipment"',
      '" al recoger. No cobres al destinatario."',
      '"Al recoger la empresa te paga "',
      '"No hay pagos al recoger. Al entregar cobras "',
      '" del paquete a la empresa al recoger. "',
    ]) {
      expect(fn, contains(part));
    }
  });

  Future<void> share(WidgetTester tester, Map<String, dynamic> state) async {
    tester.view.physicalSize = const Size(360, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
        home: PublicTripSharePage(token: 'ab' * 32, debugState: state)));
    await tester.pump(const Duration(milliseconds: 100));
  }

  const shared = {
    'ok': true,
    'kind': 'courier',
    'shipment': true,
    'merchant_name': 'Envíos Beni',
    'recipient_name': 'María Suárez',
    'driver_name': 'Carlos P.',
    'vehicle': {'color': 'Roja', 'brand': 'Honda', 'plate': '4821 KTR'},
    'destination': {'address': 'Calle La Paz 330'},
    'currency': 'BOB',
  };

  testWidgets('seguimiento de un envío: empresa, repartidor y lo que se paga', (tester) async {
    await share(tester, {...shared, 'active': true, 'status': 'in_progress', 'collect_amount': 191});
    expect(find.text('Envío de Envíos Beni'), findsOneWidget);
    expect(find.text('Tu paquete va en camino'), findsOneWidget);
    expect(find.text('Repartidor: Carlos P.'), findsOneWidget);
    expect(find.text('Al recibir pagas'), findsOneWidget);
    expect(find.textContaining('191'), findsOneWidget);
    expect(find.textContaining(RegExp('pedido|viaje', caseSensitive: false)), findsNothing);
  });

  testWidgets('entregado: quién recibió y sin cobro pendiente', (tester) async {
    await share(tester, {
      ...shared,
      'active': false,
      'status': 'completed',
      'delivered_at': '2026-12-24T18:00:00Z',
      'collect_amount': 191,
    });
    expect(find.text('Tu paquete fue entregado'), findsOneWidget);
    expect(find.textContaining('Recibió María Suárez'), findsOneWidget);
    expect(find.text('Al recibir pagas'), findsNothing);
  });

  testWidgets('envío pedido en la app: el enlace avisa la entrega al terminar', (tester) async {
    await share(tester, {'ok': true, 'active': false, 'reason': 'ended', 'status': 'completed', 'has_proof': true});
    expect(find.text('El paquete fue entregado'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await share(tester, {'ok': true, 'active': false, 'reason': 'ended', 'status': 'completed'});
    expect(find.text('Este viaje ya terminó'), findsOneWidget);
  });
}
