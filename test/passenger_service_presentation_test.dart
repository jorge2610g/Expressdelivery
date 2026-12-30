import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:expressdelivery/passenger_service_presentation.dart';

void main() {
  test('Envíos only appears in card row when the zone enables it', () {
    final original = <Map<String, dynamic>>[
      {'service_key': 'express', 'name': 'Express', 'enabled': true},
      {'service_key': 'motorcycle', 'name': 'Mototaxi', 'enabled': true},
    ];
    final off = expressPassengerServiceCards(original, parcelAvailable: false);
    expect(off.map((s) => s['service_key']), ['express', 'motorcycle']);
    final on = expressPassengerServiceCards(original, parcelAvailable: true);
    expect(on.map((s) => s['service_key']),
        ['express', 'motorcycle', 'parcel']);
    expect(on.last['name'], 'Envíos');
    expect(on.last['enabled'], isTrue);
    expect(original, hasLength(2)); // Never mutate the real service catalog.
  });

  test('Parcel selection is UI-only and restores actual Taxi service card', () {
    expect(expressSelectedPassengerServiceKey('ride', 'express'), 'express');
    expect(expressSelectedPassengerServiceKey('delivery', 'express'), 'parcel');
    expect(expressSelectedPassengerServiceKey('ride', 'motorcycle'), 'motorcycle');
  });

  test('Parcel services retain Taxi card widget with distinct names', () {
    expect(expressParcelVehicleCards.map((s) => s['service_key']),
        ['moto', 'auto', 'carga']);
    expect(expressParcelVehicleCards.map((s) => s['name']),
        ['Moto', 'Auto', 'Carga']);
    expect(expressParcelVehicleCards.every(
        (s) => s['passenger_visible'] == true), isTrue);
    expect(expressSelectedPassengerServiceKey('ride', 'express'), 'express');
  });

  test('demand label is "Demanda xN" with a dot decimal, never empty', () {
    // Formato autorizado por el propietario: palabra fija, multiplicador real.
    expect(expressDemandMultiplierBadge(1), 'Demanda x1');
    expect(expressDemandMultiplierBadge(1.0), 'Demanda x1');
    expect(expressDemandMultiplierBadge(1.5), 'Demanda x1.5');
    expect(expressDemandMultiplierBadge(2), 'Demanda x2');
    expect(expressDemandMultiplierBadge(2.0), 'Demanda x2');
    expect(expressDemandMultiplierBadge(2.5), 'Demanda x2.5');
    expect(expressDemandMultiplierBadge(3), 'Demanda x3');
    expect(expressDemandMultiplierBadge(3.5), 'Demanda x3.5');
    expect(expressDemandMultiplierBadge(4.25), 'Demanda x4.25');
    expect(expressDemandMultiplierBadge(10), 'Demanda x10');
    expect(expressDemandMultiplierBadge(.9), 'Demanda x0.9');
    expect(expressDemandMultiplierBadge(null), 'Demanda x1');
    expect(expressDemandMultiplierBadge(double.nan), 'Demanda x1');
    expect(expressDemandMultiplierBadge(0), 'Demanda x1');
  });

  test('una ciudad con solo Envíos acepta el envío y no el viaje', () {
    bool takes({required bool parcel, bool on = true, String? category}) =>
        passengerZoneTakesRequest(
          parcel: parcel,
          parcelAvailable: on,
          rideServices: const [],
          category: category,
        );
    expect(takes(parcel: true), isTrue);
    expect(takes(parcel: true, category: 'motorcycle'), isTrue);
    expect(takes(parcel: true, on: false), isFalse);
    expect(takes(parcel: false), isFalse);
    expect(takes(parcel: false, category: 'motorcycle'), isFalse);
  });

  test('un viaje exige que su categoría siga disponible', () {
    bool ride(String category) => passengerZoneTakesRequest(
          parcel: false,
          parcelAvailable: true,
          rideServices: const [
            {'service_key': 'motorcycle'},
            {'service_key': 'motorcycle_comfort', 'coming_soon': true},
          ],
          category: category,
        );
    expect(ride('motorcycle'), isTrue);
    expect(ride('motorcycle_comfort'), isFalse);
    expect(ride('economy'), isFalse);
  });

  test('publicar: el envío mira Envíos y el viaje mira su categoría', () {
    bool allows(bool parcel, Object? services) => passengerZoneAllowsPublishing(
          parcel: parcel,
          services: services,
          category: 'motorcycle',
        );
    Map<String, dynamic> row(String key, {bool on = true}) =>
        {'service_key': key, 'enabled': on, 'passenger_visible': true};

    // Envíos activo sin ningún viaje en la zona.
    expect(allows(true, [row('parcel')]), isTrue);
    expect(allows(true, const []), isFalse);
    expect(allows(true, null), isFalse);
    expect(allows(true, [row('parcel', on: false), row('motorcycle')]), isFalse);
    // Los viajes siguen igual.
    expect(allows(false, const []), isFalse);
    expect(allows(false, [row('parcel')]), isFalse);
    expect(allows(false, [row('motorcycle')]), isTrue);
    expect(allows(false, [row('motorcycle', on: false)]), isFalse);
  });

  test('servicio y pantalla usan la misma lectura de Envíos', () {
    final service = File('lib/services/express_service.dart').readAsStringSync();
    final start = service.indexOf('createRideRequest({');
    final body =
        service.substring(start, service.indexOf('cancelRideRequest(', start));
    expect(body, contains('passengerZoneAllowsPublishing('));
    expect(body, contains("parcel: serviceMode == 'parcel'"));
    // No debe volver a buscar la categoría de viaje por su cuenta.
    expect(body, isNot(contains("['service_key']")));
    expect(File('lib/video_style_home.dart').readAsStringSync(),
        contains('passengerParcelAvailable(rows)'));
  });

  group('remitente de Envíos con los datos de la cuenta', () {
    const account = <String, dynamic>{
      'full_name': ' Ana Soto ',
      'phone': '+56912345678',
    };
    ({String name, String phone})? fill(Map<String, dynamic>? data,
            {bool nameTouched = false, bool phoneTouched = false}) =>
        parcelSenderPrefill(
          account: data,
          nameTouched: nameTouched,
          phoneTouched: phoneTouched,
        );

    test('rellena los campos vacíos', () {
      expect(fill(account), (name: 'Ana Soto', phone: '+56912345678'));
    });

    test('no pisa ni mezcla si ya usó cualquiera de los dos', () {
      expect(fill(account, nameTouched: true), isNull);
      expect(fill(account, phoneTouched: true), isNull);
      expect(fill(account, nameTouched: true, phoneTouched: true), isNull);
    });

    test('un dato que falta queda vacío', () {
      expect(fill({'full_name': 'Ana Soto', 'phone': null}),
          (name: 'Ana Soto', phone: ''));
      expect(fill({'phone': '71234567'}), (name: '', phone: '71234567'));
      expect(fill(null), isNull);
    });
  });
}
