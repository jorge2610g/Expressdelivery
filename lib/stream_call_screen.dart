// Pantalla de la llamada de Stream: la misma `ExpressCallPage`, por encima de
// todo, con los tonos de Express y la pantalla encendida.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import 'express_call_page.dart';
import 'stream_call_session.dart';

class ExpressStreamCallScreen with WidgetsBindingObserver {
  ExpressStreamCallScreen._();

  static final _back = ExpressStreamCallScreen._();
  static bool _observing = false;
  static int _open = 0;

  /// Antes de `MaterialApp`, para recibir «atrás» primero.
  static void attach() {
    if (_observing) return;
    _observing = true;
    WidgetsBinding.instance.addObserver(_back);
  }

  /// Atrás no cierra la llamada ni navega por debajo.
  @override
  Future<bool> didPopRoute() async => _open > 0;

  static void show(
    GlobalKey<NavigatorState> navigator,
    StreamCallSession session, {
    VoidCallback? onShown,
  }) {
    if (session.closed) return;
    final overlay = navigator.currentState?.overlay;
    if (overlay == null) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => show(navigator, session, onShown: onShown),
      );
      WidgetsBinding.instance.scheduleFrame();
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    final entry = OverlayEntry(
      builder: (_) => Positioned.fill(
        child: ListenableBuilder(
          listenable: session,
          builder: (_, __) => ExpressCallPage(
            phase: session.phase,
            name: session.name,
            // En la entrante, `status` solo explica por qué no se contestó.
            status: session.status,
            elapsed: session.elapsed,
            muted: session.muted,
            speakerOn: session.speakerOn,
            lockClock: session.onLockScreen,
            onCancel: session.cancel,
            onDecline: session.decline,
            onAccept: session.accept,
            onMute: session.toggleMute,
            onSpeaker: session.toggleSpeaker,
            onHangUp: session.hangUp,
          ),
        ),
      ),
    );
    _open++;
    overlay.insert(entry);
    onShown?.call();
    final tone = _CallTone();
    void sound() => tone.play(session.phase);
    session.addListener(sound);
    sound();
    final awake = _keepAwake();
    session.done.then((_) {
      _open--;
      session.removeListener(sound);
      tone.stop();
      entry.remove();
      entry.dispose();
      awake.then((release) => release());
    });
  }

  // Si otra pantalla ya la tenía encendida, al colgar no se apaga.
  static Future<Future<void> Function()> _keepAwake() async {
    try {
      if (await WakelockPlus.enabled) return () async {};
      await WakelockPlus.enable();
      return () => WakelockPlus.disable().catchError((_) {});
    } catch (_) {
      return () async {};
    }
  }
}

/// Tono de la entrante (con vibración) o de la saliente; en llamada, silencio.
class _CallTone {
  ExpressCallPagePhase? _phase;
  VideoPlayerController? _player;
  Timer? _vibration;

  Future<void> play(ExpressCallPagePhase phase) async {
    if (phase == _phase) return;
    stop();
    _phase = phase;
    if (phase == ExpressCallPagePhase.active) return;
    final incoming = phase == ExpressCallPagePhase.incoming;
    // Con la app en segundo plano ya suena el aviso de llamada.
    final life = WidgetsBinding.instance.lifecycleState;
    if (incoming &&
        (life == AppLifecycleState.paused ||
            life == AppLifecycleState.hidden)) {
      return;
    }
    if (incoming) {
      _vibration = Timer.periodic(
        const Duration(milliseconds: 900),
        (_) => HapticFeedback.vibrate(),
      );
    }
    VideoPlayerController? player;
    try {
      player = VideoPlayerController.asset(
        'assets/sounds/express_llamada_${incoming ? 'entrante' : 'saliente'}.wav',
        // Sin pedir el foco de audio: no debe quitárselo a la llamada.
        videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
      );
      _player = player;
      await player.initialize();
      await player.setLooping(true);
      if (identical(_player, player)) await player.play();
    } catch (_) {
      // Sin tono la llamada sigue.
    }
  }

  void stop() {
    _phase = null;
    _vibration?.cancel();
    _vibration = null;
    final player = _player;
    _player = null;
    player?.dispose().catchError((_) {});
  }
}
