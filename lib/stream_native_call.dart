// Llamadas de voz con Stream en Android y iPhone: solo audio, sin push de Stream
// (el aviso con la app cerrada lo manda la función `zego-call` por FCM; en iPhone
// es un aviso visible, sin CallKit).
import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:stream_video/stream_video.dart';

import 'stream_call_android.dart';
import 'stream_call_screen.dart';
import 'stream_call_session.dart';
import 'voice_call_policy.dart' show streamFailureText;

/// `stream_unavailable` con la causa real detrás, para el registro.
StateError _unavailable(Result<Object?> result) {
  final error = result.getErrorOrNull();
  final cause = error is VideoErrorWithCause
      ? '${error.message} ${error.cause}'
      : error?.message;
  return StateError(streamFailureText(cause));
}

/// En reposo, audio en modo normal: conectar no corta la música.
const _idleAudioPolicy = AudioConfigurationPolicy.viewer();

class ExpressStreamNativeCall {
  ExpressStreamNativeCall._();

  static final instance = ExpressStreamNativeCall._();

  GlobalKey<NavigatorState>? _navigator;
  void Function(String event, String callID)? _report;
  StreamVideo? _client;
  StreamSubscription<Call?>? _incoming;
  String _key = '';
  String _token = '';
  Duration _maxDuration = const Duration(minutes: 5);
  StreamCallSession? _session;
  final _android = StreamCallAndroid();
  final Set<String> _receiving = <String>{};
  // Conectar y soltar van en fila: nunca se cruzan.
  Future<void> _queue = Future<void>.value();

  bool get isActive => _session != null;

  void attach(
    GlobalKey<NavigatorState> navigator,
    void Function(String event, String callID) report,
  ) {
    _navigator = navigator;
    _report = report;
    ExpressStreamCallScreen.attach();
  }

  Future<T> _enqueue<T>(Future<T> Function() action) {
    final result = _queue.then((_) => action());
    _queue = result.then<void>((_) {}, onError: (_) {});
    return result;
  }

  /// Idempotente para la misma persona: solo renueva el token.
  Future<void> connect({
    required String apiKey,
    required String token,
    required String userID,
    required String userName,
    required int maxCallSeconds,
  }) => _enqueue(() async {
    _token = token;
    _maxDuration = Duration(seconds: maxCallSeconds);
    final key = '$apiKey|$userID';
    var client = _key == key ? _client : null;
    if (client == null) {
      await _disconnect();
      client = StreamVideo.create(
        apiKey,
        user: User.regular(userId: userID, name: userName),
        userToken: token,
        tokenLoader: (_) async => _token,
        options: StreamVideoOptions(
          autoConnect: false,
          clientEventsReportingEnabled: false,
          audioConfigurationPolicy: _idleAudioPolicy,
          // El modo llamada se pone solo al unirse a una llamada.
          defaultCallPreferences: DefaultCallPreferences(
            audioConfigurationPolicy:
                const AudioConfigurationPolicy.broadcaster(),
          ),
        ),
        pushNotificationManagerProvider: (_, __) => _NoStreamPush(),
      );
      _client = client;
      _key = key;
    }
    final result = await client.connect(
      registerPushDevice: false,
      includeUserDetails: false,
    );
    if (result.isFailure) {
      await _disconnect();
      throw _unavailable(result);
    }
    _incoming ??= client.state.incomingCall.listen((call) {
      if (call != null) _ring(call);
    });
  });

  /// Quien llama. El servidor ya creó la llamada y la hizo sonar.
  Future<void> start({required String callID, required String peerName}) async {
    await _queue;
    final client = _client;
    if (client == null) throw StateError('stream_unavailable');
    if (_session != null) throw StateError('voice_busy');
    final call = client.makeCall(
      callType: StreamCallType.defaultType(),
      id: callID,
    );
    final session = _open(client, call, peerName, incoming: false);
    await session.start();
  }

  /// Llamada avisada por FCM o por la notificación. Devuelve el texto a mostrar
  /// si ya no se puede contestar.
  Future<String?> receive(String callID, {bool accept = false}) async {
    await _queue;
    final client = _client;
    if (client == null) return 'No se pudo conectar la llamada.';
    if (_session?.callID != callID) {
      if (_session != null || !_receiving.add(callID)) return null;
      try {
        final ringing = await client.getCallRingingState(
          callType: StreamCallType.defaultType(),
          id: callID,
        );
        if (ringing != CallRingingState.ringing) {
          return 'La llamada ya terminó.';
        }
        final result = await client.consumeIncomingCall(
          uuid: callID,
          cid: 'default:$callID',
        );
        final call = result.getDataOrNull();
        if (call == null) return 'No se pudo conectar la llamada.';
        _ring(call);
      } finally {
        _receiving.remove(callID);
      }
    }
    final ringing = _session;
    if (accept && ringing != null && ringing.callID == callID) {
      // Si ya estaba en pantalla, se avisa otra vez para quitar la cubierta.
      _android.screenShown(ringing);
      await ringing.accept();
    }
    return null;
  }

