// Web: las llamadas de Stream van por `voice_call_browser.dart`. La librería
// nativa (`stream_video`) no debe entrar en la compilación web.
import 'package:flutter/widgets.dart';

class ExpressStreamNativeCall {
  ExpressStreamNativeCall._();

  static final instance = ExpressStreamNativeCall._();

  bool get isActive => false;

  void attach(
    GlobalKey<NavigatorState> navigator,
    void Function(String event, String callID) report,
  ) {}

  Future<void> connect({
    required String apiKey,
    required String token,
    required String userID,
    required String userName,
    required int maxCallSeconds,
  }) async {}

  Future<void> start({
    required String callID,
    required String peerName,
  }) async {}

  Future<String?> receive(String callID, {bool accept = false}) async => null;

  Future<void> release() async {}

  Future<void> hangUp(String callID) async {}

  Future<void> callFailed() async {}
}
