import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const _migrationPath = 'supabase/migrations/20261221120000_socure_docv.sql';

void main() {
  late String migration;
  late String start;
  late String webhook;

  setUpAll(() {
    migration = File(_migrationPath).readAsStringSync();
    start = File('supabase/functions/socure-docv-start/index.ts')
        .readAsStringSync();
    webhook = File('supabase/functions/socure-docv-webhook/index.ts')
        .readAsStringSync();
  });

  test('la tabla tiene RLS, solo lectura propia y sin escritura de cliente', () {
    expect(migration, contains('enable row level security'));
    expect(migration, contains('for select to authenticated'));
    expect(migration, contains('user_id = auth.uid()'));
    expect(migration, contains('revoke all on public.socure_docv_checks'));
    expect(migration, isNot(contains('for insert')));
    expect(migration, isNot(contains('for update')));
    expect(migration, isNot(contains('grant insert')));
    expect(migration, isNot(contains('grant update')));
  });

  test('el interruptor se anade y conserva los existentes', () {
    final list = migration.substring(
      migration.indexOf('select array['),
      migration.indexOf(']::text[]'),
    );
    expect(list, contains("'socure_docv_enabled'"));
    final previous = File(
      'supabase/migrations/20261220210000_market_qr_veripagos_prueba_real.sql',
    ).readAsStringSync();
    final prevList = previous.substring(
      previous.indexOf('select array['),
      previous.indexOf(']::text[]'),
    );
    for (final m in RegExp(r"'([a-z_]+)'").allMatches(prevList)) {
      expect(list, contains("'${m.group(1)}'"));
    }
    expect(
      migration,
      contains(
        "values ('socure_docv_enabled','preview',true)",
      ),
    );
    expect(migration, isNot(contains("'socure_docv_enabled','production'")));
  });

  test('start exige el interruptor, valida redirect y no filtra la respuesta', () {
    expect(start, contains("'feature_switch_enabled_v1'"));
    expect(start, contains("'socure_docv_enabled'"));
    expect(start, contains("'feature_off' }, 403"));
    expect(start, contains('isAllowedRedirect'));
    expect(start, contains('expressviajes.online'));
    expect(start, contains('PENDING_REUSE_MS = 30 * 60 * 1000'));
    expect(start, contains("error: 'provider_error'"));
    expect(start, isNot(contains('res.text()),')));
  });

  test('start acepta document_country solo de la lista permitida', () {
    expect(start, contains('document_country'));
    expect(start, contains("['BO', 'CL', 'PE', 'AR']"));
    expect(start, contains("error: 'invalid_country'"));
    expect(start, contains('pickCountry'));
    expect(start, contains('requestedCountry ? { data: null }'));
  });

  test('webhook exige token en tiempo constante y re-consulta la evaluacion', () {
    expect(webhook, contains('SOCURE_WEBHOOK_TOKEN'));
    expect(webhook, contains('timingSafeEqual(bearer, expected)'));
    expect(webhook, contains("request.headers.get('authorization')"));
    expect(webhook, contains("'unauthorized' }, 401"));
    expect(webhook, contains('/api/evaluation/\${encodeURIComponent(evalId)}'));
    expect(webhook, contains("'evaluation_completed'"));
    expect(webhook, contains('evaluation?.decision'));
    expect(webhook, isNot(contains('payload?.data?.decision')));
  });

  test('ningun secreto literal en migracion ni funciones', () {
    for (final text in [migration, start, webhook]) {
      expect(text, isNot(matches(RegExp(r'Bearer [A-Za-z0-9_\-]{16,}'))));
      expect(text, isNot(matches(RegExp(r'eyJ[A-Za-z0-9_\-]{20,}'))));
    }
    expect(start, contains("Deno.env.get('SOCURE_API_KEY')"));
    expect(webhook, contains("Deno.env.get('SOCURE_API_KEY')"));
  });
}
