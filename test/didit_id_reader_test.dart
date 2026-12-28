import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final fn = File('supabase/functions/document-review-run/index.ts').readAsStringSync();
  final sql = File('supabase/migrations/20261209010000_didit_id_reader_switch.sql').readAsStringSync();

  test('Gemini lee primero; Didit solo con su interruptor y en emergencia', () {
    final urgent = File('supabase/migrations/20270130000000_didit_solo_emergencia.sql').readAsStringSync();
    // Un carnet dudoso vuelve al conductor; Didit entra tras dos repeticiones (una vez) o si Gemini no responde.
    expect(fn, contains("admin.rpc('didit_emergency_v1', { p_job: job.job_id, p_technical: technical })"));
    expect(fn, contains('if (urgent !== true) return null;'));
    expect(fn.indexOf("'didit_emergency_v1'"), lessThan(fn.indexOf('await fetch(DIDIT_URL')));
    expect(fn, contains('d?.is_identity_document === false ? null : await readWithDidit('));
    expect(urgent, contains("d.decision = 'document_retry'"));
    expect(urgent, contains('>= 2'));
    expect(urgent, contains('return j.attempts >= coalesce(v_max, 3);'));
    expect(urgent, contains('from public, anon, authenticated;'));
    expect(fn, contains("p_key: 'didit_id_reader_enabled'"));
    expect(fn, contains("Deno.env.get('DIDIT_API_KEY')"));
    expect(
      fn,
      contains(
        "if (job.kind === 'identity_card' && (look?.odd || needsSecondReader(d, job.typed_number ?? null))) {",
      ),
    );
    expect(
      fn.indexOf('await callGemini(geminiKey'),
      lessThan(fn.indexOf('await readWithDidit(')),
    );
    // Didit busca también foto de pantalla, copia impresa y foto cambiada.
    expect(fn, contains("form.append('perform_document_liveness', 'true');"));
    // Si Didit no responde queda lo que leyó Gemini; sin ninguna lectura, se reintenta.
    expect(fn, contains('if (second) {'));
    expect(
      fn,
      contains("if (!d) return await fail(geminiError ?? 'bad_model_output', calls);"),
    );
    // El tope mensual cuenta los trabajos por este nombre de modelo.
    expect(fn, contains("readerModel = 'didit-id-verification';"));
  });

  test('sin aprobación de Didit la confianza queda baja (revisión manual)', () {
    expect(fn, contains("iv.status === 'Approved'"));
    expect(fn, contains('ok ? 0.95 : 0.5'));
  });

  test('el interruptor es por alcance: Prueba encendido, Producción apagado', () {
    expect(sql, contains("'didit_id_reader_enabled'"));
    expect(sql, contains("('didit_id_reader_enabled', 'preview', true)"));
    expect(sql, contains("('didit_id_reader_enabled', 'production', false)"));
  });

  test('tope mensual: al llegar a US\$9 queda solo Gemini y nunca se arriesga el tope', () {
    final cap = File('supabase/migrations/20261209190000_didit_monthly_cap.sql').readAsStringSync();
    expect(cap, contains('didit_monthly_cap_usd numeric(8,2) not null default 9.00'));
    expect(cap, contains("where j.model = 'didit-id-verification'"));
    expect(cap, contains('grant execute on function public.didit_month_usage_v1() to service_role'));
    expect(cap, isNot(contains('feature_switch_scoped_keys_v1')));
    expect(fn, contains("admin.rpc('didit_month_usage_v1')"));
    expect(fn, contains('if (usageError || usage?.within_budget !== true) return null;'));
    // La comprobación va después del interruptor y antes de llamar a Didit.
    expect(fn.indexOf("p_key: 'didit_id_reader_enabled'"), lessThan(fn.indexOf("didit_month_usage_v1")));
    expect(fn.indexOf("didit_month_usage_v1"), lessThan(fn.indexOf('await fetch(DIDIT_URL')));
  });

  test('carnet con aspecto raro: no se aprueba y se le pide otra vez al conductor', () {
    final look = File('supabase/migrations/20270124000000_carnet_aspecto_raro.sql').readAsStringSync();
    // Si no se pudo mirar el aspecto, no se da por bueno.
    expect(fn, contains(": { odd: true, reasons: ['sin_comprobar'] };"));
    expect(fn, contains('look_odd: odd,'));
    expect(look, contains("array_append(v_reasons, 'odd_look')"));
    expect(look, contains("v_pref || '_odd_look'"));
    expect(fn, contains("return await fail('look_unavailable', calls);"));
    final fix = File('supabase/migrations/20270125000000_conductor_corrige_antes_que_revision.sql').readAsStringSync();
    expect(fix, contains(r"b$, 'photo_quality')$b$"));
    expect(fix, contains("when r ~ '_odd_look\$' then 'No se ve como un carnet oficial."));
  });

  test('número mal escrito: el conductor lo corrige sin otra foto y se vuelve a leer', () {
    final fix = File('supabase/migrations/20270125000000_conductor_corrige_antes_que_revision.sql').readAsStringSync();
    expect(fix, contains('{"fix":"number"}'));
    expect(fix, contains('before update on public.driver_documents'));
    expect(fix, contains("= 'BO')) then return 0; end if;")); // Producción en Bolivia
    // La duplicada y la imagen repetida siguen yendo a una persona.
    expect(fix, isNot(contains('_number_duplicate')));
  });

  test('carnet repetido: solo se permite entre dos cuentas de Prueba', () {
    final sql = File('supabase/migrations/20270129000000_carnet_repetido_entre_pruebas.sql').readAsStringSync();
    expect(sql, contains("feature_switch_env_v1(p_a) = 'preview' and public.feature_switch_env_v1(p_b) = 'preview'"));
    expect(sql, contains('and not public.both_test_accounts_v1('));
  });
}
