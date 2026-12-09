import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('only calls still being set up throttle a retry (failed ones never do)', () {
    final source = File('supabase/functions/zego-call/index.ts')
        .readAsStringSync();
    // Only 'initiated' rows count, so failed, declined, cancelled, answered
    // and ended calls never block the next call.
    expect(source, contains(".eq('status', 'initiated')"));
    expect(source, isNot(contains(".neq('status', 'failed')")));
    // An active trip and the participant identity must still be validated.
    expect(source, contains('resolveActiveTrip(admin, tripId, user.id, channel)'));
    expect(source, contains('enforceCallCooldown(admin, trip.id, user.id)'));
    // Token generation must happen before creating a cooldown row.
    final section = source.substring(source.indexOf("if (action === 'prepare')"),
        source.indexOf("if (action === 'event')"));
    expect(section.indexOf('await issueToken(user.id)'),
        lessThan(section.indexOf('.insert({')));
  });
}
