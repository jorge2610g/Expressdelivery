import 'dart:io';

import 'package:expressdelivery/call_push_bus.dart';
import 'package:expressdelivery/push_notifications_native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  String read(String path) => File(path).readAsStringSync();
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  test('cada teléfono registra su plataforma', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    expect(expressPushDevice(), (platform: 'android', label: 'Express Android'));
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    expect(expressPushDevice(), (platform: 'ios', label: 'Express iPhone'));
  });

  test('el token de Apple se espera con reintentos y sin insistir siempre',
      () async {
    var reads = 0;
    expect(
      await expressWaitForApnsToken(() async {
        if (++reads == 1) throw StateError('apns-token-not-set');
        return reads < 3 ? null : 'apns';
      }, delay: Duration.zero),
      isTrue,
    );
    expect(reads, 3);
    reads = 0;
    expect(
      await expressWaitForApnsToken(() async {
        reads++;
        return null;
      }, attempts: 4, delay: Duration.zero),
      isFalse,
    );
    expect(reads, 4);
  });

  test('el aviso de llamada tocado se entrega una sola vez', () {
    var calls = 0;
    expressOpenedCallHandler = () => calls++;
    addTearDown(() => expressOpenedCallHandler = null);
    expressOpenedCall({'type': 'incoming_call', 'call_id': 'c_1'});
    expect(calls, 1);
    expect(takeExpressOpenedCall()?['call_id'], 'c_1');
    expect(takeExpressOpenedCall(), isNull);
  });

  test('iPhone: configuración aparte, permiso solo al activar y sin doble sonido',
      () {
    final native = read('lib/push_notifications_native.dart');
    expect(native, contains("'client_config': _isIOS ? 'ios' : 'android'"));
    expect(native, contains("'express_firebase_client_config_ios_v1'"));
    expect(native, contains("'express_firebase_client_config_v1'"));
    expect(native, contains('requestAlertPermission: false'));
    expect(native, contains('presentSound: !silent'));
    expect(native, contains('if (_isIOS) return false;'));
  });

  test('iPhone: ZEGO no pide el permiso mudo ni se queda con los toques', () {
    final plugin = read('third_party/zego_uikit_prebuilt_call/ios/Classes/ZegoUIKitCallPlugin.m');
    expect(plugin, isNot(contains('requestAuthorizationWithOptions')));
    expect(plugin, isNot(contains('center.delegate')));
    expect(read('lib/push_notifications_native.dart'),
        matches(RegExp(r"AuthorizationStatus\.provisional:\s+return 'default'")));
  });

  test('el envío a Android no pasa por el bloque de iPhone', () {
    final fn = read('supabase/functions/express-push-dispatch/index.ts');
    final loop = fn.substring(fn.indexOf('for (const device of nativeTokens)'));
    expect(loop.indexOf('await sendIos(device);'),
        lessThan(loop.indexOf('if (device.platform !== "android") continue;')));
    final ios = fn.substring(fn.indexOf('const sendIos'),
        fn.indexOf('for (const device of nativeTokens)'));
    expect(ios, contains('tripFields.alert !== "1" || await statusNoticeSent()'));
    expect(ios, isNot(contains('android:')));
    expect(ios, isNot(contains('presentation')));
  });
}
