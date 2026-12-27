import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:expressdelivery/document_review_banner.dart';
import 'package:expressdelivery/document_review_service.dart';

void main() {
  final sql = File('supabase/migrations/20261207010000_document_review_phase2.sql').readAsStringSync();
  final fix = File('supabase/migrations/20261207011000_document_review_phase2_fix.sql').readAsStringSync();
  final edge = File('supabase/functions/document-review-run/index.ts').readAsStringSync();

  test('la licencia de Chile: el vencimiento es la fecha de control', () {
    expect(edge, contains("job.kind === 'driver_license' ? 'license'"));
    expect(edge, contains(r'`${PROMPT}\n${LICENSE_PROMPT}'));
    // El reverso solo se lee en Chile y si el frente no trae la fecha; de él solo salen las fechas.
    expect(edge, contains("d.country === 'CL' && !d.expiry_date && await readBack()"));
    expect(edge, contains("for (const field of ['issue_date', 'expiry_date'])"));
    expect(edge, contains("job.kind === 'identity_card' ? await readBack() : null"));
    expect(edge, contains('calls_spent: calls'));
    expect(edge, contains('expiry_date es la «FECHA DE CONTROL»'));
    expect(edge, contains('issue_date es la «FECHA ÚLTIMO CONTROL»'));
  });

  group('estado neutral del conductor', () {
    test('lee el estado y apaga todo si falta', () {
      final s = DocumentReviewStatus.fromJson({'enabled': true, 'under_review': true, 'blocks_online': true});
      expect(s.enabled && s.underReview && s.blocksOnline, isTrue);
      final off = DocumentReviewStatus.fromJson(null);
      expect(off.enabled || off.underReview || off.blocksOnline, isFalse);
    });

    test('un error al leer el estado no avisa ni bloquea a nadie', () async {
      final s = await loadDocumentReviewStatus(rpc: (_) async => throw StateError('sin red'));
      expect(s.enabled || s.underReview, isFalse);
    });

    test('reconoce el rechazo del servidor al ponerse en línea', () {
      expect(isDocumentReviewPendingError(const PostgrestException(
          message: 'Estamos revisando tus documentos.', hint: 'document_review_pending')), isTrue);
      expect(isDocumentReviewPendingError(StateError('otra cosa')), isFalse);
    });

    test('los textos son neutros: no dicen duplicado ni cuenta', () {
      final all = [documentReviewConsentText, documentReviewPendingTitle, documentReviewPendingText,
        documentReviewOnlineBlockedText].join(' ').toLowerCase();
      expect(all, isNot(contains('duplic')));
      expect(all, isNot(contains('otra cuenta')));
      expect(documentReviewConsentText, 'Leemos tu documento para verificar tu identidad.');
    });

    test('kickDocumentReview llama a la función y traga los errores', () async {
      var calls = 0;
      kickDocumentReview(invoker: (name, body) async {
        calls++;
        expect(name, 'document-review-run');
        throw StateError('falla');
      });
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(calls, 1);
    });
  });

  group('aviso en el perfil', () {
    testWidgets('solo aparece con un caso pendiente y pide leer pendientes', (tester) async {
      var kicks = 0;
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: DocumentReviewBanner(
            statusLoader: () async => const DocumentReviewStatus(enabled: true, underReview: true),
            onKick: () => kicks++,
          ),
        ),
      ));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('document-review-banner')), findsOneWidget);
      expect(find.text('Estamos revisando tus documentos'), findsOneWidget);
      expect(kicks, 1);
    });

    testWidgets('sin caso o apagado no muestra nada', (tester) async {
      var kicks = 0;
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: DocumentReviewBanner(
            statusLoader: () async => const DocumentReviewStatus(),
            onKick: () => kicks++,
          ),
        ),
      ));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('document-review-banner')), findsNothing);
      expect(kicks, 0);
    });
  });

  group('migración', () {
    test('interruptores apagados y Producción sin efecto', () {
      expect(sql, contains('doc_review_shadow_enabled boolean not null default false'));
      expect(sql, contains('doc_review_enforce_enabled boolean not null default false'));
      expect(sql, contains('doc_review_production_enabled boolean not null default false'));
      expect(sql, contains("if v_env = 'preview' then return null; end if;"));
      expect(sql, contains("if v_env = 'production' and coalesce(v_prod, false) then return null; end if;"));
      expect(sql, contains("array['doc_review_shadow_enabled', 'doc_review_enforce_enabled']"));
      // El modo revisión exige el modo sombra.
      expect(sql.indexOf('doc_review_enforced_v1'), greaterThan(0));
      expect(sql, contains('if public.doc_review_access_v1(p_user) is not null then return false; end if;'));
    });

    test('tablas sin acceso de clientes y funciones con search_path fijo', () {
      for (final t in ['document_review_jobs', 'document_review_cases']) {
        expect(sql, contains('alter table public.$t enable row level security;'));
        expect(sql, contains('revoke all on public.$t from public, anon, authenticated;'));
      }
      final defs = RegExp(r'create or replace function public\.\w+[^$]*?\$\$', dotAll: true).allMatches(sql);
      for (final m in defs) {
        final head = m.group(0)!;
        if (head.contains('language sql')) continue;
        expect(head, contains('set search_path to'), reason: head.split('\n').first);
      }
      expect(sql, contains("insert into public.admin_audit_log"));
    });

    test('motivos detectados', () {
      for (final r in ['number_duplicate', 'number_mismatch', 'name_mismatch', 'expired', 'unreadable',
        'not_a_document', 'wrong_document_type']) {
        expect(fix, contains("'$r'"));
      }
      expect(fix, contains('array_append'));
      expect(fix, isNot(contains("v_reasons || '")));
      // Vencido es solo aviso: solo el número repetido marca «bloquea».
      expect(sql, contains("'number_duplicate' = any(p_reasons)"));
    });

    test('solo el número repetido bloquea, y solo la transición fuera de línea a en línea', () {
      expect(sql, contains("create trigger zz_document_review_online_guard"));
      expect(sql, contains('before update of online_status on public.driver_profiles'));
      expect(sql, contains("not in ('online', 'busy')"));
      expect(sql, contains('auth.uid() is not distinct from new.id'));
      expect(sql, contains("a.email like 'sim-%@example.invalid'"));
      expect(sql, contains('public.doc_review_enforced_v1(new.id)'));
      expect(sql, contains("c.status in ('pending', 'rejected') and c.blocks_online"));
      expect(sql, contains("hint = 'document_review_pending'"));
      expect(sql, contains('Estamos revisando tus documentos'));
      final msg = RegExp(r"raise exception '([^']*)'").allMatches(
          sql.substring(sql.indexOf('guard_driver_document_review_online'))).first.group(1)!;
      expect(msg.toLowerCase(), isNot(contains('duplic')));
    });

    test('falla hacia abierto con reintentos limitados y topes de costo', () {
      expect(sql, contains("make_interval(mins => case j.attempts when 1 then 15 else 60 end)"));
      expect(sql, contains("array['unreadable']"));
      expect(sql, contains('doc_review_monthly_cap integer not null default 300'));
      expect(sql, contains('doc_review_max_per_driver_day integer not null default 8'));
      expect(sql, contains('doc_review_max_attempts integer not null default 3'));
      expect(sql, contains("exception when others then\n    null;"));
    });

    test('Producción: el relleno la deja afuera mientras esté apagada', () {
      expect(sql, contains("coalesce(s.doc_review_production_enabled, false)"));
      expect(sql, contains("if d.environment = 'production' and not v_prod_ok then"));
      expect(sql, contains("b.environment = 'preview'")); // el escaneo SQL solo crea casos de Prueba
    });

    test('el panel no muestra nombres ni números completos', () {
      final overview = sql.substring(sql.indexOf('admin_document_review_overview_v1'),
          sql.indexOf('admin_document_review_resolve_v1'));
      expect(overview, isNot(contains('full_name')));
      expect(overview, isNot(contains('number_hmac')));
      expect(overview, contains('right(regexp_replace'));
      expect(overview, contains('v_allow_prod'));
    });
  });

  group('segunda oportunidad con la foto de perfil', () {
    final retry = File('supabase/migrations/20261207080000_auto_approval_photo_retry.sql').readAsStringSync();

    test('solo aplica en modo real, con la prueba facial ya respondida y solo por falta de persona o cara', () {
      expect(retry, contains("'photo_retry'::text"));
      expect(retry, contains("v_decision = 'manual_review' and v_mode = 'real' and v_face.id is not null"));
      expect(retry, contains("v_reasons <@ array['face_unavailable', 'face_not_live']::text[]"));
      // la baja similitud con cara válida NO recibe segunda oportunidad
      expect(retry, isNot(contains("'face_low_similarity'] ")));
      expect(retry, contains("d.decision = 'photo_retry'"));
      expect(retry, contains('d.evidence_signature <> v_sig'));
    });

    test('avisa una sola vez por decisión y sin explicar el motivo', () {
      expect(retry, contains("'driver_photo_retry'"));
      expect(retry, contains("n.metadata->>'decision_id' = v_dec_id::text"));
      expect(retry, contains('Vuelve a cargar tu foto de perfil'));
      expect(retry, contains('Entra a Mis documentos y súbela de nuevo.'));
      expect(retry, isNot(contains('no se vio')));
    });

    test('la foto nueva se revisa sin esperar 10 minutos y despierta el trabajo por minuto', () {
      expect(retry, contains('and q.created_at >= dp.updated_at'));
      expect(retry, contains("d.decision = 'photo_retry' and d.human_outcome is null"));
      expect(retry, contains('revoke all on function public.driver_auto_approval_evaluate_v1(uuid, boolean) from public, anon, authenticated'));
    });
  });

  group('datos leídos para el panel', () {
    final reads = File('supabase/migrations/20261207060000_document_review_read_data.sql').readAsStringSync();

    test('tabla cerrada: sin permisos para anon ni authenticated y sin fotos ni nombres', () {
      expect(reads, contains('alter table public.driver_document_reads enable row level security'));
      expect(reads, contains('revoke all on public.driver_document_reads from public, anon, authenticated'));
      expect(reads, isNot(contains('grant select on public.driver_document_reads')));
      expect(reads, isNot(contains('full_name')));
      expect(reads, isNot(contains('object_path text')));
    });

    test('guardar lo leído es solo del servidor y no pisa lo que ya hay', () {
      expect(reads, contains('grant execute on function public.document_review_save_read_v1(uuid, jsonb) to service_role'));
      expect(reads, contains('revoke all on function public.document_review_save_read_v1(uuid, jsonb) from public, anon, authenticated'));
      expect(reads, contains('if d.expires_at is null and v_expiry is not null and v_expiry >= current_date'));
      expect(reads, contains("nullif(trim(coalesce(license_number, '')), '') is null"));
      expect(reads, contains('kind_mismatch'));
      // el vencimiento nuevo cambia la firma: el trabajo la toma antes para no volver a leer la misma foto
      expect(reads.indexOf('update public.document_review_jobs set signature = v_new_sig'),
          lessThan(reads.indexOf('update public.driver_documents set expires_at')));
      expect(reads, isNot(contains('updated_at =')));
    });

    test('el vencimiento rellenado termina ese día en el país, como los demás (no un día antes)', () {
      final fix = File('supabase/migrations/20261207070000_document_review_save_read_expiry_day.sql').readAsStringSync();
      expect(fix, contains('public.driver_doc_expiration_end('));
      expect(fix, contains('p.country_code'));
      expect(fix, isNot(contains("interval '3 hours'")));
      expect(fix, contains('grant execute on function public.document_review_save_read_v1(uuid, jsonb) to service_role'));
    });

    test('la ficha del panel exige administrador y entorno', () {
      expect(reads, contains('not public.is_admin()'));
      expect(reads, contains('admin_assert_target_environment(p_user_id, p_channel)'));
      expect(reads, contains('revoke all on function public.admin_driver_document_reads_v1(uuid, text) from public, anon'));
    });

    test('la función de borde guarda lo leído antes de cerrar y nunca lo escribe en logs', () {
      expect(edge.indexOf('document_review_save_read_v1'), lessThan(edge.indexOf("'document_review_finish_v1'")));
      expect(edge, contains('readNumberDisplay'));
      expect(edge, isNot(contains('console.')));
    });
  });

  group('función de borde', () {
    test('copias idénticas del código compartido con el piloto', () {
      for (final f in ['document_logic.mjs', 'face_geometry.mjs']) {
        expect(File('supabase/functions/document-review-run/$f').readAsStringSync(),
            File('supabase/functions/document-read-pilot/$f').readAsStringSync(), reason: f);
      }
    });

    test('la lectura de la cola no decodifica las fotos (evita morir por límite de CPU/memoria)', () {
      final prep = File('supabase/functions/document-review-run/reader_images.ts').readAsStringSync();
      expect(edge, isNot(contains('imagescript')));
      expect(edge, isNot(contains('image_prep')));
      expect(prep, isNot(contains('imagescript')));
      expect(prep, isNot(contains('Image.decode')));
      expect(File('supabase/functions/document-review-run/image_prep.ts').existsSync(), isFalse);
      final recovery = File('supabase/migrations/20261207030000_document_review_claim_faster_recovery.sql').readAsStringSync();
      expect(recovery, contains("interval '3 minutes'"));
      expect(recovery, isNot(contains("interval '5 minutes'")));
      expect(recovery, contains("error = 'abandoned'"));
    });

    test('disparo automático: secreto propio en Vault, sin interruptores nuevos y sin apilar llamadas', () {
      final cron = File('supabase/migrations/20261207040000_document_review_automatic_trigger.sql').readAsStringSync();
      expect(cron, contains("'document_review_cron_token'"));
      expect(cron, contains('vault.create_secret'));
      expect(cron, contains("cron.schedule('document-review-auto-trigger', '* * * * *'"));
      expect(cron, contains('net.http_post'));
      expect(cron, contains('doc_review_shadow_enabled'));
      expect(cron, contains('auto_approval_shadow_enabled'));
      expect(cron, contains('auto_approval_real_enabled'));
      expect(cron, contains("return 'in_flight'"));
      expect(cron, contains("return 'idle'"));
      expect(cron, isNot(contains('alter table public.app_settings')));
      expect(cron, isNot(RegExp(r'update\s+public\.app_settings')));
      expect(cron, isNot(RegExp(r'eyJ[A-Za-z0-9_-]{20,}')));
      expect(cron, contains('revoke all on function public.document_review_cron_token_ok_v1'));
      expect(edge, contains('document_review_cron_token_ok_v1'));
      expect(edge, contains('sameSecret'));
      expect(edge, isNot(contains('console.')));
    });

    test('solo toca la cola, no guarda fotos ni datos legibles y no escribe logs', () {
      expect(edge, contains('document_review_claim_v1'));
      expect(edge, contains('document_review_finish_v1'));
      expect(edge, contains('document_review_fail_v1'));
      expect(edge, isNot(contains('console.')));
      expect(edge, isNot(contains('.upload(')));
      expect(edge, isNot(contains('driver_documents')));
      expect(edge, isNot(contains('key=')));
      expect(edge, contains('x-goog-api-key'));
      final finish = edge.substring(edge.indexOf("'document_review_finish_v1'"));
      final payload = finish.substring(0, finish.indexOf('});'));
      for (final secret in ['d.number,', 'd.surnames', 'd.given_names', 'd.birth_date', 'd.complement']) {
        expect(payload, isNot(contains(secret)));
      }
    });

    test('falla hacia abierto: cualquier error reintenta y nunca lanza', () {
      expect(edge, contains("fail('unexpected_error')"));
      expect(edge, contains("`reader_http_\${g.status}`"));
      expect(edge, contains("'reader_timeout'"));
    });

    test('solo administradores centrales procesan trabajos de otros', () {
      expect(edge, contains("document_review_admin_ok_v1"));
      expect(edge, contains('limit = 1;'));
      expect(edge.indexOf('document_review_admin_ok_v1'),
          lessThan(edge.indexOf("rpc('document_review_claim_v1'")));
    });

    test('el piloto de la Fase 1 no cambió', () {
      final pilot = File('supabase/functions/document-read-pilot/index.ts').readAsStringSync();
      expect(pilot, contains('face_pilot_access_v1'));
      expect(pilot, isNot(contains('document_review')));
    });
  });
}
