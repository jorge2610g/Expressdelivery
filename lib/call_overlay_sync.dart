import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/supabase_client.dart';
import 'driver_floating_offers.dart';
import 'services/express_service.dart';
import 'stream_call_android.dart';
import 'stream_native_call_stub.dart'
    if (dart.library.io) 'stream_native_call.dart';

/// Último estado confirmado por el servidor. Evita escrituras repetidas en cada
/// vuelta a primer plano; se refresca como máximo cada 6 horas.
class _DriverPushState {
  static bool? enabled;
  static String? token;
  static DateTime? confirmedAt;
}

const _driverPushRefresh = Duration(hours: 6);

/// Conductor: guarda por token la barra efectiva (permiso AND opción activa).
/// Solo marca el estado como sincronizado cuando el servidor lo confirma. Si falla
/// cualquier paso, el servidor trata el token como desconocido: notificación normal.
Future<void> syncDriverPushOverlayState(
  ExpressService service, {
  bool force = false,
}) async {
  try {
    final granted = await isOverlayGranted();
    final barOn = await DriverFloatingOfferSettings(accountId: service.userId).isEnabled();
    final enabled = granted && barOn;
    final token = await FirebaseMessaging.instance.getToken();
    if (token == null || token.isEmpty) return;

    final now = DateTime.now();
    final unchanged = _DriverPushState.enabled == enabled &&
        _DriverPushState.token == token &&
        _DriverPushState.confirmedAt != null &&
        now.difference(_DriverPushState.confirmedAt!) < _driverPushRefresh;
    if (unchanged && !force) return;

    final confirmed = await service.setPushTokenOverlayState(token: token, enabled: enabled);
    if (!confirmed) return;
    _DriverPushState.enabled = enabled;
    _DriverPushState.token = token;
    _DriverPushState.confirmedAt = now;
  } catch (_) {
    // Sin token, sin migración o sin red: se reintenta en el próximo cambio de estado.
  }
}

/// Cierre de sesión (sin ExpressService): el token de este dispositivo deja de tener barra.
Future<void> clearDriverPushOverlayStateWith() async {
  try {
    final token = await FirebaseMessaging.instance.getToken();
    if (token != null && token.isNotEmpty) {
      await Supabase.instance.client.rpc(
        'set_push_token_overlay_state',
        params: {'p_token': token, 'p_enabled': false},
      );
    }
  } catch (_) {
    // Sin escritura, el servidor ve un estado caducado y usa notificación normal.
  }
  _DriverPushState.enabled = null;
  _DriverPushState.token = null;
  _DriverPushState.confirmedAt = null;
}

/// Al cerrar sesión, el token de este dispositivo deja de tener barra.
Future<void> clearDriverPushOverlayState(ExpressService service) async {
  try {
    final token = await FirebaseMessaging.instance.getToken();
    if (token != null && token.isNotEmpty) {
      await service.setPushTokenOverlayState(token: token, enabled: false);
    }
  } catch (_) {
    // Si no se puede escribir, el servidor ve un estado caducado y usa notificación normal.
  }
  _DriverPushState.enabled = null;
  _DriverPushState.token = null;
  _DriverPushState.confirmedAt = null;
}

const _floatingChannel = MethodChannel('express/floating_offers');

/// Lee el permiso real de sobreposición de pantalla (Android).
Future<bool> isOverlayGranted() async {
  try {
    return await _floatingChannel.invokeMethod<bool>('hasPermission') ?? false;
  } catch (_) {
    return false;
  }
}

/// Opción explícita del conductor: encender o apagar la burbuja desde la pantalla de
/// permisos. Es la única vía que registra la preferencia; abrir Ajustes de Android no
/// la registra. Después sincroniza el estado por token.
Future<void> setBubbleEnabledByDriver(ExpressService service, bool enabled) async {
  await DriverFloatingOfferSettings(accountId: service.userId).setEnabled(enabled);
  await syncDriverPushOverlayState(service, force: true);
}

/// Abre los ajustes de Android donde el usuario activa la sobreposición. Solo se
/// llama tras un toque del usuario; nunca de forma automática.
Future<void> openOverlayPermissionSettings() async {
  try {
    await _floatingChannel.invokeMethod<void>('openPermissionSettings');
  } catch (_) {}
}

/// Permiso de notificaciones de Android: es lo único que necesita una llamada por
/// internet en segundo plano. La notificación de llamada abre la app con un toque o
/// con «Contestar» y NO requiere «mostrar sobre otras apps».
Future<bool> callNotificationsGranted() async {
  try {
    return await Permission.notification.isGranted;
  } catch (_) {
    return false;
  }
}

