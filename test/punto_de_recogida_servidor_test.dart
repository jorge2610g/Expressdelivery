import 'dart:io';

import 'package:expressdelivery/location_picker.dart';
import 'package:flutter_test/flutter_test.dart';

String _read(String path) => File(path).readAsStringSync();

void main() {
  test('el punto confirmado lleva tipo y ubicación del teléfono', () {
    const point = ConfirmedPickup(
      label: 'Prat con Bolívar',
      latitude: -20.2,
      longitude: -70.1,
      pointKind: 'corner',
      deviceLatitude: -20.2001,
      deviceLongitude: -70.1001,
    );
    expect(point, isA<PickedLocation>());
    expect(point.pointKind, 'corner');
  });

  test('solo viajes inmediatos desde el GPS mandan la ubicación', () {
    final home = _read('lib/video_style_home.dart');
    expect(home, contains('fromDevice: _pickupFromGps'));
    expect(
      home,
      contains("serviceType == 'delivery' || scheduledFor != null"),
    );
    final picker = _read('lib/location_picker.dart');
    expect(picker, contains("? 'place'"));
  });

  test('el servidor rechaza a más de 250 m y no guarda la ubicación', () {
    final sql = _read(
        'supabase/migrations/20261226040000_punto_de_recogida_cerca.sql');
    expect(sql, contains("in ('corner','mid_block','manual')"));
    expect(sql, contains('new.scheduled_for is null'));
    expect(sql, contains("<>'parcel'"));
    expect(sql, contains('> 0.25'));
    expect(sql, contains('new.pickup_device_latitude:=null;'));
    expect(sql, contains('new.pickup_device_longitude:=null;'));
    expect(
      sql,
      contains(
          'El punto de recogida está muy lejos de ti. Elige uno más cerca.'),
    );
  });

  test('la ubicación al pedir se guarda aparte, sin acceso de la app y 90 días', () {
    final sql = _read('supabase/migrations/20270206000000_mapa_del_viaje.sql');
    expect(sql, contains('> 0.25'));
    expect(sql, contains('new.pickup_device_latitude:=null;'));
    expect(
        sql,
        contains('revoke all on table public.ride_request_device_points '
            'from public, anon, authenticated;'));
    expect(sql, contains('exception when others then null;'));
    expect(sql, contains("interval '90 days'"));
    expect(
        sql,
        contains('revoke all on function '
            'public.admin_service_track_v1(text, uuid) from public, anon;'));
    expect(_read('web/privacy.html'), contains('a los 90 días'));
  });
}
