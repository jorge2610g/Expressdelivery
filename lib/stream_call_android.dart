// Lo que la llamada de Stream necesita de Android: aviso fijo con micrófono en
// segundo plano y la pantalla sobre el bloqueo. Sin la librería de Stream, así se
// prueba con un canal falso. Un error del canal nunca corta la llamada.
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'express_call_page.dart' show ExpressCallPagePhase;
import 'stream_call_session.dart';

class StreamCallAndroid with WidgetsBindingObserver {
  StreamCallAndroid({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel('express/call_actions');

  final MethodChannel _channel;
  StreamCallSession? _session;
  VoidCallback? _listener;
  String? _sent;
  int _connectedAt = 0;

  static bool get _android =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<Object?> _invoke(String method, [Map<String, Object?>? args]) async {
    if (!_android) return null;
    try {
      return await _channel.invokeMethod<Object?>(method, args);
    } catch (error) {
      debugPrint(
        'Llamada: Android no respondió a $method (${error.runtimeType})',
      );
      return null;
    }
  }

  /// Sigue la llamada hasta que termina, por la vía que sea.
  void watch(StreamCallSession session) {
    _session = session;
    _sent = null;
    _connectedAt = 0;
    void sync() => unawaited(_sync(session));
    _listener = sync;
    session.addListener(sync);
    WidgetsBinding.instance.addObserver(this);
    session.done.then((_) {
      session.removeListener(sync);
      if (!identical(_session, session)) return;
      _session = null;
      _listener = null;
      WidgetsBinding.instance.removeObserver(this);
      unawaited(_invoke('callEnded', {'callId': session.callID}));
    });
    sync();
  }

  // El aviso fijo, desde que hay audio: saliente al empezar, entrante al aceptar.
  Future<void> _sync(StreamCallSession session) async {
    if (session.closed) return;
    // Desbloqueado durante la llamada: se quita la hora.
    if (session.onLockScreen) unawaited(_refreshLock(session));
    if (session.phase == ExpressCallPagePhase.incoming) return;
    if (session.connected && _connectedAt == 0) {
      _connectedAt = DateTime.now().millisecondsSinceEpoch;
    }
    final status = session.connected
        ? 'En llamada'
        : session.incoming
        ? 'Conectando…'
        : 'Llamando…';
    if (status == _sent) return;
    _sent = status;
    final shown = await _invoke('callOngoing', {
      'callId': session.callID,
      'name': session.name,
      'status': status,
      'connectedAtMillis': _connectedAt,
      'maxSeconds': session.maxDuration.inSeconds,
    });
    // Todavía no se pudo (app sin estar a la vista): se vuelve a intentar.
    if (shown != true && _sent == status) _sent = null;
  }

  Future<void> _refreshLock(StreamCallSession session) async {
    final locked = await _invoke('isDeviceLocked');
    if (locked is bool) session.setOnLockScreen(locked);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final session = _session;
    if (state != AppLifecycleState.resumed || session == null) return;
    // Bloqueó y volvió a encender durante la llamada.
    unawaited(_refreshLock(session));
    _listener?.call();
  }

  /// La pantalla de llamada ya se pintó.
  void screenShown(StreamCallSession session) {
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (session.closed) return;
      final locked = await _invoke('callScreenShown', {
        'callId': session.callID,
        'maxSeconds': session.maxDuration.inSeconds,
      });
      session.setOnLockScreen(locked == true);
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  /// No hubo pantalla de llamada: se quita la cubierta y lo de sobre el bloqueo.
  Future<void> failed() async {
    if (_session != null) return;
    await _invoke('callEnded');
  }

  /// «Colgar» del aviso fijo.
  Future<void> hangUp(String callID) async {
    final session = _session;
    if (session != null && session.callID == callID) await session.hangUp();
  }

  static const offeredKey = 'express_call_lock_screen_offered';
  static const _blue = Color(0xFF0B57D0);
  static const _floating = MethodChannel('express/floating_offers');

  /// Android 14 o más: una sola vez por teléfono, al terminar una llamada con
  /// Express a la vista y desbloqueado, se ofrece el permiso de pantalla completa.
  Future<void> offerLockScreen(BuildContext context) async {
    if (!_android) return;
    final life = WidgetsBinding.instance.lifecycleState;
    if (life != null && life != AppLifecycleState.resumed) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(offeredKey) ?? false) return;
      if (await _invoke('isDeviceLocked') != false) return;
      if (await _floating.invokeMethod<bool>('canShowOnLockScreen') != false) {
        return;
      }
      if (!context.mounted) return;
      await prefs.setBool(offeredKey, true);
      if (!context.mounted) return;
      final allow = await showModalBottomSheet<bool>(
        context: context,
        showDragHandle: true,
        isScrollControlled: true,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        builder: (sheet) => SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Ver las llamadas con el teléfono bloqueado',
                  style: TextStyle(
                    fontSize: 22,
                    height: 1.25,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Permite que Express encienda la pantalla para contestar sin '
                  'desbloquear el teléfono.',
                  style: TextStyle(
                    fontSize: 15,
                    height: 1.45,
                    color: Theme.of(sheet).colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 12),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: _blue,
                    foregroundColor: Colors.white,
                    minimumSize: const Size.fromHeight(56),
                    textStyle: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  onPressed: () => Navigator.pop(sheet, true),
                  child: const Text('Permitir'),
                ),
                const SizedBox(height: 12),
                TextButton(
                  style: TextButton.styleFrom(
                    foregroundColor: _blue,
                    minimumSize: const Size.fromHeight(48),
                    textStyle: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  onPressed: () => Navigator.pop(sheet, false),
                  child: const Text('Ahora no'),
                ),
              ],
            ),
          ),
        ),
      );
      if (allow == true) {
        await _floating.invokeMethod<void>('openLockScreenSettings');
      }
    } catch (error) {
      debugPrint(
        'Llamada: sin oferta de pantalla completa (${error.runtimeType})',
      );
    }
  }
}
