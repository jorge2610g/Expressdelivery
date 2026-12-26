import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  String read(String name) =>
      File('supabase/migrations/$name').readAsStringSync();
  final sql = read('20261231140000_adicionales_barrios_y_demanda.sql');
  final seed = read('20261231150000_barrios_prueba_iquique.sql');

  String body(String name) {
    final start = sql.indexOf(RegExp('function public\\.$name\\('));
    expect(start, greaterThanOrEqualTo(0), reason: name);
    final open = sql.indexOf(RegExp(r'as \$(function)?\$'), start);
    final end = sql.indexOf(
      RegExp(r'\$(function)?\$;'),
      sql.indexOf('\n', open),
    );
    return sql.substring(start, end);
  }

  test(
    'no toca Producción: se detiene si hay horarios y solo borra Prueba',
    () {
      expect(sql, contains("where channel = 'production') then"));
      for (final delete in RegExp(
        r'delete from [^;]+;',
      ).allMatches(sql.substring(0, sql.indexOf('create table')))) {
        expect(delete[0], contains("channel = 'preview'"));
      }
      expect(sql, isNot(contains('feature_switch_scoped_keys_v1')));
      expect(sql, isNot(contains('insert into public.feature_switch_scopes')));
    },
  );

  test('tablas cerradas y un solo adicional abierto por barrio', () {
    for (final table in [
      'driver_zone_extra_places',
      'driver_zone_extra_demand_events',
    ]) {
      expect(sql, contains('alter table public.$table enable row level'));
    }
    expect(
      sql,
      contains('(channel, zone_id, place_id) where ended_at is null'),
    );
  });

  test('paga el mayor, con topes separados y también a los ofertados', () {
    final quote = body('driver_zone_extra_quote_v1');
    expect(quote, isNot(contains('pricing_mode')));
    expect(quote, contains('v_dem > v_sched'));
    expect(quote, isNot(contains('v_sched + v_dem')));
    expect(quote, contains('v_spent_sched + v_sched > s.daily_cap'));
    expect(quote, contains("->>'daily_cap')::numeric then"));
    expect(quote, contains("interval '5 minutes'"));
    expect(body('driver_zone_extra_on_trip_v1'), contains('q.source'));
  });

  test('la demanda cuenta pasajeros distintos y conductores libres', () {
    final tick = body('driver_zone_extra_demand_tick_v1');
    expect(tick, contains('distinct on (q.passenger_id)'));
    expect(tick, contains("interval '3 minutes'"));
    expect(tick, contains("t.status not in ('completed','cancelled')"));
    expect(tick, contains("'[LOADTEST:%'"));
    expect(tick, contains('pg_try_advisory_xact_lock'));
    expect(tick, contains('exception when others then'));
    expect(sql, contains("cron.unschedule('driver-zone-extra-demand')"));
    expect(
      sql,
      contains("cron.schedule('driver-zone-extra-demand', '* * * * *'"),
    );
    expect(
      body('driver_zone_extra_heat_v1'),
      contains('distinct on (passenger_id)'),
    );
    // El mapa de calor de siempre (Producción) no se toca aquí.
    expect(sql, isNot(contains('function public.my_driver_heat_glow_v1')));
  });

  test('el conductor no recibe cantidades y el panel es solo super_admin', () {
    final mine = body('my_driver_zone_extras_v1');
    expect(mine, isNot(contains("'passengers'")));
    expect(mine, isNot(contains("'drivers'")));
    for (final key in ["'places'", "'polygon'", "'heat'", "'source'"]) {
      expect(mine, contains(key));
    }
    for (final f in [
      'admin_zone_extras_get_v1',
      'admin_zone_extras_save_v1',
      'admin_zone_extras_demand_v1',
      'admin_zone_extras_demand_stop_v1',
    ]) {
      expect(body(f), contains("<> 'super_admin'"));
    }
    for (final f in [
      'driver_zone_extra_demand_tick_v1()',
      'driver_zone_extra_heat_v1(uuid,text)',
      'driver_zone_extra_quote_v1(uuid,uuid,boolean)',
    ]) {
      expect(
        sql,
        contains(
          'revoke all on function public.$f from public, anon, authenticated;',
        ),
      );
    }
  });

  test(
    'barrios de ejemplo: solo Prueba en Iquique, 11 y dentro del límite',
    () {
      expect(seed, isNot(contains("'production'")));
      expect(seed, contains("z.zone_key = 'iquique'"));
      final polygons = RegExp(
        r"\((\d+), '([^']+)', '(\[\[.*?\]\])'\)",
      ).allMatches(seed).toList();
      expect(polygons.length, 11);
      for (final m in polygons) {
        final points = jsonDecode(m[3]!) as List;
        expect(points.length, inInclusiveRange(3, 400), reason: m[2]);
        expect(points.first, isNot(points.last), reason: m[2]);
      }
      expect(seed, contains('1020, 1140'));
    },
  );

  test('interruptor por barrio: apagado no paga, conserva el monto', () {
    final one = read('20261231170000_adicionales_interruptor_por_barrio.sql');
    expect(one, contains('active boolean not null default true'));
    // Si un fragmento no aparece una sola vez, la migración se detiene.
    expect(one, contains('No se encontró una sola vez'));
    for (final m in RegExp(
      r"\('(\w+)\([^']*\)',\s+\$a\$([\s\S]*?)\$a\$",
    ).allMatches(one)) {
      expect(m[2]!.allMatches(body(m[1]!)).length, 1, reason: m[1]);
    }
    final set = one.substring(one.indexOf('admin_zone_extras_place_set_v1'));
    expect(set, contains("<> 'super_admin'"));
    expect(set, contains('from public, anon;'));
    expect(set, contains("end_reason = 'admin'"));
    expect(set, isNot(contains('delete from')));
    // Guardar no puede encender un barrio apagado.
    expect(body('admin_zone_extras_save_v1'), isNot(contains('active')));
  });
}
