import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  const dir = 'supabase/functions/document-read-pilot';
  final edge = File('$dir/index.ts').readAsStringSync();
  final logic = File('$dir/document_logic.mjs').readAsStringSync();
  final sql = File(
    'supabase/migrations/20261206230000_document_read_pilot.sql',
  ).readAsStringSync();
  final page = File('lib/driver_permissions_page.dart').readAsStringSync();

  test('la lógica pura pasa sus pruebas con node', () async {
    final r = await Process.run('node', [
      '--test',
      'test/document_read_logic.test.mjs',
    ]);
    expect(r.exitCode, 0, reason: '${r.stdout}\n${r.stderr}');
  });

  test('la función rechaza Producción, reserva antes de leer y no registra nada', () {
    expect(edge, contains('face_pilot_access_v1'));
    expect(
      edge.indexOf('face_pilot_access_v1'),
      lessThan(edge.indexOf("Deno.env.get('GEMINI_API_KEY')")),
    );
    expect(
      edge.indexOf('document_read_reserve_v1'),
      lessThan(edge.indexOf('callGemini(geminiKey')),
    );
    expect(edge, contains("fail('not_configured', 503)"));
    expect(edge, contains('x-goog-api-key'));
    expect(edge, isNot(contains('key=')));
    expect(edge, isNot(contains('console.')));
    expect(edge, isNot(contains('.upload(')));
    expect(edge, isNot(contains('driver_documents')));
    expect(edge, contains('face_pilot_stored_admin_ok_v1'));
    expect(edge, contains('temperature: 0'));
    expect(edge, contains('responseSchema'));
  });

  test('los datos legibles solo van a quien probó con su propia cuenta', () {
    expect(edge, contains('own && d.is_identity_document'));
    expect(edge, contains('imageB64 !== null) return fail'));
    final finish = edge.substring(edge.indexOf("p_result: {\n      status: 'done'"));
    final payload = finish.substring(0, finish.indexOf('});'));
    for (final secret in [
      'd.number,',
      'd.surnames',
      'd.given_names',
      'd.birth_date',
      'd.expiry_date',
    ]) {
      expect(payload, isNot(contains(secret)), reason: secret);
    }
  });

  test('el número solo se guarda como huella HMAC y sin secreto no hay hash', () {
    expect(logic, contains("name: 'HMAC'"));
    expect(logic, contains('if (!pepper || !core) return null'));
    expect(logic, isNot(contains("'SHA-256', ")));
    expect(edge, contains("Deno.env.get('DOCUMENT_HASH_PEPPER')"));
  });

  test('la migración: sin interruptor nuevo, RLS cerrada, funciones con search_path fijo', () {
    expect(sql, isNot(contains('app_feature_switch_keys_v1')));
    expect(sql, isNot(contains('luxand_face_pilot_enabled boolean')));
    expect(sql, isNot(contains('on public.driver_documents')));
    expect(sql, isNot(RegExp(r'(insert into|update|delete from) public\.driver_documents')));
    expect(sql, contains('enable row level security'));
    expect(
      sql,
      contains(
        'revoke all on public.document_read_pilot_results from public, anon, authenticated',
      ),
    );
    expect(sql, contains('luxand_pilot_doc_read_max_per_user_day'));
    expect(sql, contains('luxand_pilot_doc_read_monthly_cap'));
    expect(sql, contains("hashtext('document_read_pilot_reserve')"));
    expect(sql, contains('face_pilot_access_v1(p_driver)'));
    expect(sql, contains('count(distinct d.driver_id)'));
    expect(sql, contains('d.driver_id <> v_driver'));
    expect(
      RegExp(r'security definer set search_path to').allMatches(sql).length,
      greaterThanOrEqualTo(4),
    );
    for (final fn in [
      'document_read_reserve_v1(uuid, uuid, text)',
      'document_read_finish_v1(uuid, jsonb)',
      'document_number_keys_v1(text, text)',
    ]) {
      expect(sql, contains('revoke all on function public.$fn from public, anon, authenticated'));
      expect(sql, contains('grant execute on function public.$fn to service_role'));
    }
  });

  test('la tarjeta del conductor tiene las mismas condiciones que la prueba facial', () {
    final i = page.indexOf('if (facePilotVisible(');
    expect(i, greaterThan(0));
    expect(page.substring(i), contains('DocumentReadCard()'));
  });
}
