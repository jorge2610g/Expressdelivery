import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// La llamada en segundo plano llega como notificación y no exige «mostrar sobre
/// otras apps»: el paquete de Zego va parcheado dentro del repositorio.
void main() {
  test('Zego is vendored and the overlay gate is removed from the call notification', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(pubspec, contains('path: third_party/zego_uikit_prebuilt_call'));
    final manager = File(
      'third_party/zego_uikit_prebuilt_call/lib/src/invitation/notification/notification_manager.dart',
    ).readAsStringSync();
    final show = manager.substring(manager.indexOf('Future<bool> showInvitationNotification('));
    expect(show, isNot(contains('await hasSystemAlertWindowPermission()')));
    expect(show, contains('EXPRESS:'));
  });

  test('native incoming call screen shows Spanish button labels', () {
    final defines = File(
      'third_party/zego_uikit_prebuilt_call/lib/src/invitation/callkit/defines.dart',
    ).readAsStringSync();
    expect(defines, contains("return 'Aceptar';"));
    expect(defines, contains("return 'Rechazar';"));
    expect(defines, isNot(contains("return 'Accept';")));
    expect(defines, isNot(contains("return 'Decline';")));
  });

  _compileSdkGuard();

  test('passengers are no longer asked for overlay; only notifications', () {
    final sync = File('lib/call_overlay_sync.dart').readAsStringSync();
    final prompt = sync.substring(sync.indexOf('Future<void> promptOverlayIfNeeded('));
    expect(prompt.indexOf('if (!driver) {'), lessThan(prompt.indexOf('showDialog')));
  });
}

void _compileSdkGuard() {
  test('vendored Zego compiles against SDK 36 like the other plugins', () {
    final gradle = File('third_party/zego_uikit_prebuilt_call/android/build.gradle').readAsStringSync();
    expect(gradle, contains('compileSdkVersion 36'));
  });
}
