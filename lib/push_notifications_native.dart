import 'dart:async';
import 'dart:convert';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:video_player/video_player.dart';

import 'core/account_device_cache.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_error_reporter.dart';
import 'call_push_bus.dart';
import 'core/runtime_channel.dart';
import 'core/supabase_client.dart';
import 'push_deduplication.dart';
import 'push_registration.dart';

const _firebaseApiKey =
    String.fromEnvironment('EXPRESS_FIREBASE_API_KEY');
const _firebaseAppId =
    String.fromEnvironment('EXPRESS_FIREBASE_APP_ID');
const _firebaseMessagingSenderId =
    String.fromEnvironment('EXPRESS_FIREBASE_MESSAGING_SENDER_ID');
const _firebaseProjectId =
    String.fromEnvironment('EXPRESS_FIREBASE_PROJECT_ID');
const _firebaseStorageBucket =
    String.fromEnvironment('EXPRESS_FIREBASE_STORAGE_BUCKET');

class ExpressPushEvent {
  const ExpressPushEvent({
    required this.type,
    this.notificationId,
    this.rideRequestId,
    this.offerId,
    this.zoneId,
    this.mode,
    this.deepLink,
    this.opened = false,
  });

  final String type;
  final String? notificationId;
  final String? rideRequestId;
  final String? offerId;
  final String? zoneId;
  final String? mode;
  final String? deepLink;
  final bool opened;
}

String? _pushDataValue(Map<String, dynamic> data, String key) {
  final value = data[key]?.toString().trim();
  return value == null || value.isEmpty ? null : value;
}

ExpressPushEvent _pushEventFromMessage(
  RemoteMessage message, {
  required bool opened,
}) {
  final data = message.data;
  return ExpressPushEvent(
    type: _messageType(message),
    notificationId: _pushDataValue(data, 'notification_id'),
    rideRequestId: _pushDataValue(data, 'ride_request_id'),
    offerId: _pushDataValue(data, 'offer_id'),
    zoneId: _pushDataValue(data, 'zone_id'),
    mode: _pushDataValue(data, 'mode'),
    deepLink: _pushDataValue(data, 'deep_link'),
    opened: opened,
  );
}

final StreamController<String> _foregroundPushController =
    StreamController<String>.broadcast();
final StreamController<ExpressPushEvent> _pushEventController =
    StreamController<ExpressPushEvent>.broadcast();
ExpressPushEvent? _pendingOpenedPushEvent;

void _emitPushEvent(ExpressPushEvent event) {
  if (event.opened) {
    _pendingOpenedPushEvent = event;
  }
  _foregroundPushController.add(event.type);
  _pushEventController.add(event);
}

Stream<ExpressPushEvent> expressPushEvents() => _pushEventController.stream;

ExpressPushEvent? takePendingExpressPushEvent() {
  final event = _pendingOpenedPushEvent;
  _pendingOpenedPushEvent = null;
  return event;
}

bool _firebaseReady = false;
bool _messageStreamsBound = false;
String _firebasePackageName = const String.fromEnvironment(
  'EXPRESS_FIREBASE_PACKAGE_NAME',
  defaultValue: 'com.express.usuario1',
);
FirebaseOptions? _resolvedFirebaseOptions;
final FlutterLocalNotificationsPlugin _localNotifications =
    FlutterLocalNotificationsPlugin();
bool _localNotificationsReady = false;
Timer? _alertTimer;
Timer? _alertStopTimer;

const _processedPushKeysPreference = 'express_processed_push_keys_v1';
const _processedPushKeyLimit = 96;
final Set<String> _processedPushKeysThisSession = <String>{};

String? _stablePushKey(RemoteMessage message) {
  return expressPushStableKey(
    channel: ExpressRuntimeChannel.name,
    notificationId: _pushDataValue(message.data, 'notification_id'),
    messageId: message.messageId,
  );
}