  void _ring(Call call) {
    final client = _client;
    final state = call.state.value;
    final status = state.status;
    if (client == null ||
        state.createdByMe ||
        status is! CallStatusIncoming ||
        status.acceptedByMe ||
        _session?.callID == call.id) {
      return;
    }
    if (_session != null) {
      unawaited(call.reject(reason: CallRejectReason.busy()));
      return;
    }
    var name = state.custom['callerName']?.toString() ?? '';
    if (name.isEmpty) name = state.createdByUser.name;
    _open(
      client,
      call,
      name.isEmpty ? 'Usuario Express' : name,
      incoming: true,
    );
  }

  StreamCallSession _open(
    StreamVideo client,
    Call call,
    String name, {
    required bool incoming,
  }) {
    final session = StreamCallSession(
      callID: call.id,
      name: name,
      incoming: incoming,
      engine: _StreamEngine(client, call, incoming: incoming),
      report: (event, id) => _report?.call(event, id),
      askMicrophone: _askMicrophone,
      maxDuration: _maxDuration,
    );
    _session = session;
    session.done.then((_) {
      if (identical(_session, session)) _session = null;
      Future<void>.delayed(const Duration(seconds: 1), _restoreIdleAudio);
    });
    _android.watch(session);
    final navigator = _navigator;
    if (navigator != null) {
      ExpressStreamCallScreen.show(
        navigator,
        session,
        onShown: () => _android.screenShown(session),
      );
    }
    return session;
  }

  /// El SDK deja guardado el modo llamada: al colgar se vuelve al reposo.
  Future<void> _restoreIdleAudio() async {
    if (_session != null || _client == null) return;
    try {
      await RtcMediaDeviceNotifier.instance.reinitializeAudioConfiguration(
        _idleAudioPolicy,
      );
    } catch (_) {}
  }

  /// «Colgar» del aviso fijo de Android.
  Future<void> hangUp(String callID) => _android.hangUp(callID);

  /// «Contestar» no llegó a abrir la pantalla de llamada.
  Future<void> callFailed() => _android.failed();

  Future<String?> _askMicrophone() async {
    var status = await Permission.microphone.status;
    if (!status.isGranted) status = await Permission.microphone.request();
    if (status.isGranted) return null;
    return status.isPermanentlyDenied
        ? 'Permite el micrófono en Ajustes para contestar.'
        : 'Permite el micrófono para contestar.';
  }

  /// Cierre de sesión o regreso a ZEGO: cuelga y suelta todo.
  Future<void> release() => _enqueue(_disconnect);

  Future<void> _disconnect() async {
    await _session?.hangUp();
    await _incoming?.cancel();
    _incoming = null;
    final client = _client;
    _client = null;
    _key = '';
    if (client == null) return;
    try {
      await client.disconnect();
      await client.dispose();
    } catch (_) {}
  }
}

class _StreamEngine implements StreamCallEngine {
  _StreamEngine(this._client, this._call, {required this.incoming}) {
    _events = _client.events.listen(_onEvent);
    _state = _call.state.listen(_onState);
  }

  final StreamVideo _client;
  final Call _call;
  final bool incoming;
  final _signals = StreamController<StreamCallSignal>.broadcast();
  late final StreamSubscription<CoordinatorEvent> _events;
  late final StreamSubscription<CallState> _state;
  bool _connecting = false;
  bool _peer = false;
  bool _reconnecting = false;

  @override
  Stream<StreamCallSignal> get signals => _signals.stream;

  void _emit(StreamCallSignal signal) {
    if (!_signals.isClosed) _signals.add(signal);
  }

  void _onState(CallState state) {
    final status = state.status;
    if (status.isReconnecting || status.isMigrating) {
      _reconnecting = true;
      _emit(StreamCallSignal.reconnecting);
    } else if (status.isConnected) {
      if (_reconnecting) _emit(StreamCallSignal.reconnected);
      _reconnecting = false;
      if (!_peer && state.otherParticipants.isNotEmpty) {
        _peer = true;
        _emit(StreamCallSignal.peerJoined);
      }
    } else if (status is CallStatusDisconnected) {
      _emit(StreamCallSignal.ended);
    }
  }

