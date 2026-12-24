import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;

import 'call_overlay_sync.dart' show expressZegoCallsEnabled;
import 'private_voice_call.dart' show ExpressPrivateVoiceCall;
import 'services/express_service.dart';

/// Informa al servidor si la app está dentro o fuera de primer plano. Las
/// llamadas usan ese dato: si la otra persona está dentro, suena como siempre;
/// si está fuera, solo puede sonar con sobreposición de pantalla.
///
/// Se reporta al abrir, al pasar a segundo plano y con un latido cada minuto
/// mientras la app está abierta. Si la app se cierra sin avisar, la presencia
/// vence sola a los 90 segundos.
class ExpressCallPresence {
  ExpressCallPresence._();

  static Timer? _heartbeat;
  static ExpressService? _service;

  static void start(ExpressService service) {
    // Con las llamadas por internet apagadas en el admin no hay nada que avisar.
    unawaited(expressZegoCallsEnabled().then((enabled) {
      if (!enabled) return;
      _service = service;
      _heartbeat ??= Timer.periodic(
        const Duration(seconds: 60),
        (_) {
          _report(true);
          // Quien recibe queda conectado desde que hay un servicio asignado.
          unawaited(ExpressPrivateVoiceCall.instance.ensureConnectedForService());
        },
      );
      _report(true);
      // Web: conectarse a ZEGO para poder recibir llamadas.
      if (kIsWeb) unawaited(ExpressPrivateVoiceCall.instance.ensureWebReceiver());
    }));
  }

  static void stop() {
    _heartbeat?.cancel();
    _heartbeat = null;
    _report(false);
  }

  static void _report(bool foreground) {
    final service = _service;
    if (service == null) return;
    unawaited(
      service.setMyPresence(foreground: foreground).catchError((_) {}),
    );
  }
}
