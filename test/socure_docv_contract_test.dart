import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const _migrationPath = 'supabase/migrations/20261221120000_socure_docv.sql';
const _chilePath = 'supabase/migrations/20270105000000_socure_conductores_chile.sql';

void main() {
  String read(String path) => File(path).readAsStringSync();
  late String migration, chile, start, webhook, rules;

  setUpAll(() {
    migration = read(_migrationPath);
    chile = read(_chilePath);
    start = read('supabase/functions/socure-docv-start/index.ts');
    webhook = read('supabase/functions/socure-docv-webhook/index.ts');
    rules = read('supabase/functions/_shared/socure.mjs');
  });

  test('una verificación a medias se retoma antes de pagar otra', () {
    final resume = start.indexOf('reused: true');
    expect(resume, greaterThan(0));
    expect(resume, lessThan(start.indexOf("rpc('socure_docv_reserve_v1'")));
    expect(start, contains("'evaluation_completed'"));
    expect(start, contains('LINK_VALID_MS = 23 * 60 * 60 * 1000'));
  });

  test('la tabla tiene RLS, solo lectura propia y sin escritura de cliente', () {
    expect(migration, contains('enable row level security'));
    expect(migration, contains('for select to authenticated'));
    expect(migration, contains('user_id = auth.uid()'));
    expect(migration, contains('revoke all on public.socure_docv_checks'));
    for (final text in [migration, chile]) {
      expect(text, isNot(contains('for insert')));
      expect(text, isNot(contains('for update to')));
      expect(text, isNot(contains('grant insert')));
      expect(text, isNot(contains('grant update')));
    }
    expect(chile, contains('revoke select on public.socure_docv_checks from authenticated'));
  });

  test('el interruptor se anade y conserva los existentes', () {
    final list = migration.substring(
      migration.indexOf('select array['),
      migration.indexOf(']::text[]'),
    );
    expect(list, contains("'socure_docv_enabled'"));
    final previous = read(
      'supabase/migrations/20261220210000_market_qr_veripagos_prueba_real.sql',
    );
    final prevList = previous.substring(
      previous.indexOf('select array['),
      previous.indexOf(']::text[]'),
    );
    for (final m in RegExp(r"'([a-z_]+)'").allMatches(prevList)) {
      expect(list, contains("'${m.group(1)}'"));
    }
    expect(migration, contains("values ('socure_docv_enabled','preview',true)"));
    expect(migration, isNot(contains("'socure_docv_enabled','production'")));
    // La migración de Chile no crea ni enciende reglas.
    expect(chile, isNot(contains('feature_switch_scopes')));
    expect(chile, isNot(contains('feature_switch_scoped_keys_v1')));
  });

  test('Socure sale en el registro y también al corregir el carnet', () {
    final setup = read('lib/driver_setup.dart');
    expect('_withSocure('.allMatches(setup).length, 3); // definición y dos usos
    final focused = setup.substring(setup.indexOf('Widget _focusedIdentityStep()'),
        setup.indexOf('Widget _focusedProfilePhotoStep()'));
    expect(focused, contains('_withSocure('));
  });

  test('start: la base decide quién puede y no filtra la respuesta', () {
    expect(start, contains("'socure_docv_access_v1'"));
    expect(start, contains("'socure_docv_reserve_v1'"));
    expect(start, contains("country: 'CL'"));
    expect(start, contains("error: 'provider_error'"));
    expect(start, isNot(contains('res.text()')));
    expect(chile, contains("upper(z.country_code) = 'CL'"));
    expect(chile, contains("'socure_docv_enabled', p_user, v_zone"));
    expect(chile, contains("'monthly_cap'"));
  });

  test('webhook: token por entorno y re-consulta la evaluación', () {
    expect(webhook, contains('webhookEnvironments'));
    expect(webhook, contains("request.headers.get('authorization')"));
    expect(webhook, contains("'unauthorized' }, 401"));
    expect(webhook, contains('/api/evaluation/\${encodeURIComponent(evalId)}'));
    expect(webhook, contains("'evaluation_completed'"));
    expect(webhook, contains('allowed.includes(row.environment)'));
    expect(webhook, isNot(contains('payload?.data?.decision')));
    expect(rules, contains('timingSafeEqual(value, expected)'));
    expect(webhook, contains("rpc('socure_docv_finish_v1'"));
    expect(webhook, contains("'document_review_cron_token_ok_v1'"));
    expect(webhook, contains('rutFromReading('));
  });

  test('cuenta en la aprobación automática sin saltarse lo demás', () {
    expect(chile, contains('socure_docv_identity_check_v1(v_idd.id)'));
    expect(chile, contains("d.document_type = ''identity_card''"));
    expect(chile, contains("left(r, 7) = ''socure_''"));
    final run = read('supabase/functions/driver-auto-approval-run/index.ts');
    expect(run, contains('await socureNumber(admin, driverId);'));
    expect(run, contains("'/photo/similarity'"));
    expect(run, contains("'/photo/liveness/v2'"));
  });

  test('ningún secreto literal en migración ni funciones', () {
    for (final text in [migration, chile, start, webhook, rules]) {
      expect(text, isNot(matches(RegExp(r'Bearer [A-Za-z0-9_\-]{16,}'))));
      expect(text, isNot(matches(RegExp(r'eyJ[A-Za-z0-9_\-]{20,}'))));
    }
    expect(rules, contains(r'SOCURE_API_KEY${suffix}'));
  });
}