  void _onEvent(CoordinatorEvent event) {
    if (event is! CoordinatorCallEvent || event.callCid != _call.callCid) {
      return;
    }
    final me = _client.currentUser.id;
    if (event is CoordinatorCallAcceptedEvent) {
      if (incoming && !_connecting && event.acceptedByUserId == me) {
        _emit(StreamCallSignal.answeredElsewhere);
      }
    } else if (event is CoordinatorCallRejectedEvent) {
      if (event.rejectedByUserId != me) {
        _emit(
          incoming ? StreamCallSignal.cancelled : StreamCallSignal.declined,
        );
      } else if (incoming && !_connecting) {
        _emit(StreamCallSignal.answeredElsewhere);
      }
    } else if (event is CoordinatorCallMissedEvent) {
      _emit(StreamCallSignal.missed);
    } else if (event is CoordinatorCallEndedEvent) {
      _emit(StreamCallSignal.ended);
    } else if (event is CoordinatorCallSessionParticipantLeftEvent) {
      if (event.user.id != me) _emit(StreamCallSignal.peerLeft);
    }
  }

  void _check(Result<Object?> result) {
    if (result.isFailure) throw _unavailable(result);
  }

  @override
  Future<void> connect() async {
    _connecting = true;
    if (incoming) {
      _check(await _call.accept());
    } else {
      _check(await _call.get());
    }
    _check(
      await _call.join(
        connectOptions: CallConnectOptions(
          camera: TrackOption.disabled(),
          microphone: TrackOption.enabled(),
        ),
      ),
    );
    // Empieza en el auricular (o los audífonos), diga lo que diga Stream.
    try {
      await setSpeaker(false);
    } catch (_) {}
  }

  @override
  Future<void> reject(String reason) async {
    await _call.reject(
      reason: switch (reason) {
        'cancel' => CallRejectReason.cancel(),
        'timeout' => CallRejectReason.timeout(),
        _ => CallRejectReason.decline(),
      },
    );
  }

  @override
  Future<void> hangUp() async {
    // `end` cierra para los dos; si la cuenta no puede, se sale.
    if ((await _call.end()).isFailure) await _call.leave();
  }

  @override
  Future<void> leave() async {
    await _call.leave();
  }

  @override
  Future<bool> setMuted(bool muted) async =>
      (await _call.setMicrophoneEnabled(enabled: !muted)).isSuccess;

  @override
  Future<bool> setSpeaker(bool on) async {
    final devices = (await RtcMediaDeviceNotifier.instance.enumerateDevices(
      kind: RtcMediaDeviceKind.audioOutput,
    )).getDataOrNull();
    if (devices == null) return false;
    // Sin altavoz se vuelve a los audífonos o al auricular.
    final matches = on
        ? devices.where((d) => d.isSpeaker)
        : [
            ...devices.where((d) => d.isExternal),
            ...devices.where((d) => d.isEarpiece),
          ];
    if (matches.isEmpty) return false;
    return (await _call.setAudioOutputDevice(matches.first)).isSuccess;
  }

  @override
  void dispose() {
    _events.cancel();
    _state.cancel();
    _signals.close();
  }
}

/// El SDK exige un gestor de avisos para recuperar una llamada que ya sonaba
/// (`consumeIncomingCall`). Express avisa por su cuenta: este no hace nada.
class _NoStreamPush implements PushNotificationManager {
  @override
  Stream<RingingEvent> get onCallEvent => const Stream.empty();
  @override
  void registerDevice() {}
  @override
  Future<void> unregisterDevice() async {}
  @override
  Future<void> showIncomingCall({
    required String uuid,
    required String callCid,
    String? avatar,
    String? handle,
    String? callerName,
    bool hasVideo = true,
  }) async {}
  @override
  Future<void> showMissedCall({
    required String uuid,
    required String callCid,
    String? avatar,
    String? handle,
    String? callerName,
    bool hasVideo = true,
  }) async {}
  @override
  Future<void> startOutgoingCall({
    required String uuid,
    required String callCid,
    String? avatar,
    String? handle,
    String? callerName,
    bool hasVideo = true,
  }) async {}
  @override
  Future<void> muteCall(String uuid, {bool isMuted = true}) async {}
  @override
  Future<void> holdCall(String uuid, {bool isOnHold = true}) async {}
  @override
  Future<void> endCall(String uuid) async {}
  @override
  Future<void> endCallByCid(String cid, {bool silent = false}) async {}
  @override
  Future<void> endAllCalls() async {}
  @override
  Future<void> setCallConnected(String uuid) async {}
  @override
  Future<void> setCallMutedByCid(String cid, bool isMuted) async {}
  @override
  Future<List<CallData>> activeCalls() async => const [];
  @override
  Future<String?> getDevicePushTokenVoIP() async => null;
  @override
  Future<void> dispose() async {}
}
