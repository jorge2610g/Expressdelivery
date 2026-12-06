import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final edge = File(
    'supabase/functions/luxand-face-check/index.ts',
  ).readAsStringSync();
  final sql = File(
    'supabase/migrations/20261206150000_luxand_face_pilot.sql',
  ).readAsStringSync();

  test('la función lee el token solo del secreto y no guarda fotos', () {
    expect(edge, contains("Deno.env.get('LUXAND_API_TOKEN')"));
    expect(edge, contains("fail('not_configured', 503)"));
    expect(edge, isNot(contains('storage')));
    expect(edge, isNot(contains('console.log')));
    expect(edge, isNot(contains('console.error')));
    expect(RegExp(r'[0-9a-f]{32}').hasMatch(edge), isFalse);
  });

  test('llama a los endpoints de Luxand desde el servidor', () {
    for (final t in [
      'https://api.luxand.cloud',
      '/photo/liveness/v2',
      '/photo/similarity',
      "'photo'",
      "'face1'",
      "'face2'",
      'headers: { token }',
      'bytes[0] === 0xff',
      'monthly_cap',
      'daily_limit',
      'too_soon',
      "'manual_review'",
    ]) {
      expect(edge, contains(t), reason: t);
    }
    // El interruptor se comprueba antes de leer el secreto o llamar a Luxand.
    expect(
      edge.indexOf('face_pilot_access_v1'),
      lessThan(edge.indexOf("Deno.env.get('LUXAND_API_TOKEN')")),
    );
    expect(
      edge.indexOf('face_pilot_reserve_v1'),
      lessThan(edge.indexOf('await callLuxand(token')),
    );
  });

  test('la migración deja el interruptor apagado y la tabla cerrada', () {
    for (final t in [
      'luxand_face_pilot_enabled boolean not null default false',
      'luxand_pilot_monthly_call_cap integer not null default 90',
      'luxand_pilot_liveness_min numeric not null default 0.5',
      'enable row level security',
      'revoke all on public.face_pilot_results from public, anon, authenticated',
      "environment into v_env",
      "'preview'",
      'pg_advisory_xact_lock',
      'set search_path to',
      'revoke all on function public.face_pilot_reserve_v1(uuid) from public, anon, authenticated',
      'grant execute on function public.face_pilot_reserve_v1(uuid) to service_role',
      'admin_face_pilot_results_v1',
      "'luxand_face_pilot_enabled'",
    ]) {
      expect(sql, contains(t), reason: t);
    }
    expect(
      sql,
      isNot(
        contains(
          'grant execute on function public.face_pilot_reserve_v1(uuid) to authenticated',
        ),
      ),
    );
  });
}
