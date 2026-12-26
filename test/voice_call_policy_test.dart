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

  test('cambio de proveedor: se limpia la espera y el cupo de ZEGO', () {
    final memory = VoiceConnectionMemory(now: () => DateTime(2026, 12, 24, 8));
    memory.noteMonthlyLimit();
    memory.noteConnectionFailure();
    memory.refreshed();
    expect(memory.monthlyLimitActive, isFalse);
    expect(memory.automaticRetryBlocked, isFalse);
    // El cupo ya se registró en este arranque: no se repite.
    expect(memory.noteMonthlyLimit(), isFalse);
  });

  test('la causa de Stream se guarda corta y sin claves ni tokens', () {
    final text = streamFailureText(
        'fallo wss://video.example/connect?api_key=CLAVE123 '
        'api_key=CLAVE456 token: SECRETO1 Authorization: Bearer SECRETO2 '
        '{"token":"SECRETO3"} eyJhbGciOi.eyJ1c2Vy.firma ${'x' * 300}');
    expect(text, startsWith('stream_unavailable: fallo [url]'));
    for (final secret in [
      'CLAVE123', 'CLAVE456', 'SECRETO1', 'SECRETO2', 'SECRETO3', 'eyJ'
    ]) {
      expect(text, isNot(contains(secret)), reason: secret);
    }
    expect(text.length, 'stream_unavailable: '.length + 200);
    expect(streamFailureText(null), 'stream_unavailable');
  });

  test('cualquier proveedor se vuelve a preguntar tras 1 hora', () {
    final call = File('lib/private_voice_call.dart').readAsStringSync();
    expect(call, isNot(contains('_streamSeenAt')));
    expect(call, contains('_providerRefresh = Duration(hours: 1)'));
    expect(call, contains('final stale = _callSupport.isNotEmpty &&'));
    // Stream, ZEGO web, renovación, ZEGO nativo y las tres vías al llamar.
    expect('_providerSeenAt = DateTime.now();'.allMatches(call).length, 7);
    final service = call.substring(call.indexOf('void noteActiveService'),
        call.indexOf('Future<void> _refreshProvider'));
    expect(service, contains('_providerSeenAt = null;'));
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
