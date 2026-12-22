import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'app_error_reporter.dart';

const MethodChannel _channel = MethodChannel('express/floating_offers');

/// Registra por qué cerró Android la app las últimas veces. Un cierre nativo no
/// pasa por los avisos de error de Flutter: sin esto no deja rastro. Cada cierre
/// se registra una sola vez; en web y iOS no hace nada.
Future<void> reportAndroidExits() async {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
  final List<Object?> exits;
  try {
    exits = await _channel.invokeListMethod<Object?>('takeLastExits') ?? const [];
  } catch (_) {
    return;
  }
  for (final raw in exits) {
    if (raw is! Map) continue;
    final exit = Map<String, dynamic>.from(raw);
    final stack = exit.remove('stack')?.toString();
    final at = DateTime.fromMillisecondsSinceEpoch(
      (exit['atMillis'] as num?)?.toInt() ?? 0,
      isUtc: true,
    ).toIso8601String();
    final reason = exit['reason']?.toString() ?? 'unknown';
    final message = '$reason $at';
    if (const {'crash', 'crash_native', 'anr'}.contains(reason)) {
      await AppErrorReporter.capture(
        message,
        stack == null ? null : StackTrace.fromString(stack),
        source: 'android_process',
        eventName: 'ANDROID_LAST_EXIT',
        context: exit,
      );
    } else {
      await AppErrorReporter.event(
        'ANDROID_LAST_EXIT',
        source: 'android_process',
        message: message,
        context: exit,
      );
    }
  }
}
