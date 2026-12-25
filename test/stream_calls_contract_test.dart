import 'dart:io';

import 'package:expressdelivery/voice_call_error_message.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  String read(String path) => File(path).readAsStringSync();
  final sql = read('supabase/migrations/20261229080000_llamadas_stream.sql');
  final fn = read('supabase/functions/zego-call/index.ts');
  final dart = read('lib/private_voice_call.dart');
  final js = read('web/express_stream_call.js');

  Set<String> keys(String source) {
    final start = source.indexOf('function public.feature_switch_scoped_keys_v1()');
    final body = source.substring(start, source.indexOf(']::text[]', start));
    return RegExp(r"'([a-z0-9_]+)'").allMatches(body).map((m) => m[1]!).toSet();
  }

  test('el interruptor conserva las claves vigentes y solo se enciende en Prueba', () {
    final previous = keys(
        read('supabase/migrations/20261226070000_adicionales_por_zona.sql'));
    expect(previous, contains('driver_zone_extras_enabled'));
    expect(keys(sql), {...previous, 'stream_calls_enabled'});
    expect(sql, contains("('stream_calls_enabled','preview',true)"));
    expect(sql, contains("('stream_calls_enabled','production',false)"));
    expect(sql, contains('on conflict do nothing'));
    expect(sql, contains('alter table public.voice_call_sessions enable row level security'));
    expect(sql, contains('revoke all on public.voice_call_sessions from public, anon, authenticated'));
    expect(sql, isNot(contains('create policy')));
  });

  test('la Edge solo usa Stream con claves, interruptor y un cliente web', () {
    expect(fn, contains("p_key: 'stream_calls_enabled'"));
    expect(fn, contains("body?.platform !== 'web' || !streamConfigured()"));
    expect(fn, contains("Deno.env.get('STREAM_API_KEY')"));
    expect(fn, contains("Deno.env.get('STREAM_API_SECRET')"));
    expect(fn, contains("code: 'peer_calls_unavailable'"));
    expect(fn, contains("'stream-auth-type': 'jwt'"));
    expect(fn, contains('AbortSignal.timeout(streamTimeoutMs)'));
    // Sin resolución Stream rechaza la llamada (400), aunque el video esté apagado.
    expect(fn, contains('target_resolution: {width: 240, height: 240}'));
    final prepare = fn.substring(fn.indexOf("if (action === 'prepare')"));
    // La otra persona se comprueba antes de crear el registro de la llamada.
    expect(prepare.indexOf('peer_calls_unavailable'),
        lessThan(prepare.indexOf('.insert({')));
    // A Stream solo va id y primer nombre.
    expect(fn, contains('[u.id, {id: u.id, name: u.name}]'));
    expect(fn, isNot(contains("select('id,full_name,account_status,")));
    expect(fn, contains(".select('id,full_name,account_status')"));
  });

  test('la app elige proveedor según la respuesta; Android no cambia', () {
    expect(dart, contains("'supports': ['stream']"));
    expect(dart, contains("result['provider'] == 'stream'"));
    expect(dart, contains(': const {};'));
    expect(dart, contains('initializeExpressStreamVoice'));
    expect(dart, contains('startExpressStreamVoice'));
    expect(dart, contains('releaseExpressStreamVoice'));
    expect(dart, contains('peer_calls_unavailable'));
  });

  test('la librería de Stream se carga bajo demanda y con versión fija', () {
    expect(read('web/index.html'), contains('express_stream_call.js'));
    expect(js, contains('@stream-io/video-client@1.69.0'));
    expect(js, contains('import(SDK_URL)'));
    expect(read('web/index.html'), isNot(contains('stream-io')));
  });

  test('el micrófono denegado se explica con claridad', () {
    expect(expressVoiceCallMessage(Exception('Error: voice_microphone_denied')),
        contains('micrófono'));
  });
}
