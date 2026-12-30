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

  test('la Edge solo usa Stream con claves, interruptor y web, Android o iPhone', () {
    expect(fn, contains("p_key: 'stream_calls_enabled'"));
    expect(
        fn,
        contains(
            "!['web', 'android', 'ios'].includes(body?.platform) || "
            '!streamConfigured()'));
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

  test('la app elige proveedor según la respuesta, en web, Android y iPhone', () {
    expect(dart, contains("'supports': ['stream']"));
    expect(dart, contains("'platform': kIsWeb ? 'web' : 'android'"));
    expect(dart, contains("result['provider'] == 'stream'"));
    expect(dart, contains("'platform': 'ios'"));
    // Fuera de web, Android y iPhone no se manda nada.
    expect(dart, contains('return const {};'));
    expect(dart, contains('ExpressStreamNativeCall.instance.isActive'));
    expect(dart, contains("contains('stream_unavailable')"));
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

  test('a Android solo datos, a iPhone aviso visible; nunca el teléfono',
      () {
    final push = read('supabase/functions/zego-call/call_push.ts');
    expect(push, contains('streamCallMinBuild = 212'));
    expect(
        push,
        contains("data.type === 'calls_refresh' ? callsRefreshMinBuild : "
            'streamCallMinBuild'));
    expect(push, contains(r'and(platform.eq.android,app_build.gte.${minBuild})'));
    expect(push, contains(".eq('channel', channel)"));
    expect(push, contains("android: {priority: 'HIGH', ttl: '30s'}"));
    expect(push, contains("Deno.env.get('FIREBASE_SERVICE_ACCOUNT_JSON')"));
    // Solo el mensaje de iPhone lleva aviso visible.
    final android = push.substring(push.indexOf('export async function sendCallPush'));
    expect(android, isNot(contains('notification:')));
    expect(push, contains('collapseId: callId'));
    expect(push.toLowerCase(), isNot(contains("select('phone")));
    expect(fn, contains("type: 'incoming_call'"));
    expect(fn, contains('caller_name: callerLabel'));
    expect(fn, contains("type: 'call_ended'"));
    expect(fn, contains('/mark_ended'));
    expect(fn, contains("row.provider === 'stream' && !row.answered_at"));
    expect(fn, contains('EdgeRuntime?.waitUntil'));
    // ZEGO responde igual que antes.
    expect(fn, contains("provider: 'zegocloud',\n        ...publicConfig(),"));
  });

  test('Android: solo el núcleo de Stream y un permiso para el micrófono', () {
    final pubspec = read('pubspec.yaml');
    expect(pubspec, contains('stream_video: ^1.9.1'));
    expect(pubspec, isNot(contains('stream_video_flutter')));
    expect(pubspec, isNot(contains('stream_video_push_notification')));
    final script = read('.github/scripts/apply_floating_overlay.py');
    expect(script, contains('android:name=".CallDeclineReceiver"'));
    expect(script, contains('android:exported="false"'));
    expect(RegExp('uses-permission').allMatches(script).length, 1);
    final workflow = read('.github/workflows/build-android.yml');
    expect(workflow,
        contains('android.permission.FOREGROUND_SERVICE_MICROPHONE" />'));
    expect(workflow, isNot(contains('MANAGE_OWN_CALLS')));
    expect(script, isNot(contains('MANAGE_OWN_CALLS')));
    expect(script, contains('android:name=".CallService" android:exported="false"'));
    expect(script, contains('android:foregroundServiceType="microphone"'));
    expect(script, contains('android:name=".IncomingCallActivity"'));
    expect(script, contains('android:enableOnBackInvokedCallback="false"'));
  });

  test('la web no compila la librería nativa de Stream', () {
    expect(
        dart,
        contains("import 'stream_native_call_stub.dart'\n"
            "    if (dart.library.io) 'stream_native_call.dart';"));
    final importers = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.readAsStringSync().contains('package:stream_video/'))
        .map((f) => f.path)
        .toList();
    expect(importers, ['lib/stream_native_call.dart']);
  });

  test('conectar no pone el teléfono en modo llamada', () {
    final src = read('lib/stream_native_call.dart');
    expect(src,
        contains('const _idleAudioPolicy = AudioConfigurationPolicy.viewer();'));
    expect(src, contains('audioConfigurationPolicy: _idleAudioPolicy,'));
    expect(
        src,
        matches(RegExp(r'defaultCallPreferences: DefaultCallPreferences\(\s*'
            r'audioConfigurationPolicy:\s*'
            r'const AudioConfigurationPolicy\.broadcaster\(\)')));
    // Al terminar la llamada se vuelve al reposo, si no empezó otra.
    final done = src.substring(src.indexOf('session.done.then'));
    expect(done.substring(0, done.indexOf('_android.watch')),
        contains('Duration(seconds: 1), _restoreIdleAudio'));
    final restore = src.substring(src.indexOf('Future<void> _restoreIdleAudio'));
    expect(restore, contains('if (_session != null || _client == null) return;'));
    expect(restore,
        matches(RegExp(r'reinitializeAudioConfiguration\(\s*_idleAudioPolicy')));
  });

  test('el aviso nativo de llamada', () {
    const base = 'android_overlay/kotlin/com/express/usuario1';
    final notifier = read('$base/CallNotifier.kt');
    final service = read('$base/ExpressMessagingService.kt');
    expect(service, contains('CallNotifier.handle(context, data)'));
    expect(notifier, contains('"express_calls"'));
    expect(notifier, contains('CATEGORY_CALL'));
    expect(notifier, contains('IMPORTANCE_HIGH'));
    expect(notifier, contains('VISIBILITY_PUBLIC'));
    expect(notifier, contains('setTimeoutAfter(remaining)'));
    expect(notifier, contains('"Te está llamando por Express"'));
    expect(notifier, contains('isAppVisible()) return'));
    expect(notifier, contains('if (remaining <= 0L) return'));
    expect(notifier, contains('CallStyle.forIncomingCall('));
    expect(notifier, contains('.setFullScreenIntent(screen, true)'));
    expect(notifier, contains('.setOngoing(true)'));
    // El token nunca va al registro.
    expect(RegExp(r'Log\.\w\([^)]*\$token').hasMatch(notifier), isFalse);
    expect(read('$base/FloatingOfferPlugin.kt'), contains('consumeCallAction'));
    // El mismo proyecto y clave pública que la app.
    final client = read('lib/core/supabase_client.dart');
    final key = RegExp(r"sb_publishable_[^']+").firstMatch(client)![0]!;
    expect(notifier, contains(key));
    expect(client, contains('https://zgpijrznvaskgcmauwxx.supabase.co'));
    // Con la app abierta no se duplica el aviso.
    expect(read('lib/push_notifications_native.dart'),
        contains("callType == 'incoming_call' || callType == 'call_ended'"));
  });

  test('la llamada sobre el bloqueo y en segundo plano', () {
    const base = 'android_overlay/kotlin/com/express/usuario1';
    final incoming = read('$base/IncomingCallActivity.kt');
    final window = read('$base/CallWindow.kt');
    final service = read('$base/CallService.kt');
    final plugin = read('$base/FloatingOfferPlugin.kt');

    expect(incoming, contains('setShowWhenLocked(true)'));
    expect(incoming, contains('setTurnScreenOn(true)'));
    expect(incoming, contains('override fun onBackPressed() = Unit'));
    expect(incoming, contains('CallDeclineReceiver::class.java'));
    expect(incoming, contains('openAppIntent(this, id, "accept")'));
    // Bloqueado y sin micrófono, primero se desbloquea; con él, se contesta ya.
    expect(incoming, contains('keyguard?.isKeyguardLocked == true &&'));
    expect(incoming,
        contains('checkSelfPermission(Manifest.permission.RECORD_AUDIO) !='));
    expect(incoming, contains('requestDismissKeyguard('));
    expect(incoming,
        contains('if (!isFinishing && callId == id) openExpress(id)'));
    expect(incoming, isNot(contains('onDismissCancelled')));
    // «Contestar» del aviso pasa por esta misma comprobación.
    expect(incoming, contains('window.decorView.post { answer() }'));
    for (final text in ['Te está llamando', 'Rechazar', 'Contestar']) {
      expect(incoming, contains(text), reason: text);
    }
    // El tono es solo del aviso.
    expect(incoming, isNot(contains('Ringtone')));
    // MainActivity solo está sobre el bloqueo mientras hay llamada.
    expect(window, contains('setShowWhenLocked(on)'));
    expect(window, contains('setOverLock(host, false)'));
    expect(window, contains('ANSWER_LIMIT_MS = 20_000L'));
    expect(window, contains('addCover(host, "Conectando…")'));
    // Al terminar no dice «Conectando…» ni se queda sobre el bloqueo.
    expect(window, contains('addCover(host, "Llamada finalizada")'));
    expect(window, contains('host.moveTaskToBack(true)'));
    expect(read('.github/scripts/apply_floating_overlay.py'),
        isNot(contains('MainActivity" android:showWhenLocked')));
    expect(plugin, contains('if (action == "accept") CallWindow.answer()'));
    expect(RegExp(r'CallService\.stop\(').allMatches(plugin).length, 2);

    expect(service, contains('FOREGROUND_SERVICE_TYPE_MICROPHONE'));
    expect(service, contains('CallStyle.forOngoingCall('));
    expect(service, contains('setUsesChronometer(true)'));
    expect(service, contains('"Llamada en curso"'));
    expect(service, contains('IMPORTANCE_LOW'));
    expect(service, contains('Manifest.permission.RECORD_AUDIO'));
    expect(service, contains('START_NOT_STICKY'));
    expect(service, contains('override fun onTaskRemoved'));
    expect(service, contains('postDelayed(limit'));
    expect(read('lib/private_voice_call.dart'),
        contains("call.method == 'hangUp'"));
  });

  test('el micrófono denegado se explica con claridad', () {
    expect(expressVoiceCallMessage(Exception('Error: voice_microphone_denied')),
        contains('micrófono'));
  });

  test('con Stream la ruta por internet sirve con la otra app cerrada', () {
    final sql = File(
            'supabase/migrations/20261230080000_llamadas_stream_app_cerrada.sql')
        .readAsStringSync();
    expect(sql, contains("'stream_calls_enabled', v_uid"));
    expect(sql, contains("'stream_calls_enabled', p_counterpart_id"));
    expect(sql, contains('n.app_build >= 212'));
    expect(sql, contains("'reason', 'counterpart_away'"));
  });

  group('ZEGO solo en una emergencia grave', () {
    final sql = read('supabase/migrations/'
        '20261231236000_llamadas_respaldo_solo_emergencia.sql');
    String between(String source, String from, String to) {
      final start = source.indexOf(from);
      expect(start, greaterThanOrEqualTo(0), reason: from);
      final end = source.indexOf(to, start);
      expect(end, greaterThan(start), reason: to);
      return source.substring(start, end);
    }

    test('los umbrales para abrir y cerrar están en el servidor', () {
      for (final text in [
        'c_min_fails constant integer := 5;',
        'c_min_users constant integer := 2;',
        "c_min_window constant interval := interval '5 minutes';",
        "c_reset_after constant interval := interval '30 minutes';",
        "c_min_emergency constant interval := interval '5 minutes';",
        "c_probe_every constant interval := interval '60 seconds';",
        'for update;',
      ]) {
        expect(sql, contains(text), reason: text);
      }
      // Las cuatro condiciones a la vez.
      final open = between(sql, 'if h.emergency_since is null\n',
          'insert into public.stream_call_emergencies');
      expect(open, contains('and h.fail_count >= c_min_fails'));
      expect(open, contains('and cardinality(h.fail_users) >= c_min_users'));
      expect(open, contains('and h.first_fail_at <= v_now - c_min_window'));
      expect(open,
          contains('(h.last_ok_at is null or h.last_ok_at < h.first_fail_at)'));
      expect(open, isNot(contains(' or h.fail_count')));
      expect(sql, contains('h.emergency_since <= v_now - c_min_emergency'));
      expect(sql, isNot(contains('feature_switch')));
      expect(sql, isNot(contains('app_settings')));
      expect(sql, isNot(contains('call_route_for_counterpart')));
    });

    test('conectarse bien no borra los fallos al crear llamadas', () {
      expect(sql, contains('if p_ok and not p_call'));
      expect(sql, contains('h.fail_calls := h.fail_calls or p_call;'));
      expect(fn, contains('reportStream(admin, true, user.id, false)'));
      expect(fn, contains('reportStream(admin, true, user.id, true)'));
      // Para salir de la emergencia se crea una llamada muda de verdad.
      final probe = between(fn, 'const probe = ', 'const report = await');
      expect(probe, contains('streamPost(probe, {data: {created_by_id: me}})'));
      expect(probe, isNot(contains('ring')));
      // Un rechazo de la prueba no deja a todos en ZEGO para siempre.
      expect(fn, contains('if ((failure as any)?.outage !== false) return false;'));
      // Un error nuestro no decide ZEGO.
      expect(fn, contains("httpError(503, 'calls_check_unavailable'"));
    });

    test('tablas y funciones solo para el servidor', () {
      for (final table in ['stream_call_health', 'stream_call_emergencies']) {
        expect(sql,
            contains('alter table public.$table enable row level security;'));
        expect(
            sql,
            contains('revoke all on public.$table '
                'from public, anon, authenticated;'));
      }
      for (final signature in [
        'stream_call_report_v1(boolean, uuid, text, boolean)',
        'stream_call_mode_v1()',
      ]) {
        expect(
            sql,
            contains('revoke all on function public.$signature '
                'from public, anon, authenticated;'));
        expect(
            sql,
            contains('grant execute on function public.$signature '
                'to service_role;'));
      }
      expect('security definer'.allMatches(sql).length, 2);
      expect('set search_path = public'.allMatches(sql).length, 2);
      expect(sql, isNot(contains('to authenticated')));
      expect(sql, isNot(contains('create policy')));
    });

    test('un fallo de la petición no es grave; el reintento es uno solo', () {
      final post = between(
          fn, 'async function streamPost(', 'async function upsertStreamUsers(');
      expect(
          post,
          contains('response.status >= 500 || '
              '[401, 402, 403, 429].includes(response.status)'));
      expect(post, isNot(matches(RegExp(r'\[[^\]]*\b(400|404|409)\b'))));
      expect(post, contains('if (response.status >= 500 && attempt === 1)'));
      expect(post, contains('if (attempt > 1) throw'));
      expect(fn, contains('const streamTimeoutMs = 4000;'));
      expect(fn, contains('const streamRetryDelayMs = 500;'));
      // Solo los graves llegan al contador.
      final reports = RegExp(r'reportStream\(admin, false').allMatches(fn);
      expect(reports.length, 3);
      expect(
          RegExp(r'\?\.outage\) await reportStream\(admin, false')
              .allMatches(fn)
              .length,
          3);
    });

    test('sin emergencia o con error propio siempre Stream', () {
      final mode = between(fn, 'async function emergencyAllowsStream(',
          'async function resolveUseStream(');
      expect(mode, contains('if (!configured()) return true;'));
      expect(mode,
          contains('if (error || data?.emergency !== true) return true;'));
      expect(mode, contains('if (data.probe !== true) return false;'));
      expect(mode, contains('return report?.emergency === false;'));
      expect(mode, contains('} catch (_) {\n    return true;'));
    });

    test('sesión cerrada responde 401 y Auth caído 503', () {
      final auth = between(
          fn, 'async function requireUser(', 'function normalizeChannel(');
      expect(auth,
          contains("httpError(401, 'session_closed', 'session_closed')"));
      expect(auth, contains("code === 'session_not_found'"));
      expect(auth, contains("error?.name === 'AuthSessionMissingError'"));
      expect(auth, contains("httpError(503, 'auth_unavailable'"));
      expect(auth, contains("httpError(401, 'unauthorized'"));
      expect(fn, contains("httpError(401, 'unauthorized', 'Sesión requerida')"));
    });

    test('desajuste en los dos sentidos: aviso y 409 antes de crear', () {
      final prepare = fn.substring(fn.indexOf("if (action === 'prepare')"));
      expect(prepare, contains("!peerFresh || session?.provider !== 'stream'"));
      expect(prepare, contains("peerFresh && session?.provider === 'stream'"));
      final refresh = prepare
          .indexOf("pushCall(admin, peerId, channel, {type: 'calls_refresh'})");
      expect(refresh, greaterThan(0));
      expect(refresh, lessThan(prepare.indexOf('.insert({')));
    });

    test('calls_refresh no genera notificación y respeta la llamada', () {
      final push = read('supabase/functions/zego-call/call_push.ts');
      expect(push, contains('callsRefreshMinBuild = 215'));
      // Sin aviso visible: en iPhone solo despierta la app.
      expect(push, contains('return {data, apns: apnsBackgroundBlock()};'));
      expect(fn, contains("sendCallPush(admin, userIds, null, "));
      expect(fn, contains('const callsRefreshMaxUsers = 300;'));
      final native = read('lib/push_notifications_native.dart');
      final foreground = between(native,
          'Future<void> _handleForegroundMessage', '_claimPushMessage');
      expect(foreground, contains("callType == 'calls_refresh'"));
      expect(
          native,
          contains("if (message.data['type'] == 'calls_refresh') return;"));
      final service = read('android_overlay/kotlin/com/express/usuario1/'
          'ExpressMessagingService.kt');
      expect(service,
          contains('if (eventType == "calls_refresh") return\n'));
      final onPush = between(
          dart, 'void _onCallPush', 'Future<void> consumeCallAction');
      expect(onPush, contains('unawaited(_refreshProvider());'));
      final refresh = between(dart, 'Future<void> _refreshProvider()',
          'Future<void> ensureConnectedForService');
      expect(refresh, contains('_memory.refreshed();'));
      expect(refresh, contains('await ensureConnectedForService();'));
      expect(refresh, isNot(contains('force')));
      expect(dart,
          contains('if (kIsWeb && browser_voice.expressBrowserCallActive())'));
      expect(read('web/express_voice_call.js'),
          contains('window.expressWebCallActive ='));
    });

    test('la causa real queda en el registro, sin claves', () {
      final native = read('lib/stream_native_call.dart');
      expect('throw _unavailable(result);'.allMatches(native).length, 2);
      expect(native, contains('streamFailureText(cause)'));
    });
  });
}
