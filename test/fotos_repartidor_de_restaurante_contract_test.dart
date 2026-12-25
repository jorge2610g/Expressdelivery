import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final sql = File('supabase/migrations/20261227080000_fotos_repartidor_de_restaurante.sql')
      .readAsStringSync();

  String fn(String name) {
    final start = sql.indexOf(RegExp('create or replace function [a-z_.]*\\.$name\\('));
    expect(start, isNonNegative, reason: name);
    final next = sql.indexOf('create or replace function', start + 10);
    return sql.substring(start, next < 0 ? sql.length : next);
  }

  test('el repartidor de un restaurante puede guardar sus fotos', () {
    final body = fn('driver_shipment_photo_v1');
    expect(body, contains("r.service_mode = 'parcel') then"));
    expect(body, isNot(contains('merchant_courier')));
    expect(body, contains('to authenticated;'));
  });

  test('el local de restaurante solo lee la de entrega; la empresa, las dos', () {
    final body = fn('shipment_photo_readable_v1');
    expect(body, contains('cr.payer is not null'));
    expect(body, contains(
        'r.merchant_courier and r.merchant_shipment is null and sp.delivery_path = p_path'));
    expect(body, contains('shipment_photo_admin_ok_internal'));
    final list = fn('marketplace_merchant_courier_requests');
    expect(list, contains("'delivery_photo'"));
    expect(list, contains("'expires_at', r.expires_at"));
    expect(list, contains("= 'completed'"));
    expect(list, isNot(contains('pickup')));
    expect(list, contains('perform public.marketplace_portal_role(p_merchant_id, p_channel);'));
  });

  test('el cliente ve la de entrega por su enlace y el panel no miente', () {
    final share = fn('get_shared_trip_impl');
    expect(share, contains("jsonb_build_object('has_proof', true"));
    expect(share, isNot(contains('not coalesce(v_row.merchant_courier')));
    expect(share, contains('l.revoked_at is null'));
    expect(share, contains('v_row.expires_at <= now()'));
    final admin = fn('admin_shipment_photos_v1');
    expect(admin, contains('if sp.ride_request_id is null'));
    expect(admin, contains("r.status in ('cancelled', 'expired')"));
    expect(admin, contains('shipment_photo_admin_ok_internal'));
  });
}
