import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  const fnA = 'supabase/functions/luxand-face-check';
  const fnB = 'supabase/functions/luxand-stored-photos-check';
  final selfieEdge = File('$fnA/index.ts').readAsStringSync();
  final storedEdge = File('$fnB/index.ts').readAsStringSync();
  final crop = File('$fnA/face_crop.ts').readAsStringSync();
  final sql1 = File(
    'supabase/migrations/20261206210000_luxand_document_face_crop.sql',
  ).readAsStringSync();
  final sql2 = File(
    'supabase/migrations/20261206220000_luxand_reserve_back_to_actual_calls.sql',
  ).readAsStringSync();

  test('las dos funciones usan la misma copia del recorte', () {
    for (final f in ['face_crop.ts', 'face_geometry.mjs', 'face_detector.mjs']) {
      expect(
        File('$fnA/$f').readAsStringSync(),
        File('$fnB/$f').readAsStringSync(),
        reason: f,
      );
    }
  });

  test('el recorte es local: sin llamadas extra a Luxand y sin guardar nada', () {
    expect(crop, isNot(contains('/photo/detect')));
    expect(crop, contains('imagescript@1.3.0'));
    expect(crop, contains('tracking@1.1.3'));
    expect(crop, contains('0.4'));
    for (final src in [crop, selfieEdge, storedEdge]) {
      expect(src, isNot(contains('console.')));
      expect(src, isNot(contains('.upload(')));
      expect(src, isNot(contains('createSignedUrl')));
      expect(src, isNot(contains('/photo/detect')));
    }
  });

  test('el detector local va después de la reserva y antes de la similitud', () {
    expect(
      selfieEdge.indexOf('face_pilot_reserve_v1'),
      lessThan(selfieEdge.indexOf('findDocumentFace(prepared')),
    );
    expect(
      selfieEdge.indexOf('findDocumentFace(prepared'),
      lessThan(selfieEdge.indexOf('/photo/similarity')),
    );
    expect(
      storedEdge.indexOf('face_pilot_reserve_stored_v1'),
      lessThan(storedEdge.indexOf('findDocumentFace(prepared')),
    );
    expect(
      storedEdge.indexOf('findDocumentFace(prepared'),
      lessThan(storedEdge.indexOf('/photo/similarity`')),
    );
    expect(selfieEdge, contains("'no_face_in_document'"));
    expect(selfieEdge, contains('document_auto_cropped'));
    expect(storedEdge, contains('document_face_found'));
    expect(storedEdge, contains('calls++'));
  });

  test('las migraciones guardan el recorte y devuelven la reserva real', () {
    for (final sql in [sql1, sql2]) {
      expect(sql, isNot(contains('app_feature_switch_keys_v1')));
      expect(sql, isNot(contains('luxand_face_pilot_enabled boolean')));
      expect(sql, contains('pg_advisory_xact_lock'));
    }
    for (final t in [
      'document_face_found boolean',
      'document_auto_cropped boolean',
      'r.document_auto_cropped',
    ]) {
      expect(sql1, contains(t), reason: t);
    }
    for (final t in [
      'v_used + 2 >',
      'v_used + 1 >',
      'revoke all on function public.face_pilot_reserve_v1(uuid) from public, anon, authenticated',
      'revoke all on function public.face_pilot_reserve_stored_v1(uuid, uuid) from public, anon, authenticated',
    ]) {
      expect(sql2, contains(t), reason: t);
    }
  });

  test('pruebas del recorte y del detector (Node, si está instalado)', () async {
    ProcessResult probe;
    try {
      probe = await Process.run('node', ['--version']);
    } catch (_) {
      markTestSkipped('Node no está instalado');
      return;
    }
    if (probe.exitCode != 0) {
      markTestSkipped('Node no está instalado');
      return;
    }
    final r = await Process.run('node', [
      '--test',
      '$fnA/face_geometry.test.mjs',
    ]);
    expect(r.exitCode, 0, reason: '${r.stdout}\n${r.stderr}');
  });

  test('el recorte prueba varios tamaños y las 4 funciones usan la misma copia', () {
    expect(crop, contains('SCALE_PASSES'));
    expect(crop, contains('side: 560'));
    for (final fn in ['passenger-identity-run', 'driver-auto-approval-run']) {
      for (final f in ['face_crop.ts', 'face_geometry.mjs', 'face_detector.mjs']) {
        expect(
          File('supabase/functions/$fn/$f').readAsStringSync(),
          File('$fnA/$f').readAsStringSync(),
          reason: '$fn/$f',
        );
      }
    }
  });

  test('el conductor tiene 3 intentos con las fotos antes de la revisión manual', () {
    final sql = File(
      'supabase/migrations/20261208130000_driver_photo_retry_three_attempts.sql',
    ).readAsStringSync();
    expect(sql, contains('v_prior_retries < 3'));
    expect(sql, contains("'face_low_similarity'"));
    expect(sql, contains("'face_no_face_in_document'"));
    expect(sql, isNot(contains('create table')));
  });
}
