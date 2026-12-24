import 'dart:io';

import 'package:expressdelivery/voice_call_policy.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const mau =
      'PlatformException(6000016, login failed with code: 102002, message: exceed user mau limit)';

  test('reconoce el cupo mensual agotado y el token inválido', () {
    expect(classifyVoiceFailure(mau), VoiceFailureKind.monthlyLimit);
    expect(voiceFailureCode(mau), '102002');
    expect(classifyVoiceFailure('login failed with code: 6000105'),
        VoiceFailureKind.invalidToken);
    expect(classifyVoiceFailure('6000121 not logged in'), VoiceFailureKind.other);
    expect(classifyVoiceFailure(null), VoiceFailureKind.other);
  });

  test('con el cupo agotado no reintenta en 6 horas y registra una vez', () {
    var now = DateTime(2026, 12, 24, 8);
    final memory = VoiceConnectionMemory(now: () => now);
    expect(memory.noteMonthlyLimit(), isTrue);
    expect(memory.noteMonthlyLimit(), isFalse);
    now = now.add(const Duration(hours: 5, minutes: 59));
    expect(memory.monthlyLimitActive, isTrue);
    memory.newService();
    expect(memory.automaticRetryBlocked, isTrue);
    now = now.add(const Duration(minutes: 2));
    expect(memory.automaticRetryBlocked, isFalse);
  });

  test('un solo error de conexión por arranque y espera entre reintentos', () {
    var now = DateTime(2026, 12, 24, 8);
    final memory = VoiceConnectionMemory(now: () => now);
    expect(memory.noteConnectionFailure(), isTrue);
    expect(memory.noteConnectionFailure(), isFalse);
    expect(memory.automaticRetryBlocked, isTrue);
    memory.newService();
    expect(memory.automaticRetryBlocked, isFalse);
  });

  test('solo un servicio con las dos partes admite conexión', () {
    expect(voiceServiceKey(null, null), isNull);
    expect(voiceServiceKey({'id': 't', 'status': 'completed'}, null), isNull);
    expect(voiceServiceKey({'id': 't', 'driver_id': 'd', 'status': 'driver_assigned'}, null),
        'trip:t:d');
    expect(voiceServiceKey(null, {'id': 'e', 'status': 'accepted'}), isNull);
    expect(voiceServiceKey(null, {'id': 'e', 'courier_id': 'c', 'status': 'picked_up'}),
        'delivery:e:c');
  });

  test('la app solo pide token con servicio en curso o al llamar', () {
    final call = File('lib/private_voice_call.dart').readAsStringSync();
    final gate = call.indexOf('!await _hasActiveCallableService(session.user.id)');
    expect(gate, greaterThan(0));
    expect(call.indexOf('await _connect(session.user.id);'), greaterThan(gate));
    expect(call, contains('await syncForSession(force: true)'));
    final presence = File('lib/call_presence.dart').readAsStringSync();
    expect(presence, contains('ensureConnectedForService()'));
    final home = File('lib/video_style_home.dart').readAsStringSync();
    expect('noteActiveService('.allMatches(home).length, 3);
  });
}