Future<bool> _claimPushMessage(RemoteMessage message, {bool opened = false}) async {
  final baseKey = _stablePushKey(message);
  // Receiving an offer and later tapping it are different events.
  // Persist independent deduplication keys so a valid tap is never rejected
  // because its notification was already displayed.
  final key = baseKey == null ? null : '${baseKey}:${opened ? 'open' : 'received'}';
  if (key == null) return true;

  if (!_processedPushKeysThisSession.add(key)) {
    return false;
  }

  try {
    await awaitAccountDeviceCacheReady();
    final preferences = await SharedPreferences.getInstance();
    final stored =
        preferences.getStringList(_processedPushKeysPreference) ?? const <String>[];
    if (stored.contains(key)) {
      return false;
    }

    final next = <String>[
      key,
      ...stored.where((value) => value != key),
    ].take(_processedPushKeyLimit).toList(growable: false);
    await preferences.setStringList(_processedPushKeysPreference, next);
    return true;
  } catch (error, stack) {
    unawaited(
      AppErrorReporter.capture(
        error,
        stack,
        source: 'push_deduplication',
        screen: 'push',
        eventName: 'PUSH_DEDUP_PERSIST_FAILED',
      ),
    );
    // If persistence is temporarily unavailable, the in-memory guard still
    // prevents duplicate handling during this process.
    return true;
  }
}

/// iPhone. Este archivo no entra en la web, así que no hace falta mirar kIsWeb.
bool get _isIOS => defaultTargetPlatform == TargetPlatform.iOS;

/// Plataforma y etiqueta con las que este teléfono registra su token.
@visibleForTesting
({String platform, String label}) expressPushDevice() => _isIOS
    ? (platform: 'ios', label: 'Express iPhone')
    : (platform: 'android', label: 'Express Android');

int _androidNotificationId(RemoteMessage message) {
  final key = _stablePushKey(message);
  if (key == null) {
    return DateTime.now().millisecondsSinceEpoch.remainder(2147483647);
  }
  return expressPushStableNotificationId(key);
}

Future<void> _handleForegroundMessage(RemoteMessage message) async {
  // Llamadas con Stream: con la app abierta suena su pantalla, sin aviso.
  // `calls_refresh` es interno (cambió el proveedor) y tampoco avisa.
  final callType = _messageType(message);
  if (callType == 'incoming_call' || callType == 'call_ended' ||
      callType == 'calls_refresh') {
    expressCallPushHandler?.call(message.data);
    return;
  }

  if (!await _claimPushMessage(message)) {
    unawaited(
      AppErrorReporter.event(
        'FCM_DUPLICATE_IGNORED',
        source: 'firebase_messaging',
        screen: 'push',
        context: {'type': _messageType(message)},
      ),
    );
    return;
  }

  final type = _messageType(message);
  unawaited(
    AppErrorReporter.event(
      'FCM_FOREGROUND_RECEIVED',
      source: 'firebase_messaging',
      screen: 'push',
      context: {'type': type},
    ),
  );

  final actionable = _isForegroundActionableType(type);
  unawaited(
    AppErrorReporter.event(
      actionable
          ? 'FCM_FOREGROUND_IN_APP_ONLY'
          : 'FCM_FOREGROUND_SYSTEM_NOTIFICATION',
      source: 'firebase_messaging',
      screen: 'push',
      context: {
        'type': type,
        'system_notification_shown': !actionable,
      },
    ),
  );

  if (!actionable) {
    await _showForegroundSystemNotification(message);
  }
  _emitPushEvent(_pushEventFromMessage(message, opened: false));
}

Future<void> _handleOpenedMessage(RemoteMessage message) async {
  // iPhone: el aviso de llamada es visible y se toca. Abre la pantalla de
  // contestar si sigue viva. En Android estos mensajes son de solo datos.
  final callType = _messageType(message);
  if (callType == 'incoming_call') {
    expressOpenedCall(message.data);
    return;
  }
  if (callType == 'call_ended') return;
  if (!await _claimPushMessage(message, opened: true)) {
    unawaited(
      AppErrorReporter.event(
        'FCM_OPENED_DUPLICATE_IGNORED',
        source: 'firebase_messaging',
        screen: 'push',
        context: {'type': _messageType(message)},
      ),
    );
    return;
  }
  _emitPushEvent(_pushEventFromMessage(message, opened: true));
}

const AndroidNotificationChannel _expressUrgentChannel =
    AndroidNotificationChannel(
  'express_urgent',
  'Viajes y ofertas Express',
  description: 'Solicitudes, ofertas y cambios importantes de tus viajes.',
  importance: Importance.max,
  playSound: true,
  enableVibration: true,
);

