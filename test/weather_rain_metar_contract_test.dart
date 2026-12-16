import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final migration = File(
    'supabase/migrations/20261216001000_weather_rain_metar_trinidad.sql',
  ).readAsStringSync();
  final fn = File('supabase/functions/weather-rain/index.ts').readAsStringSync();

  test('la lluvia usa el METAR del aeropuerto de Trinidad, no el pronóstico', () {
    expect(migration, contains('ids=SLTR'));
    expect(fn, isNot(contains('api.met.no')));
    expect(fn, contains('weather_status'));
  });

  test('sin reporte reciente del aeropuerto el aviso se apaga solo', () {
    expect(migration, contains("interval '75 minutes'"));
    expect(migration, contains('sin_reporte_reciente'));
    expect(fn, contains('MAX_AGE_MS'));
  });

  test('cada lectura queda en el registro para revisar el aviso', () {
    expect(migration, contains('create table if not exists public.weather_rain_log'));
    expect(migration, contains('insert into public.weather_rain_log'));
    expect(migration, contains("cron.schedule('weather-metar-trinidad'"));
  });

  test('las funciones internas no se exponen a clientes', () {
    expect(
      migration,
      contains('revoke all on function public.weather_metar_tick_v1() from public, anon, authenticated'),
    );
  });
}
