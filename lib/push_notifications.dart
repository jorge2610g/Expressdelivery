import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'push_notifications_stub.dart'
    if (dart.library.html) 'push_notifications_web.dart'
    if (dart.library.io) 'push_notifications_native.dart' as platform;

export 'push_notifications_stub.dart'
    if (dart.library.html) 'push_notifications_web.dart'
    if (dart.library.io) 'push_notifications_native.dart';

/// Este aparato deja de recibir avisos antes de cerrar la sesión. Al volver a
/// entrar se registra otra vez. Con mala conexión no retrasa el cierre: el
/// servidor también da de baja los aparatos sin sesión abierta.
Future<void> stopPushBeforeSignOut() async {
  final token = Supabase.instance.client.auth.currentSession?.accessToken;
  if (token == null || token.isEmpty) return;
  try {
    await platform
        .disablePushNotifications(token)
        .timeout(const Duration(seconds: 5));
  } catch (_) {}
}