bool get _firebaseConfigured =>
    _firebaseApiKey.isNotEmpty &&
    _firebaseAppId.isNotEmpty &&
    _firebaseMessagingSenderId.isNotEmpty &&
    _firebaseProjectId.isNotEmpty;

FirebaseOptions get _firebaseOptions => FirebaseOptions(
      apiKey: _firebaseApiKey,
      appId: _firebaseAppId,
      messagingSenderId: _firebaseMessagingSenderId,
      projectId: _firebaseProjectId,
      storageBucket:
          _firebaseStorageBucket.isEmpty ? null : _firebaseStorageBucket,
      iosBundleId: _isIOS ? _firebasePackageName : null,
    );

/// Cada plataforma guarda su configuración aparte.
String get _firebaseClientConfigPreference => _isIOS
    ? 'express_firebase_client_config_ios_v1'
    : 'express_firebase_client_config_v1';

// iPhone sin app en Firebase todavía: no se vuelve a preguntar en cada llamada.
DateTime? _iosConfigMissingAt;
const Duration _iosConfigRetry = Duration(minutes: 10);

/// Lee la configuración Firebase guardada para este mismo paquete. Cualquier
/// error (preferencias no disponibles, JSON incompleto) devuelve null.
Future<FirebaseOptions?> _readCachedFirebaseOptions(String packageName) async {
  try {
    final preferences = await SharedPreferences.getInstance();
    final raw = preferences.getString(_firebaseClientConfigPreference);
    if (raw == null || raw.isEmpty) return null;
    final map = jsonDecode(raw);
    if (map is! Map || map['package'] != packageName) return null;
    final apiKey = map['apiKey']?.toString() ?? '';
    final appId = map['appId']?.toString() ?? '';
    final messagingSenderId = map['messagingSenderId']?.toString() ?? '';
    final projectId = map['projectId']?.toString() ?? '';
    if (apiKey.isEmpty ||
        appId.isEmpty ||
        messagingSenderId.isEmpty ||
        projectId.isEmpty) {
      return null;
    }
    final storageBucket = map['storageBucket']?.toString() ?? '';
    return FirebaseOptions(
      apiKey: apiKey,
      appId: appId,
      messagingSenderId: messagingSenderId,
      projectId: projectId,
      storageBucket: storageBucket.isEmpty ? null : storageBucket,
      iosBundleId: _isIOS ? packageName : null,
    );
  } catch (_) {
    return null;
  }
}

Future<void> _writeCachedFirebaseOptions(
  String packageName,
  String apiKey,
  String appId,
  String messagingSenderId,
  String projectId,
  String storageBucket,
) async {
  try {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(
      _firebaseClientConfigPreference,
      jsonEncode(<String, String>{
        'package': packageName,
        'apiKey': apiKey,
        'appId': appId,
        'messagingSenderId': messagingSenderId,
        'projectId': projectId,
        'storageBucket': storageBucket,
      }),
    );
  } catch (_) {
    // La caché es opcional; nunca debe bloquear Firebase.
  }
}