/// Guarda en el servidor si este teléfono puede recibir la llamada en segundo plano
/// (permiso de notificaciones, ya no sobreposición) y devuelve ese estado. Las
/// columnas `overlay_enabled`/`internet_calls_enabled` conservan su nombre por
/// compatibilidad con la ruta del servidor. Solo escribe si cambió.
Future<bool> syncOverlayCallPreference(ExpressService service) async {
  try {
    final granted = await callNotificationsGranted();
    final prefs = await service.myCallPreferences();
    final stored = prefs['overlay_enabled'] == true;
    final storedInternet = prefs['internet_calls_enabled'] == true;
    if (stored == granted && storedInternet == granted) return granted;
    await service.setMyCallPreferences(
      overlayEnabled: granted,
      internetCallsEnabled: granted,
      sharePhoneForCalls: false,
    );
    return granted;
  } catch (_) {
    // Sin sesión o sin canal nativo: se reintenta en el próximo cambio.
    return false;
  }
}

/// Devuelve true solo la primera vez que se pregunta para este viaje, y lo recuerda.
/// Así, reabrir la app no vuelve a preguntar, y se respeta la respuesta.
/// Pasajero y conductor llevan recuerdos separados.
Future<bool> claimTripOverlayPrompt(String tripId, {bool driver = false}) async {
  final key = driver ? 'overlay_prompted_trip_id_driver' : 'overlay_prompted_trip_id';
  final prefs = await SharedPreferences.getInstance();
  if (prefs.getString(key) == tripId) return false;
  await prefs.setString(key, tripId);
  return true;
}

/// Llamadas por internet (ZEGO) encendidas para esta cuenta: interruptor por alcance
/// (entorno + país + zona) «zego_calls_enabled». Si no se puede leer, se asume apagado:
/// no se pide sobreposición de pantalla.
Future<bool> expressZegoCallsEnabled() async {
  try {
    final on = await supabase
        .rpc('feature_switch_enabled_v1', params: {'p_key': 'zego_calls_enabled'});
    return on == true;
  } catch (_) {
    return false;
  }
}

/// Llamadas con Stream en este teléfono (Android o iPhone) para esta cuenta. Si
/// no se puede leer, se asume apagado y no se pide nada nuevo.
Future<bool> expressStreamCallsEnabled() async {
  if (kIsWeb ||
      (defaultTargetPlatform != TargetPlatform.android &&
          defaultTargetPlatform != TargetPlatform.iOS)) {
    return false;
  }
  if (!await expressZegoCallsEnabled()) return false;
  try {
    final on = await supabase
        .rpc('feature_switch_enabled_v1', params: {'p_key': 'stream_calls_enabled'});
    return on == true;
  } catch (_) {
    return false;
  }
}

/// Permisos de la llamada al empezar un viaje: primero las notificaciones y
/// después la pantalla completa. El micrófono no: se pide al llamar o contestar.
/// Devuelve true si salió la hoja.
Future<bool> promptStreamCallPermissions(
  BuildContext context, {
  Future<bool> Function() notificationsGranted = callNotificationsGranted,
  Future<void> Function()? requestNotifications,
  bool Function()? callActive,
}) async {
  if (!await notificationsGranted()) {
    await (requestNotifications ?? () => Permission.notification.request())();
  }
  // Nunca encima de una llamada.
  final active = callActive ?? () => ExpressStreamNativeCall.instance.isActive;
  if (!context.mounted || active()) return false;
  return offerCallLockScreen(context);
}

/// Pregunta al usuario si quiere activar la sobreposición, explicando para qué
/// sirve. Es opcional: «No» deja el viaje normal. «Sí» abre los ajustes para que
/// el usuario la active él mismo. Solo se llama al empezar un viaje.
Future<void> promptOverlayIfNeeded(
  BuildContext context,
  ExpressService service, {
  bool driver = false,
}) async {
  if (await expressStreamCallsEnabled()) {
    if (!context.mounted) return;
    final shown = await promptStreamCallPermissions(context);
    if (context.mounted) unawaited(syncOverlayCallPreference(service));
    // Conductor: con la hoja ya puesta, en este viaje no se suma la burbuja.
    if (shown || !driver) return;
    if (!context.mounted) return;
  }
  // Pasajero: ya no se pide sobreposición. La llamada en segundo plano llega como
  // notificación del teléfono; solo se pide el permiso de notificaciones (cuadro
  // normal del sistema, una vez por viaje). El conductor conserva su burbuja.
  // iPhone no tiene burbuja flotante: el conductor sigue igual que el pasajero.
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) driver = false;
  if (!driver) {
    if (!await expressZegoCallsEnabled()) return;
    if (!await callNotificationsGranted()) {
      await Permission.notification.request();
    }
    if (context.mounted) unawaited(syncOverlayCallPreference(service));
    return;
  }
  if (await isOverlayGranted()) return;
  if (!context.mounted) return;
  final activate = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Ventana flotante'),
      content: const Text(
        'Puede mostrar la burbuja sobre otras aplicaciones cuando Express está en segundo plano. Es opcional y depende de los permisos del teléfono.\n\nSi no la activas, la burbuja queda apagada.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('No, ahora no'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: const Text('Acceso a la burbuja flotante'),
        ),
      ],
    ),
  );
  if (activate == true && context.mounted) {
    // Solo abre el permiso del teléfono. La burbuja se activa aparte, con su interruptor.
    await openOverlayPermissionSettings();
  }
  if (context.mounted) {
    unawaited(syncOverlayCallPreference(service));
  }
}
