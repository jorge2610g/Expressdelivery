import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('un envío a precio fijo se pide y se guarda como precio fijo', () {
    final app = File('lib/video_style_home.dart').readAsStringSync();
    expect(app, contains("pricingMode: _fixedChosen ? 'fixed' : null,"));

    final sql = File(
            'supabase/migrations/20261223190000_envio_precio_fijo.sql')
        .readAsStringSync();
    expect(sql, contains("zs.service_key = 'parcel'"));
    expect(sql, isNot(contains("new.service_mode = 'parcel' or new.zone_id")));
    expect("new.dispatch_style := 'sequential'".allMatches(sql), hasLength(2));
  });

  test('los envíos quedan solo a precio fijo, sin ofertar ni cupones', () {
    final sql = File(
            'supabase/migrations/20261231130000_envios_solo_precio_fijo.sql')
        .readAsStringSync();
    expect(sql, contains("set price_mode = 'fixed'"));
    expect(sql, contains("'parcel', 'parcel_moto', 'parcel_auto', 'parcel_carga'"));
  });
}