Future<FirebaseOptions?> _resolveFirebaseOptions() async {
  if (_firebaseConfigured) return _firebaseOptions;
  if (_resolvedFirebaseOptions != null) return _resolvedFirebaseOptions;

  // Primero la caché del dispositivo: evita que un arranque en frío de la función
  // (2–3 s, a veces más) deje Firebase sin configurar y sin token de push.
  final cached = await _readCachedFirebaseOptions(_firebasePackageName);
  if (cached != null) {
    _resolvedFirebaseOptions = cached;
    return cached;
  }

  final missing = _iosConfigMissingAt;
  if (_isIOS &&
      missing != null &&
      DateTime.now().difference(missing) < _iosConfigRetry) {
    return null;
  }

  try {
    final uri = Uri.parse(
      '$supabaseUrl/functions/v1/express-push-dispatch',
    ).replace(
      queryParameters: {
        'client_config': _isIOS ? 'ios' : 'android',
        'package': _firebasePackageName,
      },
    );
    final response = await http
        .get(uri, headers: const {'Accept': 'application/json'})
        .timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) return null;

    final raw = jsonDecode(response.body);
    if (raw is! Map || raw['found'] != true) {
      if (_isIOS) _iosConfigMissingAt = DateTime.now();
      return null;
    }

    final apiKey = raw['apiKey']?.toString() ?? '';
    final appId = raw['appId']?.toString() ?? '';
    final messagingSenderId =
        raw['messagingSenderId']?.toString() ?? '';
    final projectId = raw['projectId']?.toString() ?? '';
    final storageBucket = raw['storageBucket']?.toString() ?? '';

    if (apiKey.isEmpty ||
        appId.isEmpty ||
        messagingSenderId.isEmpty ||
        projectId.isEmpty) {
      return null;
    }

    _resolvedFirebaseOptions = FirebaseOptions(
      apiKey: apiKey,
      appId: appId,
      messagingSenderId: messagingSenderId,
      projectId: projectId,
      storageBucket: storageBucket.isEmpty ? null : storageBucket,
      iosBundleId: _isIOS ? _firebasePackageName : null,
    );
    // Guardamos la configuración del paquete para arrancar sin depender de la
    // red en el siguiente inicio. Si falla, solo se pierde la caché.
    unawaited(_writeCachedFirebaseOptions(
      _firebasePackageName,
      apiKey,
      appId,
      messagingSenderId,
      projectId,
      storageBucket,
    ));
    return _resolvedFirebaseOptions;
  } catch (error, stack) {
    unawaited(
      AppErrorReporter.capture(
        error,
        stack,
        source: 'firebase_config',
        screen: 'push',
        eventName: 'FIREBASE_CONFIG_RESOLVE_FAILED',
      ),
    );
    return null;
  }
}

String _messageType(RemoteMessage message) {
  final type = message.data['type']?.toString().trim();
  if (type != null && type.isNotEmpty) return type;
  return 'general';
}

// Estos eventos tienen una superficie accionable dentro de Express cuando
// la app está en primer plano (tarjeta de oferta / popup de solicitud).
// Deben conservar también la notificación visible de Android, pero sin repetir
// sonido/vibración: el popup/tarjeta ya reproduce la alerta dentro de la app.
const Set<String> _foregroundActionableTypes = <String>{
  'ride_request',
  'delivery_request',
  'ride_offer',
  'new_offer',
  'ride_offer_received',
};

bool _isForegroundActionableType(String type) =>
    _foregroundActionableTypes.contains(type);

Future<void> _ensureLocalNotificationsReady() async {
  if (_localNotificationsReady) return;

  const initialization = InitializationSettings(
    android: AndroidInitializationSettings('ic_stat_express'),
    // El permiso de iPhone lo pide [enablePushNotifications], nunca el arranque.
    iOS: DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    ),
  );
  await _localNotifications.initialize(
    settings: initialization,
    onDidReceiveNotificationResponse: (response) {
      final payload = response.payload;
      if (payload == null || payload.isEmpty) return;
      // A type-only payload loses the tapped ride/offer ID and forces the
      // driver to the map rather than to the requested offer. Preserve the
      // original metadata even when a local notification opens a cold app.
      try {
        final parsed = jsonDecode(payload);
        if (parsed is Map) {
          String? field(String key) {
            final raw = parsed[key]?.toString().trim();
            return raw == null || raw.isEmpty ? null : raw;
          }
          _emitPushEvent(ExpressPushEvent(
            type: field('type') ?? 'general',
            notificationId: field('notification_id'),
            rideRequestId: field('ride_request_id'),
            offerId: field('offer_id'),
            zoneId: field('zone_id'),
            mode: field('mode'),
            deepLink: field('deep_link'),
            opened: true,
          ));
          return;
        }
      } catch (_) {
        // Support local notifications produced by older installed versions.
      }
      _emitPushEvent(ExpressPushEvent(type: payload, opened: true));
    },
  );

  final android = _localNotifications
      .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
  await android?.createNotificationChannel(_expressUrgentChannel);
  _localNotificationsReady = true;
}

