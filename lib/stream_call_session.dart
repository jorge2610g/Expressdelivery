// Estados de una llamada de Stream en Android, sin la librería: así se prueba
// con un motor falso. El motor real está en `stream_native_call.dart`.
import 'dart:async';

import 'package:flutter/foundation.dart';

import 'express_call_page.dart' show ExpressCallPagePhase;

/// Avisos que el motor da sobre la llamada.
enum StreamCallSignal {
  peerJoined,
  peerLeft,
  declined,
  cancelled,
  missed,
  ended,
  answeredElsewhere,
  reconnecting,
  reconnected,
}

abstract class StreamCallEngine {
  Stream<StreamCallSignal> get signals;

  /// Saliente: entra a la llamada. Entrante: la acepta y entra.
  Future<void> connect();

  /// [reason]: 'decline', 'cancel' o 'timeout'. También sale de la llamada.
  Future<void> reject(String reason);

  /// Termina la llamada para los dos.
  Future<void> hangUp();
  Future<void> leave();
  Future<bool> setMuted(bool muted);
  Future<bool> setSpeaker(bool on);
  void dispose();
}

class StreamCallSession extends ChangeNotifier {
  StreamCallSession({
    required this.callID,
    required this.name,
    required this.incoming,
    required StreamCallEngine engine,
    required this.report,
    this.askMicrophone,
    this.maxDuration = const Duration(minutes: 5),
    Duration noAnswer = const Duration(seconds: 30),
    Duration incomingLimit = const Duration(seconds: 35),
  }) : _engine = engine,
       phase = incoming
           ? ExpressCallPagePhase.incoming
           : ExpressCallPagePhase.calling {
    _signals = engine.signals.listen(_onSignal);
    // Nunca queda sonando para siempre.
    _timeout = Timer(incoming ? incomingLimit : noAnswer, () {
      _close(
        'missed',
        incoming ? _engine.leave : () => _engine.reject('timeout'),
      );
    });
  }

  final String callID;
  final String name;
  final bool incoming;
  final Duration maxDuration;
  final void Function(String event, String callID) report;

  /// Null si hay micrófono; si no, el texto que lo explica.
  final Future<String?> Function()? askMicrophone;

  final StreamCallEngine _engine;
  StreamSubscription<StreamCallSignal>? _signals;
  Timer? _timeout;
  Timer? _tick;
  final _done = Completer<void>();

  ExpressCallPagePhase phase;
  String? status;
  bool muted = false;
  bool speakerOn = false;

  /// La llamada se ve sobre el bloqueo: la pantalla muestra la hora.
  bool onLockScreen = false;
  int _seconds = 0;
  bool _asking = false;
  bool _answered = false;
  bool _peer = false;
  bool _acceptedReported = false;
  bool _closed = false;

  bool get closed => _closed;
  Future<void> get done => _done.future;

  /// «En llamada» y el cronómetro solo cuando la otra persona está dentro.
  bool get connected => _tick != null;

  String get elapsed => connected
      ? '${(_seconds ~/ 60).toString().padLeft(2, '0')}:'
            '${(_seconds % 60).toString().padLeft(2, '0')}'
      : '';

  /// Saliente: entra a la llamada que el servidor ya hizo sonar.
  Future<void> start() async {
    try {
      await _engine.connect();
    } catch (_) {
      if (_closed) return;
      // Sin evento: la app registra la llamada como fallida.
      _close(null, () => _engine.reject('cancel'));
      rethrow;
    }
    // Cancelada mientras entraba: se sale otra vez.
    if (_closed) await _quietly(_engine.leave);
  }

  Future<void> accept() async {
    if (_closed || !incoming || _answered || _asking) return;
    _asking = true;
    final problem = await askMicrophone?.call();
    _asking = false;
    if (_closed) return;
    if (problem != null) {
      status = problem;
      notifyListeners();
      return;
    }
    _answered = true;
    _timeout?.cancel();
    phase = ExpressCallPagePhase.active;
    status = 'Conectando audio…';
    notifyListeners();
    try {
      await _engine.connect();
    } catch (_) {
      _close('declined', () => _engine.reject('decline'));
      return;
    }
    if (_closed) {
      await _quietly(_engine.leave);
      return;
    }
    _reportAccepted();
    _startClock();
  }

  Future<void> decline() => _close('declined', () => _engine.reject('decline'));

  Future<void> cancel() => _close('cancelled', () => _engine.reject('cancel'));

  Future<void> hangUp() {
    if (connected || _answered) return _close('ended', _engine.hangUp);
    return incoming ? decline() : cancel();
  }

  Future<void> toggleMute() async {
    if (!await _engine.setMuted(!muted) || _closed) return;
    muted = !muted;
    notifyListeners();
  }

  Future<void> toggleSpeaker() async {
    if (!await _engine.setSpeaker(!speakerOn) || _closed) return;
    speakerOn = !speakerOn;
    notifyListeners();
  }

  void setOnLockScreen(bool locked) {
    if (_closed || onLockScreen == locked) return;
    onLockScreen = locked;
    notifyListeners();
  }

  void _reportAccepted() {
    if (_acceptedReported) return;
    _acceptedReported = true;
    report('accepted', callID);
  }

  void _startClock() {
    if (_closed || connected || !_peer || (incoming && !_answered)) return;
    _timeout?.cancel();
    phase = ExpressCallPagePhase.active;
    status = null;
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      _seconds++;
      if (_seconds >= maxDuration.inSeconds) {
        hangUp();
      } else {
        notifyListeners();
      }
    });
    notifyListeners();
  }

  void _onSignal(StreamCallSignal signal) {
    if (_closed) return;
    switch (signal) {
      case StreamCallSignal.peerJoined:
        _peer = true;
        if (!incoming) _reportAccepted();
        _startClock();
      case StreamCallSignal.peerLeft:
        if (connected) _close('ended', _engine.hangUp);
      case StreamCallSignal.declined:
        if (!connected) _close('declined', _engine.leave);
      case StreamCallSignal.cancelled:
        _close(connected ? 'ended' : 'cancelled', _engine.leave);
      case StreamCallSignal.missed:
        if (!connected && !_answered) _close('missed', _engine.leave);
      case StreamCallSignal.ended:
        _close(connected ? 'ended' : 'cancelled', _engine.leave);
      case StreamCallSignal.answeredElsewhere:
        if (!_answered) _close(null, _engine.leave);
      case StreamCallSignal.reconnecting:
        status = 'Reconectando…';
        notifyListeners();
      case StreamCallSignal.reconnected:
        status = connected ? null : status;
        notifyListeners();
    }
  }

  // Una sola vez: avisa al servidor, cierra la pantalla y suelta la llamada.
  Future<void> _close(String? event, Future<void> Function() release) async {
    if (_closed) return;
    _closed = true;
    _timeout?.cancel();
    _tick?.cancel();
    _signals?.cancel();
    if (event != null) report(event, callID);
    _done.complete();
    notifyListeners();
    await _quietly(release);
    _engine.dispose();
  }

  static Future<void> _quietly(Future<void> Function() action) async {
    try {
      await action();
    } catch (_) {}
  }
}
