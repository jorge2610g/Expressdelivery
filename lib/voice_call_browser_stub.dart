/// Android/iOS preserve the existing native ZEGOCLOUD implementation.
Future<bool> initializeExpressBrowserVoice({
  required int appID,
  required String token,
  required String userID,
  required String userName,
}) async => false;

Future<bool> sendExpressBrowserVoice({
  required String callID,
  required String peerUserID,
  required String peerUserName,
  required int timeoutSeconds,
  required String resourceID,
  String callerLabel = '',
}) async => false;

void releaseExpressBrowserVoice() {}

void setExpressBrowserVoiceEventHandler(
    void Function(String event, String detail, String callID)? handler) {}

void setExpressBrowserVoiceNameResolver(
    Future<String> Function(String userID)? resolver) {}

void setExpressBrowserVoiceEndedChecker(
    Future<bool> Function(String callID)? checker) {}