Future<void> _showForegroundSystemNotification(
  RemoteMessage message, {
  bool silent = false,
}) async {
  try {
    await _ensureLocalNotificationsReady();

    final notification = message.notification;
    final dataBody = message.data['body']?.toString().trim() ?? '';
    final dataTitle = message.data['title']?.toString().trim() ?? '';
    // Mensajes de datos sin texto (p. ej. señalización de llamadas del SDK de
    // voz o pings internos) no deben mostrarse como un aviso genérico vacío.
    if ((notification?.body ?? '').trim().isEmpty && dataBody.isEmpty) {
      return;
    }
    final title = notification?.title ??
        (dataTitle.isNotEmpty ? dataTitle : 'Express');
    final body = notification?.body ?? dataBody;

    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        'express_urgent',
        'Viajes y ofertas Express',
        icon: 'ic_stat_express',
        // The status-bar glyph must be monochrome. The notification itself
        // shows the full-colour official Express launcher artwork.
        largeIcon: const DrawableResourceAndroidBitmap(
          'ic_express_notification_large',
        ),
        channelDescription:
            'Solicitudes, ofertas y cambios importantes de tus viajes.',
        importance: Importance.max,
        priority: Priority.high,
        playSound: !silent,
        enableVibration: !silent,
        visibility: NotificationVisibility.public,
      ),
      iOS: DarwinNotificationDetails(
        presentBanner: true,
        presentList: true,
        presentSound: !silent,
        threadIdentifier: _pushDataValue(message.data, 'trip_id') ??
            _pushDataValue(message.data, 'ride_request_id'),
      ),
    );

    await _localNotifications.show(
      id: _androidNotificationId(message),
      title: title,
      body: body,
      notificationDetails: details,
      payload: jsonEncode(<String, dynamic>{
        'type': _messageType(message),
        'notification_id': message.data['notification_id'],
        'ride_request_id': message.data['ride_request_id'],
        'offer_id': message.data['offer_id'],
        'zone_id': message.data['zone_id'],
        'mode': message.data['mode'],
        'deep_link': message.data['deep_link'],
      }),
    );
  } catch (error, stack) {
    unawaited(
      AppErrorReporter.capture(
        error,
        stack,
        source: 'foreground_notification',
        screen: 'push',
        eventName: 'FOREGROUND_SYSTEM_NOTIFICATION_FAILED',
      ),
    );
    // La push continúa aunque el aviso local falle.
  }
}

final _registrations = PushRegistrations();

Future<bool> _registerCurrentToken(String token) async {
  final session = Supabase.instance.client.auth.currentSession;
  if (token.isEmpty || session == null) return false;
  final channel = ExpressRuntimeChannel.name;
  return _registrations.register(
    session: session.accessToken,
    channel: channel,
    token: token,
    send: () => _sendPushToken(token, () =>
        Supabase.instance.client.auth.currentSession?.accessToken == session.accessToken &&
        ExpressRuntimeChannel.name == channel),
  );
}

Future<bool> _sendPushToken(String token, bool Function() stillCurrent) async {
  try {
    // Se informa la versión instalada para que el aviso de actualización solo llegue a quienes la necesitan.
    PackageInfo? info;
    try {
      info = await PackageInfo.fromPlatform();
    } catch (_) {}
    if (!stillCurrent()) return false;
    try {
      await Supabase.instance.client.rpc(
        'register_native_push_token_v3',
        params: {
          'p_token': token,
          'p_platform': expressPushDevice().platform,
          'p_device_label': expressPushDevice().label,
          'p_channel': ExpressRuntimeChannel.name,
          'p_app_version': info?.version,
          'p_app_build': int.tryParse(info?.buildNumber ?? ''),
        },
      );
    } catch (_) {
      if (!stillCurrent()) return false;
      await Supabase.instance.client.rpc(
        'register_native_push_token_v2',
        params: {
          'p_token': token,
          'p_platform': expressPushDevice().platform,
          'p_device_label': expressPushDevice().label,
          'p_channel': ExpressRuntimeChannel.name,
        },
      );
    }
    return stillCurrent();
  } catch (error, stack) {
    unawaited(
      AppErrorReporter.capture(
        error,
        stack,
        source: 'push_token_registration',
        screen: 'push',
        eventName: 'PUSH_TOKEN_REGISTER_FAILED',
      ),
    );
    // Se vuelve a intentar en el siguiente arranque/refresco de token.
    return false;
  }
}

