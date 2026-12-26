import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final sql = File(
    'supabase/migrations/20261231120000_adicionales_cuadritos_pequenos.sql',
  ).readAsStringSync();

  test('el tamaño del cuadrito sale de un solo lugar: 50 m', () {
    expect(sql, contains('select 50::double precision'));
    expect(sql, contains('public.driver_zone_extra_radius_v1()'));
    expect(
      sql,
      contains(
        'revoke all on function public.driver_zone_extra_radius_v1() '
        'from public, anon, authenticated;',
      ),
    );
    for (final f in [
      'driver_zone_extra_cell_v1',
      'my_driver_zone_extras_v1',
      'admin_zone_extras_get_v1',
    ]) {
      expect(sql, contains("'public.$f("));
    }
  });

  test('no borra adicionales de Producción: si los hay, se detiene', () {
    expect(sql, contains("where channel = 'production') then"));
    expect(sql, contains('raise exception'));
    for (final delete in RegExp(r'delete from [^;]+;').allMatches(sql)) {
      expect(delete[0], contains("channel = 'preview'"));
    }
    // La app ya no dibuja cuadritos: lee barrios con su polígono.
    final app = File('lib/driver_zone_extras.dart').readAsStringSync();
    expect(app, contains("raw['places']"));
    expect(app, contains("zone['place_id']"));
    expect(app, isNot(contains("raw['grid']")));
  });
}
