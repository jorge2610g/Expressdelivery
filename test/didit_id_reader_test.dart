import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final fn = File('supabase/functions/document-review-run/index.ts').readAsStringSync();
  final sql = File('supabase/migrations/20261209010000_didit_id_reader_switch.sql').readAsStringSync();

  test('el lector Didit solo corre con su interruptor y cae a Gemini si falla', () {
    expect(fn, contains("p_key: 'didit_id_reader_enabled'"));
    expect(fn, contains("Deno.env.get('DIDIT_API_KEY')"));
    expect(fn, contains('let d: any = await readWithDidit('));
    expect(fn, contains('if (!d) {'));
    expect(fn, contains('callGemini(geminiKey'));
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

  test('tope mensual: al llegar a US\$9 lee Gemini y nunca se arriesga el tope', () {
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
}