@pragma('vm:entry-point')
Future<void> _expressFirebaseBackgroundHandler(RemoteMessage message) async {
  // Interno de las llamadas: en segundo plano no muestra ni hace nada. Al
  // volver a la app se vuelve a preguntar el proveedor.
  if (message.data['type'] == 'calls_refresh') return;
  WidgetsFlutterBinding.ensureInitialized();
  debugPrint('[EXPRESS_DIAG] fcm_bg_enter id=${message.messageId} type=${message.data['type']} hasNotification=${message.notification != null} sentMs=${message.sentTime?.millisecondsSinceEpoch} nowMs=${DateTime.now().millisecondsSinceEpoch}');
  final options = await _resolveFirebaseOptions();
  if (options == null) return;
  if (Firebase.apps.isEmpty) {
    await Firebase.initializeApp(options: options);
  }

  // Data-only ride offers are handled by ExpressMessagingService in the native
  // Android overlay. Other background notifications remain handled by Android/FCM.
}

// A single FlutterFire initialization must be shared by callers racing at
// startup (push permission, ZEGOCLOUD, foreground token refresh).
Future<bool>? _firebaseInitializationInFlight;

Future<bool> _ensureFirebaseReady() {
  final current = _firebaseInitializationInFlight;
  if (current != null) return current;
  final future = _ensureFirebaseReadyBody();
  _firebaseInitializationInFlight = future;
  future.whenComplete(() {
    if (identical(_firebaseInitializationInFlight, future)) {
      _firebaseInitializationInFlight = null;
    }
  });
  return future;
}

Future<bool> _ensureFirebaseReadyBody() async {
  try {
    final options = await _resolveFirebaseOptions();
    if (options == null) {
      // iPhone sin Firebase configurado: la app sigue sin avisos y sin ruido.
      if (_isIOS) return false;
      unawaited(
        AppErrorReporter.warning(
          'FirebaseOptions no disponibles.',
          source: 'firebase_init',
          screen: 'push',
          eventName: 'FIREBASE_OPTIONS_UNAVAILABLE',
        ),
      );
      return false;
    }

    if (!_firebaseReady) {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp(options: options);
      }
      FirebaseMessaging.onBackgroundMessage(
        _expressFirebaseBackgroundHandler,
      );
      _firebaseReady = true;
      if (_isIOS) {
        // Con la app abierta manda [_handleForegroundMessage], como en Android:
        // el sistema no muestra ni suena por su cuenta.
        await FirebaseMessaging.instance
            .setForegroundNotificationPresentationOptions(
          alert: false,
          badge: false,
          sound: false,
        );
      }

      // Las notificaciones locales son complementarias. Un fallo al preparar
      // el canal Android no debe impedir que Firebase obtenga permisos/token.
      unawaited(
        _ensureLocalNotificationsReady().catchError((Object error, StackTrace stack) {
          AppErrorReporter.capture(
            error,
            stack,
            source: 'local_notifications_init',
            screen: 'push',
            eventName: 'LOCAL_NOTIFICATIONS_INIT_FAILED',
          );
        }),
      );
    }

    if (!_messageStreamsBound) {
      _messageStreamsBound = true;

      FirebaseMessaging.onMessage.listen((message) {
        unawaited(_handleForegroundMessage(message));
      });

      FirebaseMessaging.onMessageOpenedApp.listen((message) {
        unawaited(_handleOpenedMessage(message));
      });

      FirebaseMessaging.instance.onTokenRefresh.listen((token) {
        unawaited(_registerCurrentToken(token));
      });

      final initialMessage =
          await FirebaseMessaging.instance.getInitialMessage();
      if (initialMessage != null) {
        scheduleMicrotask(() {
          unawaited(_handleOpenedMessage(initialMessage));
        });
      }
    }

    return true;
  } catch (error, stack) {
    unawaited(
      AppErrorReporter.capture(
        error,
        stack,
        source: 'firebase_init',
        screen: 'push',
        eventName: 'FIREBASE_INIT_FAILED',
      ),
    );
    return false;
  }
}

Future<void> initializePushPlatform({String? packageName}) async {
  if (packageName != null && packageName.trim().isNotEmpty) {
    _firebasePackageName = packageName.trim();
    _resolvedFirebaseOptions = null;
  }
  try {
    await _ensureFirebaseReady();
  } catch (error, stack) {
    unawaited(
      AppErrorReporter.capture(
        error,
        stack,
        source: 'push_platform_init',
        screen: 'push',
        eventName: 'PUSH_PLATFORM_INIT_FAILED',
      ),
    );
    // La app debe seguir arrancando aunque Firebase todavía no esté configurado.
  }
}

