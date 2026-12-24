import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final sql = File('supabase/migrations/'
          '20261225162000_avisos_admin_solo_en_su_app.sql')
      .readAsStringSync();

  test('solo se frenan los avisos de administrador', () {
    expect(
      sql,
      contains("when (new.type in ('support_new', 'emergency_admin', "
          "'wallet_topup_pending'))"),
    );
  });

  test('sin Express Admin abierta, el aviso sigue llegando a Express', () {
    expect(sql, contains('from public.admin_push_tokens t'));
    expect(sql, contains('join auth.sessions s on s.id = t.session_id'));
    expect(sql, contains('return new; -- ante la duda, se avisa'));
  });
}
