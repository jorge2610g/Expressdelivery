import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final edge = File(
    'supabase/functions/whatsapp-verify/index.ts',
  ).readAsStringSync();
  final support = File(
    'supabase/migrations/20261206140000_whatsapp_verification_server_support.sql',
  ).readAsStringSync();
  final enforcement = File(
    'supabase/migrations/20261206141000_whatsapp_verification_server_enforcement.sql',
  ).readAsStringSync();

  test('la función de borde cubre cambio de número y límites de costo', () {
    for (final token in [
      "'send_change'",
      "'confirm_change'",
      'phone_in_use',
      'invalid_phone',
      'phone_daily_limit',
      'user_daily_limit',
      'global_daily_limit',
      'confirm_fail',
      'whatsapp_verify_max_per_phone_day',
      'whatsapp_verify_max_global_day',
      // Verificación apagada: no se envía nada a Meta.
      'verification_off',
      'feature_switch_enabled_v1',
      r'[1-9][0-9]{7,14}',
    ]) {
      expect(edge, contains(token), reason: token);
    }
    // El teléfono y la verificación se escriben juntos, solo al confirmar.
    expect(edge, contains('whatsapp_verified_phone: phone, updated_at: stamp'));
  });

  test('cada país propio sale por su número', () {
    expect(edge, contains(r'/^591[0-9]{8}$/'));
    expect(edge, contains('1582254808296363'));
    expect(edge, contains(r'/^56[0-9]{9}$/'));
    expect(edge, contains('1254852494386527'));
  });

  test(
    'la parte A no crea interruptores y cierra el cambio directo de teléfono',
    () {
      expect(support, contains('users_lock_phone_change'));
      expect(support, contains("current_user = 'authenticated'"));
      expect(support, contains('whatsapp_verification_account_v1'));
      expect(
        support,
        isNot(contains('app_feature_switch_keys_v1')),
        reason: 'no se crean interruptores nuevos',
      );
      expect(
        RegExp(r'_enabled\s+boolean').hasMatch(support),
        isFalse,
        reason: 'solo parámetros numéricos',
      );
    },
  );

  test(
    'la parte B respeta el interruptor existente y solo bloquea la transición',
    () {
      expect(support, contains('whatsapp_verification_enabled'));
      expect(enforcement, contains('whatsapp_verification_required'));
      expect(enforcement, contains('whatsapp_phone_required'));
      expect(enforcement, contains("not in ('online', 'busy')"));
      expect(enforcement, contains('merchant_courier'));
      expect(enforcement, contains('auth.uid()'));
    },
  );
}
