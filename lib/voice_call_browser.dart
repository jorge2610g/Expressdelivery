import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

@JS('expressWebVoiceInit')
external JSPromise<JSBoolean> _initializeVoice(
    JSNumber appID, JSString token, JSString userID, JSString userName);

@JS('expressWebVoiceSend')
external JSPromise<JSBoolean> _sendVoice(JSString callID,
    JSString peerUserID, JSString peerUserName,
    JSNumber timeout, JSString resourceID, JSString callerLabel);

@JS('expressWebVoiceRelease')
external JSBoolean _releaseVoice();

@JS('expressStreamVoiceInit')
external JSPromise<JSBoolean> _initializeStream(
    JSString apiKey, JSString token, JSString userID, JSString userName);

@JS('expressStreamVoiceStart')
external JSPromise<JSBoolean> _startStream(
    JSString callType, JSString callID, JSString peerUserName);

@JS('expressStreamVoiceRelease')
external JSBoolean _releaseStream();

/// The JavaScript Web Call Kit uses the same signed server Token04
/// and 32-character identity as the native Flutter SDK.
Future<bool> initializeExpressBrowserVoice({
  required int appID,
  required String token,
  required String userID,
  required String userName,
}) async {
  await _ensureVoiceScript();
  final value = await _initializeVoice(
      appID.toJS, token.toJS, userID.toJS, userName.toJS).toDart;
  return value.toDart;
}

Future<bool> sendExpressBrowserVoice({
  required String callID,
  required String peerUserID,
  required String peerUserName,
  required int timeoutSeconds,
  required String resourceID,
  String callerLabel = '',
}) async {
  final value = await _sendVoice(callID.toJS, peerUserID.toJS,
      peerUserName.toJS, timeoutSeconds.toJS, resourceID.toJS,
      callerLabel.toJS).toDart;
  return value.toDart;
}

void releaseExpressBrowserVoice() => _releaseVoice();

/// Stream (getstream.io): solo cuando el servidor responde provider 'stream'.
/// Usa la misma pantalla y los mismos eventos que ZEGO.
Future<bool> initializeExpressStreamVoice({
  required String apiKey,
  required String token,
  required String userID,
  required String userName,
}) async {
  await _ensureScript('expressCallUi', 'express_voice_call.js');
  await _ensureScript('expressStreamVoiceInit', 'express_stream_call.js');
  final value = await _initializeStream(
      apiKey.toJS, token.toJS, userID.toJS, userName.toJS).toDart;
  return value.toDart;
}

/// El servidor ya creó la llamada y la hizo sonar: aquí se entra a ella.
Future<bool> startExpressStreamVoice({
  required String callType,
  required String callID,
  required String peerUserName,
}) async {
  final value = await _startStream(
      callType.toJS, callID.toJS, peerUserName.toJS).toDart;
  return value.toDart;
}

void releaseExpressStreamVoice() {
  if (globalContext.has('expressStreamVoiceRelease')) _releaseStream();
}

@JS('expressWebCallActive')
external JSBoolean _callActive();

/// Hay una llamada en pantalla (timbrando o hablando), con cualquier proveedor.
bool expressBrowserCallActive() =>
    globalContext.has('expressWebCallActive') && _callActive().toDart;

/// Receives call events (accepted, declined, missed, cancelled, ended,
/// network) from the browser call script.
void setExpressBrowserVoiceEventHandler(
    void Function(String event, String detail, String callID)? handler) {
  globalContext['expressWebVoiceEvent'] = handler == null
      ? null
      : ((JSString event, JSString detail, JSString callID) =>
          handler(event.toDart, detail.toDart, callID.toDart)).toJS;
}

@JS('document')
external JSObject get _document;

/// A stale cached page can lack express_voice_call.js. When the bridge is
/// missing, load a cache-busted copy before calling it.
Future<void> _ensureVoiceScript() =>
    _ensureScript('expressWebVoiceInit', 'express_voice_call.js');

Future<void> _ensureScript(String bridge, String file) async {
  if (globalContext.has(bridge)) return;
  final script = _document.callMethod<JSObject>('createElement'.toJS, 'script'.toJS);
  script['src'] = '$file?v=${DateTime.now().millisecondsSinceEpoch}'.toJS;
  final done = Completer<void>();
  script['onload'] = (() { if (!done.isCompleted) done.complete(); }).toJS;
  script['onerror'] = (() { if (!done.isCompleted) done.complete(); }).toJS;
  (_document['head'] as JSObject).callMethod<JSAny?>('appendChild'.toJS, script);
  await done.future.timeout(const Duration(seconds: 8), onTimeout: () {});
}

/// Lets the browser call script ask who is calling: the Zego kit leaves the
/// caller's name empty on the receiving side, so Express looks it up.
void setExpressBrowserVoiceNameResolver(
    Future<String> Function(String userID)? resolver) {
  globalContext['expressWebVoiceResolveName'] = resolver == null
      ? null
      : ((JSString userID) =>
          resolver(userID.toDart).then((name) => name.toJS).toJS).toJS;
}

/// Lets the browser call script ask the server whether the call already
/// ended on the other side (safety net when Zego does not report the hang-up).
void setExpressBrowserVoiceEndedChecker(
    Future<bool> Function(String callID)? checker) {
  globalContext['expressWebVoiceCallEnded'] = checker == null
      ? null
      : ((JSString callID) =>
          checker(callID.toDart).then((ended) => ended.toJS).toJS).toJS;
}
