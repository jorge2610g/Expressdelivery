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
}