Future<String> pushPermissionState() async {
  bool? androidEnabled;
  try {
    final android = _localNotifications
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
    androidEnabled = await android?.areNotificationsEnabled();
    if (androidEnabled == true) return 'granted';
  } catch (error, stack) {
    unawaited(
      AppErrorReporter.capture(
        error,
        stack,
        source: 'notification_permission_state',
        screen: 'push',
        eventName: 'ANDROID_NOTIFICATION_STATE_FAILED',
      ),
    );
  }

  try {
    if (!await _ensureFirebaseReady()) {
      return androidEnabled == false ? 'not_granted' : 'unsupported';
    }
    final settings =
        await FirebaseMessaging.instance.getNotificationSettings();
    switch (settings.authorizationStatus) {
      case AuthorizationStatus.authorized:
        return 'granted';
      case AuthorizationStatus.denied:
      case AuthorizationStatus.deniedPermanently:
        return 'denied';
      case AuthorizationStatus.notDetermined:
      // Provisional = avisos mudos en iPhone: falta pedir el permiso normal.
      case AuthorizationStatus.provisional:
        return 'default';
    }
  } catch (error, stack) {
    unawaited(
      AppErrorReporter.capture(
        error,
        stack,
        source: 'notification_permission_state',
        screen: 'push',
        eventName: 'FCM_NOTIFICATION_STATE_FAILED',
      ),
    );
    return androidEnabled == false ? 'not_granted' : 'unsupported';
  }
}

Future<String?> _refreshInvalidNativeToken(String? token) async {
  if (token == null || token.isEmpty) return token;

  try {
    final rows = await Supabase.instance.client
        .from('native_push_tokens')
        .select('active')
        .eq('token', token)
        .limit(1);

    final backendMarkedInvalid =
        rows.isNotEmpty && rows.first['active'] == false;
    if (!backendMarkedInvalid) return token;

    unawaited(
      AppErrorReporter.event(
        'FCM_TOKEN_SELF_HEAL_STARTED',
        source: 'push_token_registration',
        screen: 'push',
      ),
    );

    await FirebaseMessaging.instance.deleteToken();
    await Future<void>.delayed(const Duration(milliseconds: 250));
    final replacement = await FirebaseMessaging.instance.getToken();

    if (replacement != null && replacement.isNotEmpty) {
      unawaited(
        AppErrorReporter.event(
          'FCM_TOKEN_SELF_HEAL_REPLACED',
          source: 'push_token_registration',
          screen: 'push',
        ),
      );
      return replacement;
    }
  } catch (error, stack) {
    unawaited(
      AppErrorReporter.capture(
        error,
        stack,
        source: 'push_token_registration',
        screen: 'push',
        eventName: 'FCM_TOKEN_SELF_HEAL_FAILED',
      ),
    );
  }

  return token;
}

/// iPhone: Apple entrega su token (APNs) un momento después del permiso y sin
/// él Firebase no da el suyo. Espera con reintentos, sin insistir para siempre.
@visibleForTesting
Future<bool> expressWaitForApnsToken(
  Future<String?> Function() read, {
  int attempts = 10,
  Duration delay = const Duration(seconds: 1),
}) async {
  for (var attempt = 1; attempt <= attempts; attempt++) {
    try {
      final token = await read();
      if (token != null && token.isNotEmpty) return true;
    } catch (_) {
      // Todavía no está listo.
    }
    if (attempt < attempts) await Future<void>.delayed(delay);
  }
  return false;
}

