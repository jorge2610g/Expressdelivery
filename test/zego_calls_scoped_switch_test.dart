import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final sql = File('supabase/migrations/20261209020000_zego_calls_switch_scoped.sql').readAsStringSync();
  final fn = File('supabase/functions/zego-call/index.ts').readAsStringSync();
  final app = File('lib/call_overlay_sync.dart').readAsStringSync();

  test('las llamadas por internet se deciden por alcance, no por la columna global', () {
    expect(sql, contains("'zego_calls_enabled'"));
    expect(sql, contains("('zego_calls_enabled', 'preview', true)"));
    expect(sql, contains("('zego_calls_enabled', 'production', false)"));
    expect(sql, contains("public.feature_switch_enabled_v1('zego_calls_enabled', v_uid)"));
    expect(sql, isNot(contains('select s.calls_enabled')));
    expect(fn, contains("p_key: 'zego_calls_enabled'"));
    expect(fn, isNot(contains(".select('calls_enabled')")));
    expect(app, contains("'p_key': 'zego_calls_enabled'"));
    expect(app, isNot(contains(".from('app_settings')")));
  });
}
