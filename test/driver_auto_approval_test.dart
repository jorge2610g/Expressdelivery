import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  const fn = 'supabase/functions/driver-auto-approval-run';
  final sql = File('supabase/migrations/20261207020000_driver_auto_approval.sql').readAsStringSync();
  final sqlFix = File('supabase/migrations/20261207021000_driver_auto_approval_fix_evaluate.sql').readAsStringSync();
  final edge = File('$fn/index.ts').readAsStringSync();
  final review = File('supabase/functions/document-review-run/index.ts').readAsStringSync();

  group('base de datos', () {
    test('los dos interruptores nacen apagados', () {
      expect(sql, contains('auto_approval_shadow_enabled boolean not null default false'));
      expect(sql, contains('auto_approval_real_enabled boolean not null default false'));
    });

    test('el modo real exige la sombra encendida', () {
      expect(sql, contains('trg_app_settings_auto_approval_modes'));
      expect(sql, contains('new.auto_approval_real_enabled := false'));
    });

    test('las funciones nuevas solo las ejecuta el servidor o el panel con rol', () {
      for (final f in [
        'document_review_set_names_v1(uuid, text[])',
        'driver_auto_approval_face_reserve_v1(uuid)',
        'driver_auto_approval_apply_v1(uuid, uuid)',
        'driver_auto_approval_evaluate_v1(uuid, boolean)',
        'driver_auto_approval_candidates_v1(integer)',
      ]) {
        expect(sql, contains('revoke all on function public.$f from public, anon, authenticated'), reason: f);
        expect(sql, contains('grant execute on function public.$f to service_role'), reason: f);
      }
      expect(sql, contains('grant execute on function public.admin_auto_approval_overview_v1(text, integer) to authenticated'));
      expect(sql, contains('grant execute on function public.admin_driver_auto_approval_badge_v1(uuid) to authenticated'));
      expect(sql, isNot(contains('to anon')));
    });

    test('nunca rechaza: las decisiones solo son aprobar o revisión manual', () {
      expect(sql, contains("decision in ('would_approve', 'manual_review', 'approved')"));
      expect(sql, isNot(contains("approval_status = 'rejected'")));
    });

    test('Producción respeta doc_review_production_enabled y la Prueba es obligatoria', () {
      expect(sql, contains('driver_auto_approval_access_v1'));
      expect(sql, contains("'preview'"));
    });

    test('la corrección de evaluar es idempotente', () {
      expect(sqlFix, contains("v_existing.decision = v_decision and v_existing.reasons = v_reasons"));
    });

    test('solo se guardan huellas de nombre, no el nombre', () {
      expect(sql, contains('name_token_hashes text[]'));
      expect(sql, contains("h ~ '^[0-9a-f]{64}\$'"));
    });
  });

  group('función de borde', () {
    test('exige sesión y no devuelve puntajes a quien no es administrador', () {
      expect(edge, contains("'unauthorized'"));
      expect(edge, contains('401'));
      expect(edge, contains('document_review_admin_ok_v1'));
      expect(edge, contains('if (!isAdmin) return json({ ok: true });'));
    });

    test('cualquier duda o fallo de Luxand deja revisión manual, no aprueba', () {
      expect(edge, contains('p_face_unavailable: !ok'));
      expect(edge, contains('driver_auto_approval_face_reserve_v1'));
      expect(edge, contains('LUXAND_API_TOKEN'));
    });

    test('sin cara local se prueba con la foto entera y no se guardan fotos', () {
      expect(edge, isNot(contains('if (docFace === false)')));
      expect(edge, contains('foto entera'));
      expect(edge, isNot(contains('console.')));
      expect(edge, isNot(contains('.upload(')));
      expect(edge, isNot(contains('createSignedUrl')));
    });

    test('copias idénticas del recorte facial', () {
      for (final f in ['face_crop.ts', 'face_geometry.mjs', 'face_detector.mjs']) {
        expect(File('$fn/$f').readAsStringSync(),
            File('supabase/functions/luxand-face-check/$f').readAsStringSync(), reason: f);
      }
    });

    test('el lector de documentos guarda huellas del nombre y pide la decisión', () {
      expect(review, contains('document_review_set_names_v1'));
      expect(review, contains('driver-auto-approval-run'));
      expect(review, isNot(contains('console.')));
    });
  });
}