Future<bool> enablePushNotifications(String accessToken) async {
  try {
    // Android 13+ requiere disparar explícitamente POST_NOTIFICATIONS.
    // Esta petición no depende de que Firebase esté completamente listo.
    bool? androidGranted;
    try {
      if (!_isIOS) await _ensureLocalNotificationsReady();
      final android = _localNotifications
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>();
      androidGranted = await android?.requestNotificationsPermission();

      if (!_isIOS) {
        unawaited(
          AppErrorReporter.event(
            'ANDROID_NOTIFICATION_PERMISSION_RESULT',
            source: 'push_permission',
            screen: 'push',
            context: {'granted': androidGranted},
          ),
        );
      }
    } catch (error, stack) {
      unawaited(
        AppErrorReporter.capture(
          error,
          stack,
          source: 'push_permission',
          screen: 'push',
          eventName: 'ANDROID_NOTIFICATION_PERMISSION_REQUEST_FAILED',
        ),
      );
    }

    if (androidGranted == false) return false;

    if (!await _ensureFirebaseReady()) return false;

    final settings = await FirebaseMessaging.instance.requestPermission(
      alert: true,
      badge: true,
      sound: true,
      provisional: false,
    );

    if (settings.authorizationStatus != AuthorizationStatus.authorized &&
        settings.authorizationStatus != AuthorizationStatus.provisional) {
      return false;
    }

    // Sin token de Apple se deja para después: `onTokenRefresh` lo registra.
    if (_isIOS &&
        !await expressWaitForApnsToken(
          FirebaseMessaging.instance.getAPNSToken,
        )) {
      return false;
    }

    var token = await FirebaseMessaging.instance.getToken();
    token = await _refreshInvalidNativeToken(token);
    if (token == null || token.isEmpty) {
      unawaited(
        AppErrorReporter.warning(
          'Firebase no devolvió token FCM.',
          source: 'push_token_registration',
          screen: 'push',
          eventName: 'FCM_TOKEN_EMPTY',
        ),
      );
      return false;
    }

    if (!await _registerCurrentToken(token)) return false;
    unawaited(
      AppErrorReporter.event(
        'FCM_TOKEN_REGISTERED',
        source: 'push_token_registration',
        screen: 'push',
      ),
    );
    return true;
  } catch (error, stack) {
    unawaited(
      AppErrorReporter.capture(
        error,
        stack,
        source: 'push_permission',
        screen: 'push',
        eventName: 'ENABLE_PUSH_NOTIFICATIONS_FAILED',
      ),
    );
    return false;
  }
}

Future<void> disablePushNotifications(String accessToken) async {
  try {
    if (!await _ensureFirebaseReady()) return;
    final token = await FirebaseMessaging.instance.getToken();
    if (token != null && token.isNotEmpty) {
      try {
        await Supabase.instance.client.rpc(
          'unregister_native_push_token',
          params: {'p_token': token},
        );
      } catch (_) {}
    }
    await FirebaseMessaging.instance.deleteToken();
  } catch (_) {}
}

VideoPlayerController? _alertPlayer;
int _alertGeneration = 0;

/// Sonido de marca de Express con la app abierta. `SystemSound.click` depende
/// del ajuste «sonidos al tocar» y suele quedar mudo; por eso se reproduce el
/// audio propio (bucle para la oferta del conductor, una vez para el aviso corto).
Future<void> _playExpressAlertAudio(int generation, bool shortNotice) async {
  final controller = VideoPlayerController.asset(
    shortNotice
        ? 'assets/sounds/express_aviso.wav'
        : 'assets/sounds/express_oferta.wav',
  );
  try {
    await controller.initialize();
    if (generation != _alertGeneration) {
      await controller.dispose();
      return;
    }
    _alertPlayer = controller;
    await controller.setLooping(!shortNotice);
    await controller.setVolume(1.0);
    await controller.play();
  } catch (_) {
    if (identical(_alertPlayer, controller)) _alertPlayer = null;
    try {
      await controller.dispose();
    } catch (_) {}
    if (generation == _alertGeneration) {
      unawaited(SystemSound.play(SystemSoundType.click));
    }
  }
}

void startExpressAlertSound({int durationSeconds = 15}) {
  stopExpressAlertSound();
  final seconds = durationSeconds.clamp(1, 30);
  final generation = _alertGeneration;

  unawaited(HapticFeedback.mediumImpact());
  unawaited(_playExpressAlertAudio(generation, seconds <= 3));
  _alertTimer = Timer.periodic(
    const Duration(milliseconds: 900),
    (_) => unawaited(HapticFeedback.mediumImpact()),
  );
  _alertStopTimer = Timer(
    Duration(seconds: seconds),
    stopExpressAlertSound,
  );
}

void stopExpressAlertSound() {
  _alertGeneration++;
  _alertTimer?.cancel();
  _alertTimer = null;
  _alertStopTimer?.cancel();
  _alertStopTimer = null;
  final player = _alertPlayer;
  _alertPlayer = null;
  if (player != null) {
    unawaited(() async {
      try {
        await player.pause();
        await player.dispose();
      } catch (_) {}
    }());
  }
}

Stream<String> expressForegroundPushEvents() {
  return _foregroundPushController.stream;
}
