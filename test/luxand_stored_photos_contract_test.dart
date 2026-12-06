import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final edge = File(
    'supabase/functions/luxand-stored-photos-check/index.ts',
  ).readAsStringSync();
  final sql = File(
    'supabase/migrations/20261206170000_luxand_stored_photos_compare.sql',
  ).readAsStringSync();

  test('solo hace una llamada de similitud, sin vida, y no registra nada', () {
    expect(edge, contains('/photo/similarity'));
    expect(edge, isNot(contains('/photo/liveness')));
    expect(edge, contains("Deno.env.get('LUXAND_API_TOKEN')"));
    expect(edge, isNot(contains('console.log')));
    expect(edge, isNot(contains('console.error')));
    expect(edge, isNot(contains('.upload(')));
    expect(edge, contains('calls++'));
    expect(edge, contains('findDocumentFace'));
    expect(edge, contains('no_face_detected'));
    expect(edge, contains('face_pilot_stored_admin_ok_v1'));
  });

  test('interruptor y reserva se comprueban antes de leer el secreto y llamar', () {
    expect(
      edge.indexOf('face_pilot_access_v1'),
      lessThan(edge.indexOf("Deno.env.get('LUXAND_API_TOKEN')")),
    );
    expect(
      edge.indexOf('face_pilot_reserve_stored_v1'),
      lessThan(edge.indexOf('/photo/similarity`')),
    );
    expect(
      edge.indexOf('.download('),
      greaterThan(edge.indexOf('face_pilot_reserve_stored_v1')),
    );
  });

  test('la migración no crea interruptor nuevo y reserva solo 1 llamada', () {
    expect(sql, isNot(contains('app_feature_switch_keys_v1')));
    expect(sql, isNot(contains('add column if not exists luxand_')));
    for (final t in [
      "'stored_document_vs_profile'",
      'v_used + 1 >',
      'calls_reserved',
      'face_pilot_access_v1(p_driver)',
      "'same_image'",
      'revoke all on function public.face_pilot_reserve_stored_v1(uuid, uuid) from public, anon, authenticated',
      'grant execute on function public.face_pilot_reserve_stored_v1(uuid, uuid) to service_role',
      'pg_advisory_xact_lock',
    ]) {
      expect(sql, contains(t), reason: t);
    }
    expect(
      sql,
      isNot(
        contains(
          'face_pilot_reserve_stored_v1(uuid, uuid) to authenticated',
        ),
      ),
    );
  });
}
