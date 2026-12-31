import 'parcel_wording.dart';
import 'call_caller_label.dart';
import 'express_call_page.dart';
import 'friendly_app_error.dart';
import 'call_overlay_sync.dart' show expressZegoCallsEnabled;
import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart'
    show kIsWeb, defaultTargetPlatform, TargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show MethodChannel;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:zego_uikit_prebuilt_call/zego_uikit_prebuilt_call.dart';
import 'package:zego_uikit_signaling_plugin/zego_uikit_signaling_plugin.dart';

import 'app_error_reporter.dart';
import 'call_push_bus.dart';
import 'core/runtime_channel.dart';
import 'core/session_closed_guard.dart';
import 'core/supabase_client.dart';
import 'services/express_service.dart';
import 'voice_call_error_message.dart';
import 'voice_call_policy.dart';
import 'voice_call_browser_stub.dart'
    if (dart.library.js_interop) 'voice_call_browser.dart' as browser_voice;
import 'stream_native_call_stub.dart'
    if (dart.library.io) 'stream_native_call.dart';

/// Contacto de la otra persona del viaje, para llamada normal.
class _CounterpartContact {
  final String name;
  final String? phone;
  const _CounterpartContact({required this.name, this.phone});
}

/// Marca del mapa que describe un pedido/envío (no un viaje) para `startTripCall`.
const String deliveryCallMarker = 'is_delivery_call';

/// Describe un pedido de restaurante / envío activo con la forma de un viaje:
/// el cliente hace de «pasajero» y el repartidor de «conductor». Así la llamada
/// por internet (ZEGO), el plan B de llamada normal y la pantalla de llamada son
/// los mismos del taxi; solo cambian los datos.
Map<String, dynamic> deliveryCallTarget({
  required String deliveryId,
  required String customerId,
  required String courierId,
}) =>
    <String, dynamic>{
      'id': deliveryId,
      'passenger_id': customerId,
      'driver_id': courierId,
      deliveryCallMarker: true,
    };

class ExpressPrivateVoiceCall {
  ExpressPrivateVoiceCall._();

  static final ExpressPrivateVoiceCall instance = ExpressPrivateVoiceCall._();

  GlobalKey<NavigatorState>? _navigatorKey;
  bool _initialized = false;
  String? _initializedSupabaseUserId;
  int? _appID;
  String? _zegoUserID;
  Timer? _tokenRefreshTimer;
  Future<void>? _syncing;
  final ZegoUIKitSignalingPlugin _signalingPlugin =
      ZegoUIKitSignalingPlugin();
  bool _systemCallingUiReady = false;
  // Preview +155: call-start feedback is Dart-only and safe for Shorebird OTA.
  bool _startingTripCall = false;
  bool _sessionClosed = false;
  OverlayEntry? _connectingCallOverlay;
  Timer? _connectingCallTimeoutTimer;
  int _tripCallAttempt = 0;
  String? _activeCallLogID;
  String? _webCallLogID;
  // Proveedor de la sesión en curso: 'stream' o 'zegocloud'.
  String? _provider;
  // Última vez que el servidor confirmó el proveedor conectado.
  DateTime? _providerSeenAt;
  // Último proveedor que respondió el servidor: se sabe antes de conectar.
  static const String _providerPreference = 'express_call_provider';
  static const MethodChannel _callActions = MethodChannel('express/call_actions');
  // El bootstrap anota con qué proveedor puede recibir esta persona; el servidor
  // lo exige reciente (6 h). Pasada 1 h se vuelve a preguntar si hay un servicio
  // en curso: así quien quedó en ZEGO vuelve solo a Stream, y al revés.
  static const Duration _providerRefresh = Duration(hours: 1);

  static const Duration _tripCallStepTimeout = Duration(seconds: 20);
  static const Duration _connectingCallUiTimeout = Duration(seconds: 20);

  final VoiceConnectionMemory _memory = VoiceConnectionMemory();

  /// Último error de conexión que informó ZEGO en el intento en curso.
  String? _signalingError;
  String? _lastServiceKey;

  bool get initialized => _initialized;

  // Call Kit init() can complete before ZIM actually logs in.  Treat the
  // plugin connection state (not merely _initialized/isInit) as authoritative.
  bool get _nativeSignalingConnected =>
      _signalingPlugin.getConnectionState().toString() ==
      'ZegoSignalingPluginConnectionState.connected';

  /// Espera la conexión real (12 s; 4 s si ya se sabe del cupo agotado) y
  /// corta en cuanto ZEGO rechaza el ingreso.
  Future<bool> _waitForNativeSignalingConnected() async {
    if (kIsWeb) return true;
    final checks = _memory.monthlyLimitActive ? 10 : 30;
    for (var check = 0; check < checks; check++) {
      if (_nativeSignalingConnected) return true;
      if (classifyVoiceFailure(_signalingError) != VoiceFailureKind.other) {
        break;
      }
      await Future<void>.delayed(const Duration(milliseconds: 400));
    }
    return _nativeSignalingConnected;
  }

  void _noteMonthlyLimit(Object? error) {
    if (!_memory.noteMonthlyLimit()) return;
    unawaited(AppErrorReporter.warning(
      'ZEGO monthly active users limit reached',
      source: 'private_voice_call',
      eventName: 'zego_monthly_limit_reached',
      context: {'code': voiceFailureCode(error)},
    ));
  }

  /// Un solo error de conexión por arranque, con estado y código.
  Future<void> _reportConnectionFailure(Object error, StackTrace stack) async {
    final cause = _signalingError ?? error;
    if (classifyVoiceFailure(cause) == VoiceFailureKind.monthlyLimit) {
      _noteMonthlyLimit(cause);
      return;
    }
    if (!_memory.noteConnectionFailure()) return;
    await AppErrorReporter.capture(
      error,
      stack,
      source: 'private_voice_call',
      eventName: 'zego_session_sync_failed',
      fatal: false,
      context: {
        'connection_state':
            kIsWeb ? 'web' : _signalingPlugin.getConnectionState().toString(),
        'code': voiceFailureCode(cause),
      },
    );
  }

  /// ¿Hay un viaje, envío o pedido con repartidor en curso (como cliente o como
  /// conductor)? Es lo que decide si vale la pena conectarse.
  Future<bool> _hasActiveCallableService(String userId) async {
    final channel = ExpressRuntimeChannel.name;
    final trips = await supabase
        .from('trips')
        .select('id')
        .eq('channel', channel)
        .inFilter('status', voiceActiveTripStatuses)
        .or('passenger_id.eq.$userId,driver_id.eq.$userId')
        .limit(1);
    if (trips.isNotEmpty) return true;
    final deliveries = await supabase
        .from('delivery_requests')
        .select('id')
        .eq('channel', channel)
        .inFilter('status', voiceActiveDeliveryStatuses)
        .not('courier_id', 'is', null)
        .or('customer_id.eq.$userId,courier_id.eq.$userId')
        .limit(1);
    return deliveries.isNotEmpty;
  }

  /// Aviso de las pantallas: apareció un servicio con las dos partes asignadas.
  /// Se conecta una vez por servicio, para que quien recibe pueda sonar.
  void noteActiveService(String? serviceKey) {
    if (serviceKey == null || serviceKey == _lastServiceKey) return;
    _lastServiceKey = serviceKey;
    _memory.newService();
    // El cupo agotado es de ZEGO: el servidor puede responder ya con Stream.
    if (_callSupport.isNotEmpty) _memory.refreshed();
    _providerSeenAt = null;
    unawaited(ensureConnectedForService());
  }

  /// El servidor avisó que cambió el proveedor. Solo conecta con un servicio en
  /// curso y respeta una llamada activa.
  Future<void> _refreshProvider() async {
    await _syncing;
    _memory.refreshed();
    _providerSeenAt = null;
    await ensureConnectedForService();
  }

  /// Reintento automático (latido): no hace nada si ya está conectado, si el
  /// cupo está agotado o si un intento reciente falló.
  Future<void> ensureConnectedForService() async {
    final session = supabase.auth.currentSession;
    if (session == null || _memory.automaticRetryBlocked) return;
    final seen = _providerSeenAt;
    // Donde solo hay ZEGO no hay proveedor que volver a preguntar.
    final stale = _callSupport.isNotEmpty &&
        (seen == null || DateTime.now().difference(seen) > _providerRefresh);
    if (_initialized &&
        _initializedSupabaseUserId == session.user.id &&
        (kIsWeb || _provider == 'stream' || _nativeSignalingConnected) &&
        !stale) {
      return;
    }
    await syncForSession();
  }

  void attachNavigator(GlobalKey<NavigatorState> navigatorKey) {
    _navigatorKey = navigatorKey;
    if (!kIsWeb) {
      ZegoUIKitPrebuiltCallInvitationService().setNavigatorKey(navigatorKey);
      ExpressStreamNativeCall.instance.attach(navigatorKey, _onStreamEvent);
      expressCallPushHandler = _onCallPush;
      expressOpenedCallHandler = () => unawaited(consumeCallAction());
      _callActions.setMethodCallHandler((call) async {
        if (call.method == 'callActionAvailable') await consumeCallAction();
        if (call.method == 'hangUp') {
          final args = call.arguments;
          final callID = args is Map ? args['callId']?.toString() ?? '' : '';
          await ExpressStreamNativeCall.instance.hangUp(callID);
        }
      });
    }
  }

  void _onStreamEvent(String event, String callID) {
    unawaited(
      _invoke({'action': 'event', 'callID': callID, 'event': event})
          .catchError((_) => <String, dynamic>{}),
    );
  }

  void _onCallPush(Map<String, dynamic> data) {
    if (data['type'] == 'calls_refresh') {
      unawaited(_refreshProvider());
      return;
    }
    final callID = data['call_id']?.toString() ?? '';
    final expires =
        int.tryParse(data['expires_at_millis']?.toString() ?? '') ?? 0;
    if (data['type'] != 'incoming_call' ||
        callID.isEmpty ||
        expires <= DateTime.now().millisecondsSinceEpoch) {
      return;
    }
    unawaited(handleIncomingCall(callID));
  }

  /// «Contestar» o el toque en el aviso de llamada (también en frío). Android
  /// lo entrega una sola vez; sin sesión se deja para después.
  Future<void> consumeCallAction() async {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
      await _consumeOpenedCall();
      return;
    }
    if (kIsWeb ||
        defaultTargetPlatform != TargetPlatform.android ||
        supabase.auth.currentSession == null) {
      return;
    }
    try {
      final raw = await _callActions.invokeMethod<Object?>('consumeCallAction');
      if (raw is! Map) return;
      final callID = raw['callId']?.toString() ?? '';
      if (callID.isEmpty) return;
      await handleIncomingCall(callID, action: raw['action']?.toString());
    } catch (_) {
      // Sin el canal nativo no hay aviso que atender.
    }
  }

  /// iPhone: se tocó el aviso de llamada (también en frío). Sin CallKit no hay
  /// «Contestar» en el aviso: se abre la pantalla si la llamada sigue viva.
  Future<void> _consumeOpenedCall() async {
    if (supabase.auth.currentSession == null) return;
    final data = takeExpressOpenedCall();
    final callID = data?['call_id']?.toString() ?? '';
    if (callID.isEmpty) return;
    final expires =
        int.tryParse(data?['expires_at_millis']?.toString() ?? '') ?? 0;
    if (expires <= DateTime.now().millisecondsSinceEpoch) {
      final context = _navigatorKey?.currentContext;
      if (context != null && context.mounted) {
        _message(context, 'La llamada ya terminó.');
      }
      return;
    }
    await handleIncomingCall(callID, action: 'open');
  }

  /// Llamada de Stream avisada por FCM ([action] null) o por la notificación.
  Future<void> handleIncomingCall(String callID, {String? action}) async {
    if (supabase.auth.currentSession == null) return;
    String? problem;
    try {
      if (!_initialized || _provider != 'stream') {
        await syncForSession(force: true);
      }
      problem = _provider == 'stream'
          ? await ExpressStreamNativeCall.instance
              .receive(callID, accept: action == 'accept')
              .timeout(_tripCallStepTimeout * 2)
          : 'No se pudo conectar la llamada.';
    } catch (error, stack) {
      problem = 'No se pudo conectar la llamada.';
      unawaited(AppErrorReporter.capture(
        error, stack,
        source: 'private_voice_call',
        eventName: 'stream_incoming_call_failed',
        fatal: false,
      ));
    }
    if (action == 'accept' && problem != null) {
      await ExpressStreamNativeCall.instance.callFailed();
    }
    final context = _navigatorKey?.currentContext;
    if (action != null && problem != null && context != null && context.mounted) {
      _message(context, problem);
    }
  }

  /// The sender is the Express passenger, so use the existing private
  /// participant-to-participant voice call. The recipient is an external
  /// number, so let the device open its regular phone dialer.
  /// Do not use the private call provider for external numbers.
  Future<void> chooseParcelCallTarget({
    required BuildContext context,
    required ExpressService service,
    required Map<String, dynamic> trip,
  }) async {
    final ride = trip['ride_requests'];
    final contacts = ride is Map
        ? Map<String, dynamic>.from(ride)
        : const <String, dynamic>{};
    final recipientPhone =
        contacts['parcel_recipient_phone']?.toString().trim() ?? '';
    final recipientName =
        contacts['parcel_recipient_name']?.toString().trim() ?? '';
    final senderName =
        contacts['parcel_sender_name']?.toString().trim() ?? '';
    final isActive = const {
      'driver_assigned', 'driver_arriving', 'driver_waiting', 'in_progress'
    }.contains(trip['status']?.toString());
    if (!isActive) {
      _message(context,
          'Las llamadas están disponibles hasta finalizar el ${parcelNoun(currency: ExpressParcelWording.currencyOf(trip))}.');
      return;
    }

    final target = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: false,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('¿A quién quieres llamar?',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              const SizedBox(height: 10),
              ListTile(
                leading: const Icon(Icons.call_rounded),
                title: const Text('Llamar al remitente'),
                subtitle: Text(senderName.isEmpty
                  ? 'Llamada privada dentro de Express'
                  : '$senderName · Llamada privada dentro de Express'),
                onTap: () => Navigator.pop(sheetContext, 'sender'),
              ),
              ListTile(
                leading: const Icon(Icons.phone_iphone_rounded),
                title: const Text('Llamar al destinatario'),
                subtitle: Text(recipientPhone.isEmpty
                  ? 'El destinatario no tiene teléfono disponible'
                  : recipientName.isEmpty
                    ? 'Abrir teléfono del dispositivo'
                    : '$recipientName · Abrir teléfono del dispositivo'),
                enabled: recipientPhone.isNotEmpty,
                onTap: () => Navigator.pop(sheetContext, 'recipient'),
              ),
            ],
          ),
        ),
      ),
    );

    if (target == null || !context.mounted) return;
    if (target == 'sender') {
      // The sender was already chosen here and the tile says "private call
      // inside Express", so do not ask again how to call.
      await startTripCall(
          context: context, service: service, trip: trip, askMethod: false);
      return;
    }
    if (target == 'recipient') {
      final phone = recipientPhone.replaceAll(RegExp(r'[^0-9+]'), '');
      if (RegExp(r'\d').allMatches(phone).length < 7) {
        _message(context, 'El número del destinatario no es válido.');
        return;
      }
      try {
        final opened = await launchUrl(
          Uri(scheme: 'tel', path: phone),
          mode: kIsWeb ? LaunchMode.platformDefault
              : LaunchMode.externalApplication,
        );
        if (!opened && context.mounted) {
          _message(context, 'No se pudo abrir la aplicación Teléfono.');
        }
      } catch (error) {
        if (context.mounted) {
          _message(context, friendlyActionError('No se pudo abrir la llamada', error));
        }
      }
    }
  }

  Future<void> prepareSystemCallingUI() async {
    // ZEGO Flutter Call Kit is Android/iOS only. In browsers the JS
    // Zego Web Call Kit handles invitations and incoming call UI.
    if (kIsWeb) return;
    // iPhone sin CallKit ni VoIP en esta versión: ZEGO (solo emergencia) suena
    // con la app abierta, sin registrar la pantalla del sistema.
    if (defaultTargetPlatform == TargetPlatform.iOS) return;
    if (_systemCallingUiReady) return;
    final navigatorKey = _navigatorKey;
    if (navigatorKey == null) {
      await AppErrorReporter.warning(
        'ZEGO system calling UI skipped: navigator key missing',
        source: 'private_voice_call',
        eventName: 'zego_system_calling_ui_missing_navigator',
      );
      return;
    }

    try {
      final invitationService = ZegoUIKitPrebuiltCallInvitationService();
      invitationService.setNavigatorKey(navigatorKey);
      await invitationService.useSystemCallingUI([_signalingPlugin]);
      _systemCallingUiReady = true;
      await AppErrorReporter.event(
        'zego_system_calling_ui_ready',
        source: 'private_voice_call',
        message: 'ZEGOCLOUD system calling UI registered',
      );
    } catch (error, stack) {
      await AppErrorReporter.capture(
        error,
        stack,
        source: 'private_voice_call',
        eventName: 'zego_system_calling_ui_failed',
        fatal: false,
      );
    }
  }

  ZegoUIKitPrebuiltCallInvitationEvents get _invitationEvents =>
      ZegoUIKitPrebuiltCallInvitationEvents(
        onError: (error) {
          // El rechazo del ingreso lo registra la conexión (una sola vez).
          final detail = '${error.method} ${error.message}';
          if (error.method == 'connectUser' ||
              classifyVoiceFailure(detail) != VoiceFailureKind.other) {
            _signalingError = detail;
            if (classifyVoiceFailure(detail) == VoiceFailureKind.monthlyLimit) {
              _noteMonthlyLimit(detail);
            }
            return;
          }
          unawaited(
            AppErrorReporter.capture(
              StateError('ZEGOCLOUD invitation error: $error'),
              StackTrace.current,
              source: 'private_voice_call',
              eventName: 'zego_invitation_error',
              fatal: false,
            ),
          );
        },
        onOutgoingCallSent: (
          callID,
          caller,
          callType,
          callees,
          customData,
        ) {
          unawaited(
            AppErrorReporter.event(
              'zego_outgoing_call_sent',
              source: 'private_voice_call',
              message: 'ZEGOCLOUD accepted outgoing invitation',
              context: {
                'call_id': callID,
                'callee_count': callees.length,
                'call_type': callType.toString(),
              },
            ),
          );
        },
        onIncomingCallReceived: (
          callID,
          caller,
          callType,
          callees,
          customData,
        ) {
          unawaited(
            AppErrorReporter.event(
              'zego_incoming_call_received',
              source: 'private_voice_call',
              message: 'ZEGOCLOUD incoming invitation received',
              context: {
                'call_id': callID,
                'callee_count': callees.length,
                'call_type': callType.toString(),
              },
            ),
          );
        },
      );

  Future<Map<String, dynamic>> _invoke(Map<String, dynamic> body) async {
    final response = await supabase.functions.invoke(
      'zego-call',
      body: <String, dynamic>{
        ...body,
        'channel': ExpressRuntimeChannel.name,
      },
    );
    final data = response.data;
    if (data is! Map) {
      throw StateError('El servicio de llamadas devolvió una respuesta inválida.');
    }
    final result = Map<String, dynamic>.from(data);
    if (result['ok'] == false) {
      final message = result['message']?.toString().trim();
      throw StateError(
        message == null || message.isEmpty
            ? 'No se pudo preparar la llamada privada.'
            : message,
      );
    }
    return result;
  }

  ZegoUIKitPrebuiltCallConfig _voiceCallConfig(
    ZegoCallInvitationData invitationData,
  ) {
    final config = ZegoUIKitPrebuiltCallConfig.oneOnOneVoiceCall();
    config.turnOnCameraWhenJoining = false;
    config.turnOnMicrophoneWhenJoining = true;
    config.useSpeakerWhenJoining = false;
    config.audioVideoView = ZegoCallAudioVideoViewConfig(
      showCameraStateOnView: false,
      showMicrophoneStateOnView: false,
      showUserNameOnView: true,
      showAvatarInAudioMode: true,
      showSoundWavesInAudioMode: false,
      showWaitingCallAcceptAudioVideoView: false,
      showLocalUser: false,
      showOnlyCameraMicrophoneOpened: false,
    );
    config.topMenuBar = ZegoCallTopMenuBarConfig(
      isVisible: false,
      buttons: const <ZegoCallMenuBarButtonName>[],
    );
    config.bottomMenuBar = ZegoCallBottomMenuBarConfig(
      isVisible: true,
      hideAutomatically: false,
      hideByClick: false,
      maxCount: 3,
      buttons: const <ZegoCallMenuBarButtonName>[
        ZegoCallMenuBarButtonName.toggleMicrophoneButton,
        ZegoCallMenuBarButtonName.switchAudioOutputButton,
        ZegoCallMenuBarButtonName.hangUpButton,
      ],
    );
    // Misma pantalla que la web: Express dibuja el cronómetro y los botones.
    config.bottomMenuBar = ZegoCallBottomMenuBarConfig(
      isVisible: false,
      buttons: const <ZegoCallMenuBarButtonName>[],
    );
    config.duration = ZegoCallDurationConfig(isVisible: false);
    final inviter = invitationData.inviter;
    final other = (inviter != null && inviter.id != _zegoUserID)
        ? inviter
        : (invitationData.invitees.isEmpty ? null : invitationData.invitees.first);
    config.foreground = ExpressActiveCallOverlay(peerName: other?.name ?? '');
    return config;
  }

  ZegoCallInvitationInnerText _spanishInvitationText() =>
      ZegoCallInvitationInnerText(
        incomingVoiceCallDialogTitle: 'Llamada de Express',
        // Zego no reemplaza %0 en este aviso (salía «%0 te está llamando»).
        incomingVoiceCallDialogMessage: 'Te está llamando por Express',
        incomingVoiceCallPageTitle: '%0',
        incomingVoiceCallPageMessage: 'Llamada de voz de tu viaje',
        incomingCallPageDeclineButton: 'Rechazar',
        incomingCallPageAcceptButton: 'Aceptar',
        outgoingCallPageACancelButton: 'Cancelar',
        outgoingVoiceCallPageMessage: 'Llamando…',
        permissionConfirmDialogTitle: 'Permitir que %0',
        systemAlertWindowConfirmDialogSubTitle:
            'muestre llamadas sobre otras aplicaciones',
        permissionConfirmDialogAllowButton: 'Permitir',
        permissionConfirmDialogDenyButton: 'No permitir',
        permissionConfirmDialogCancelButton: 'Cancelar',
        permissionConfirmDialogOKButton: 'Aceptar',
        callingToolbarMicrophoneButtonText: 'Micrófono',
        callingToolbarMicrophoneOnButtonText: 'Micrófono',
        callingToolbarMicrophoneOffButtonText: 'Micrófono apagado',
        callingToolbarSpeakerButtonText: 'Altavoz',
        callingToolbarSpeakerOnButtonText: 'Altavoz',
        callingToolbarSpeakerOffButtonText: 'Auricular',
      );

  /// En la web, quien recibe la llamada debe estar conectado a ZEGO antes de
  /// que le llamen. Hasta ahora solo se conectaba quien llamaba, y el otro
  /// lado nunca sonaba. Se conecta una vez por sesión y no repite si ya está.
  Future<void> ensureWebReceiver() async {
    if (!kIsWeb) return;
    final session = supabase.auth.currentSession;
    if (session == null) return;
    if (_initialized && _initializedSupabaseUserId == session.user.id) return;
    try {
      await syncForSession();
    } catch (error, stack) {
      unawaited(AppErrorReporter.capture(
        error, stack,
        source: 'private_voice_call',
        eventName: 'zego_web_receiver_failed',
        fatal: false,
      ));
    }
  }

  /// Conecta solo si hay un servicio en curso; con [force] (la persona tocó
  /// «Llamar») conecta siempre.
  Future<void> syncForSession({bool force = false}) {
    final pending = _syncing;
    if (pending != null) {
      if (!force) return pending;
      return pending.then((_) => syncForSession(force: true));
    }
    final completer = Completer<void>();
    _syncing = completer.future;
    () async {
      try {
        final session = supabase.auth.currentSession;
        if (session == null) {
          _lastServiceKey = null;
          await uninitialize();
          return;
        }

        // Do not tear down an active audio call during Android resume.
        if (!kIsWeb &&
            (ZegoUIKitPrebuiltCallInvitationService().isInCalling ||
                ExpressStreamNativeCall.instance.isActive)) {
          return;
        }
        // En la web tampoco: cambiar de proveedor colgaría la llamada.
        if (kIsWeb && browser_voice.expressBrowserCallActive()) return;

        // Llamadas por internet apagadas en el admin: no se conecta con ZEGO
        // ni se pide nada al servidor (evita miles de errores al día).
        if (!await expressZegoCallsEnabled()) {
          await uninitialize();
          return;
        }

        // La sesión de otra cuenta nunca se conserva.
        if (_initialized && _initializedSupabaseUserId != session.user.id) {
          await uninitialize();
        }

        // Las cuentas que van por Stream no registran la pantalla de ZEGO.
        if (await _lastProvider() != 'stream') await prepareSystemCallingUI();

        // Sin servicio en curso no se pide token ni se conecta (cupo mensual
        // de ZEGO). Lo ya conectado se deja como está.
        if (!force &&
            (_memory.monthlyLimitActive ||
                !await _hasActiveCallableService(session.user.id))) {
          return;
        }

        await _connect(session.user.id);
      } catch (error, stack) {
        // Calls are additive. A provider/configuration problem must never block
        // the main Express ride experience.
        if (isSessionClosedError(error)) _sessionClosed = true;
        await _reportConnectionFailure(error, stack);
        await uninitialize();
      } finally {
        completer.complete();
        _syncing = null;
      }
    }();
    return completer.future;
  }

  /// Pide el token y conecta. Un token rechazado (6000105) se renueva una vez.
  Future<void> _connect(String supabaseUserId, {bool retried = false}) async {
    _signalingError = null;
    final result = await _invoke({'action': 'bootstrap', ..._callSupport});
    if (result['configured'] == true && result['provider'] == 'stream') {
      await _connectStream(result, supabaseUserId);
      return;
    }
    final configured = result['configured'] == true;
    final appID = int.tryParse(result['appID']?.toString() ?? '');
    final token = result['token']?.toString() ?? '';
    final userID = result['userID']?.toString() ?? '';
    final userName = callerDisplayName(result['userName']?.toString());

    if (!configured ||
        appID == null ||
        token.isEmpty ||
        userID.isEmpty) {
      await uninitialize();
      return;
    }

    if (kIsWeb) {
      // Separate Web SDK, with the same signed Token04 identity from the
      // zego-call server. Never call the native Flutter ZEGO engine.
      await _leaveStream();
      browser_voice.setExpressBrowserVoiceEventHandler(_onWebCallEvent);
      browser_voice.setExpressBrowserVoiceNameResolver(_resolveWebPeerName);
      browser_voice.setExpressBrowserVoiceEndedChecker(_webCallEnded);
      final ready = await browser_voice.initializeExpressBrowserVoice(
        appID: appID,
        token: token,
        userID: userID,
        userName: userName,
      );
      if (!ready) throw StateError('Web voice SDK not ready');
      _initialized = true;
      _initializedSupabaseUserId = supabaseUserId;
      _appID = appID;
      _zegoUserID = userID;
      _provider = 'zegocloud';
      _providerSeenAt = DateTime.now();
      _scheduleTokenRefresh(result);
      _memory.connected();
      return;
    }

    await _leaveStream();
    await _rememberProvider('zegocloud');
    await prepareSystemCallingUI();

    if (_initialized &&
        _initializedSupabaseUserId == supabaseUserId &&
        _appID == appID &&
        _zegoUserID == userID) {
      if (await _waitForNativeSignalingConnected()) {
        await ZegoUIKitPrebuiltCallController().room.renewToken(token);
        _providerSeenAt = DateTime.now();
        _scheduleTokenRefresh(result);
        return;
      }
      // ZIM can silently disconnect (e.g. 50131 / 6000121).
      // Never pretend that renewing a disconnected session logged in.
      await AppErrorReporter.warning(
        'ZEGO signaling disconnected; reinitializing invitation service',
        source: 'private_voice_call',
        eventName: 'zego_signaling_reconnect_attempt',
      );
    }

    await uninitialize();

    final navigatorKey = _navigatorKey;
    if (navigatorKey != null) {
      ZegoUIKitPrebuiltCallInvitationService().setNavigatorKey(navigatorKey);
    }

    await ZegoUIKitPrebuiltCallInvitationService().init(
      appID: appID,
      token: token,
      userID: userID,
      userName: userName,
      plugins: [_signalingPlugin],
      // Android call notifications must be eligible to show over the
      // lock screen while Express is backgrounded. ZEGO owns the UI.
      notificationConfig: ZegoCallInvitationNotificationConfig(
        androidNotificationConfig: ZegoCallAndroidNotificationConfig(
          // Sin pantalla completa: Android abriría sus ajustes y Google Play lo restringe a llamadas.
          showOnLockedScreen: false,
          showOnFullScreen: false,
        ),
      ),
      config: ZegoCallInvitationConfig(
        // ZEGO shows background calls only while "display over other apps"
        // (SYSTEM_ALERT_WINDOW) is granted; init() asks the user for it.
        // Session sync must not request microphone during app startup.
        // startTripCall checks and requests it before sending an invite.
        // An empty list overrides the SDK default (camera + microphone).
        permissions: const <ZegoCallInvitationPermission>[],
      ),
      requireConfig: _voiceCallConfig,
      uiConfig: expressInvitationUIConfig(),
      ringtoneConfig: ZegoCallRingtoneConfig(
        incomingCallPath: 'assets/sounds/express_llamada_entrante.wav',
        outgoingCallPath: 'assets/sounds/express_llamada_saliente.wav',
      ),
      innerText: _spanishInvitationText(),
      invitationEvents: _invitationEvents,
    );

    if (!await _waitForNativeSignalingConnected()) {
      if (!retried &&
          classifyVoiceFailure(_signalingError) ==
              VoiceFailureKind.invalidToken) {
        await uninitialize();
        return _connect(supabaseUserId, retried: true);
      }
      throw StateError(
        'No se pudo conectar la sesión de llamadas ZEGO del usuario.',
      );
    }
    _memory.connected();
    _initialized = true;
    _initializedSupabaseUserId = supabaseUserId;
    _appID = appID;
    _zegoUserID = userID;
    _provider = 'zegocloud';
    _providerSeenAt = DateTime.now();
    _scheduleTokenRefresh(result);
  }

  /// Lo que esta plataforma sabe usar además de ZEGO (web, Android y iPhone).
  Map<String, dynamic> get _callSupport {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
      return const {
        'supports': ['stream'],
        'platform': 'ios',
      };
    }
    if (!kIsWeb && defaultTargetPlatform != TargetPlatform.android) {
      return const {};
    }
    return const {
      'supports': ['stream'],
      'platform': kIsWeb ? 'web' : 'android',
    };
  }

  Future<String?> _lastProvider() async {
    try {
      return (await SharedPreferences.getInstance())
          .getString(_providerPreference);
    } catch (_) {
      return null;
    }
  }

  Future<void> _rememberProvider(String provider) async {
    try {
      await (await SharedPreferences.getInstance())
          .setString(_providerPreference, provider);
    } catch (_) {}
  }

  /// Conecta (o renueva el token de) la sesión de Stream.
  Future<void> _connectStream(
    Map<String, dynamic> result,
    String supabaseUserId,
  ) async {
    final apiKey = result['apiKey']?.toString() ?? '';
    final token = result['token']?.toString() ?? '';
    final userID = result['userID']?.toString() ?? '';
    final userName = callerDisplayName(result['userName']?.toString());
    if (apiKey.isEmpty || token.isEmpty || userID.isEmpty) {
      throw StateError('La sesión privada de llamada está incompleta.');
    }
    if (kIsWeb) {
      if (_provider == 'zegocloud') browser_voice.releaseExpressBrowserVoice();
      browser_voice.setExpressBrowserVoiceEventHandler(_onWebCallEvent);
      browser_voice.setExpressBrowserVoiceNameResolver(_resolveWebPeerName);
      browser_voice.setExpressBrowserVoiceEndedChecker(_webCallEnded);
      _provider = 'stream';
      final ready = await browser_voice
          .initializeExpressStreamVoice(
            apiKey: apiKey,
            token: token,
            userID: userID,
            userName: userName,
          )
          .timeout(_tripCallStepTimeout);
      if (!ready) throw StateError('Web voice SDK not ready');
    } else {
      // Primero se suelta ZEGO, si estaba conectado.
      if (_provider != 'stream') await uninitialize();
      await _rememberProvider('stream');
      _provider = 'stream';
      await ExpressStreamNativeCall.instance
          .connect(
            apiKey: apiKey,
            token: token,
            userID: userID,
            userName: userName,
            maxCallSeconds:
                int.tryParse(result['maxCallSeconds']?.toString() ?? '') ??
                    5 * 60,
          )
          .timeout(_tripCallStepTimeout);
    }
    _initialized = true;
    _initializedSupabaseUserId = supabaseUserId;
    _appID = null;
    _zegoUserID = userID;
    _providerSeenAt = DateTime.now();
    _scheduleTokenRefresh(result);
    _memory.connected();
  }

  /// El servidor volvió a ZEGO (interruptor apagado): se suelta Stream.
  Future<void> _leaveStream() async {
    if (_provider != 'stream') return;
    if (kIsWeb) {
      browser_voice.releaseExpressStreamVoice();
    } else {
      await ExpressStreamNativeCall.instance.release();
    }
    _initialized = false;
    _providerSeenAt = null;
    _provider = null;
  }

  void _scheduleTokenRefresh(Map<String, dynamic> result) {
    _tokenRefreshTimer?.cancel();
    final ttl = int.tryParse(result['tokenExpiresInSeconds']?.toString() ?? '') ??
        6 * 60 * 60;
    final refreshAfter = Duration(
      seconds: ttl > 600 ? ttl - 300 : (ttl * 0.8).round(),
    );
    _tokenRefreshTimer = Timer(refreshAfter, () {
      unawaited(syncForSession());
    });
  }

  Future<void> uninitialize() async {
    _tokenRefreshTimer?.cancel();
    _tokenRefreshTimer = null;
    if (kIsWeb) {
      browser_voice.releaseExpressBrowserVoice();
      browser_voice.releaseExpressStreamVoice();
      _provider = null;
      _providerSeenAt = null;
      _initialized = false;
      _initializedSupabaseUserId = null;
      _appID = null;
      _zegoUserID = null;
      return;
    }
    await ExpressStreamNativeCall.instance.release();
    _provider = null;
    _providerSeenAt = null;
    if (_initialized || ZegoUIKitPrebuiltCallInvitationService().isInit) {
      try {
        await ZegoUIKitPrebuiltCallInvitationService().uninit();
      } catch (_) {}
    }
    _initialized = false;
    _initializedSupabaseUserId = null;
    _appID = null;
    _zegoUserID = null;
  }

  bool _isTripCallAttemptActive(int attempt) =>
      _startingTripCall && _tripCallAttempt == attempt;

  void _showConnectingCallOverlay(
    BuildContext context, {
    required int attempt,
    required String tripID,
    Future<void> Function()? onTimedOut,
  }) {
    _hideConnectingCallOverlay();
    if (!context.mounted) return;

    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;

    final entry = OverlayEntry(
      builder: (_) => _ExpressCallConnectingOverlay(
        timeout: _connectingCallUiTimeout,
        onCancel: () => _cancelTripCallAttempt(
          context: context,
          attempt: attempt,
          tripID: tripID,
          timedOut: false,
        ),
      ),
    );
    _connectingCallOverlay = entry;
    overlay.insert(entry);

    _connectingCallTimeoutTimer = Timer(_connectingCallUiTimeout, () {
      _cancelTripCallAttempt(
        context: context,
        attempt: attempt,
        tripID: tripID,
        timedOut: true,
      );
      if (onTimedOut != null) unawaited(onTimedOut());
    });
  }

  void _hideConnectingCallOverlay() {
    _connectingCallTimeoutTimer?.cancel();
    _connectingCallTimeoutTimer = null;
    final entry = _connectingCallOverlay;
    _connectingCallOverlay = null;
    try {
      entry?.remove();
    } catch (_) {}
  }

  /// Logs web call events (accepted, declined, missed, cancelled, ended)
  /// on the private call row, and network cuts as app events.
  /// Name of whoever is calling, found with our own data (the Zego kit leaves
  /// it empty for the receiving side). Empty means "unknown".
  Future<String> _resolveWebPeerName(String zegoUserID) async {
    try {
      final result = await _invoke({
        'action': 'peer_name',
        'peerUserID': zegoUserID,
      });
      return result['name']?.toString() ?? '';
    } catch (_) {
      return '';
    }
  }

  /// True when the server already knows the call ended (the other side hung
  /// up). The browser script asks this while a call is active.
  Future<bool> _webCallEnded(String callID) async {
    try {
      final result = await _invoke({'action': 'status', 'callID': callID});
      return result['ended'] == true;
    } catch (_) {
      return false;
    }
  }

  void _onWebCallEvent(String event, String detail, String callID) {
    if (event == 'network') {
      unawaited(AppErrorReporter.event(
        'zego_web_network_issue',
        source: 'private_voice_call',
        message: detail,
      ));
      return;
    }
    final callLogID = _webCallLogID;
    final hasLog = callLogID != null && callLogID.isNotEmpty;
    if (!hasLog && callID.isEmpty) return;
    if (event != 'accepted') _webCallLogID = null;
    unawaited(
      _invoke({
        'action': 'event',
        if (hasLog) 'callLogID': callLogID else 'callID': callID,
        'event': event,
      }).catchError((_) => <String, dynamic>{}),
    );
  }

  void _cancelTripCallAttempt({
    required BuildContext context,
    required int attempt,
    required String tripID,
    required bool timedOut,
  }) {
    if (!_isTripCallAttemptActive(attempt)) return;

    final callLogID = _activeCallLogID;
    _activeCallLogID = null;
    _tripCallAttempt++;
    _startingTripCall = false;
    _hideConnectingCallOverlay();

    if (callLogID != null && callLogID.isNotEmpty) {
      unawaited(
        _invoke({
          'action': 'event',
          'callLogID': callLogID,
          'event': 'cancelled',
        }).catchError((_) => <String, dynamic>{}),
      );
    }

    unawaited(
      AppErrorReporter.event(
        timedOut
            ? 'zego_call_connecting_timeout'
            : 'zego_call_connecting_cancelled',
        source: 'private_voice_call',
        message: timedOut
            ? 'Private call connecting UI timed out'
            : 'Private call connecting UI cancelled by user',
        context: {'trip_id': tripID},
      ),
    );

    if (!context.mounted) return;
    _message(
      context,
      timedOut
          ? 'La llamada tardó demasiado en conectar. Intenta nuevamente.'
          : 'Llamada cancelada.',
    );
  }

  /// Número y nombre de la otra persona del viaje (solo participantes, viaje activo).
  Future<_CounterpartContact?> _counterpartContact(
    String tripID, {
    bool delivery = false,
  }) async {
    try {
      final row = await supabase.rpc(
        delivery ? 'delivery_counterpart_phone' : 'trip_counterpart_phone',
        params: delivery
            ? {'p_delivery_id': tripID}
            : {'p_trip_id': tripID},
      );
      if (row is! Map) return null;
      final phone = row['phone']?.toString().trim() ?? '';
      return _CounterpartContact(
        name: row['name']?.toString().trim() ?? '',
        phone: phone.isEmpty ? null : phone,
      );
    } catch (error, stack) {
      unawaited(AppErrorReporter.capture(
        error, stack,
        source: 'private_voice_call',
        eventName: 'counterpart_contact_failed',
        fatal: false,
      ));
      return null;
    }
  }

  /// Muestra el número y ofrece llamar por el teléfono del dispositivo.
  Future<void> _offerPhoneCall(
    BuildContext context, {
    required _CounterpartContact? counterpart,
  }) async {
    final phone = counterpart?.phone;
    if (counterpart == null || phone == null) {
      _message(context, 'Esta persona no tiene un número registrado. Puedes escribirle por el chat del viaje.');
      return;
    }
    final name = counterpart.name.isEmpty ? 'la otra persona' : counterpart.name;
    final call = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('¿Quieres llamar a $name?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Este es su número de teléfono:'),
            const SizedBox(height: 10),
            SelectableText(
              phone,
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cerrar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Llamar'),
          ),
        ],
      ),
    );
    if (call != true || !context.mounted) return;
    final digits = phone.replaceAll(RegExp(r'[^0-9+]'), '');
    try {
      final opened = await launchUrl(
        Uri(scheme: 'tel', path: digits),
        mode: kIsWeb ? LaunchMode.platformDefault : LaunchMode.externalApplication,
      );
      if (!opened && context.mounted) {
        _message(context, 'No se pudo abrir la aplicación Teléfono.');
      }
    } catch (error) {
      if (context.mounted) {
        _message(context, friendlyActionError('No se pudo abrir la llamada', error));
      }
    }
  }

  /// Llamada normal (teléfono del dispositivo) a la otra persona del viaje.
  Future<void> callCounterpartByPhone({
    required BuildContext context,
    required Map<String, dynamic> trip,
  }) async {
    final tripID = trip['id']?.toString() ?? '';
    if (tripID.isEmpty) {
      _message(context, 'No encontramos el viaje para iniciar la llamada.');
      return;
    }
    final counterpart = await _counterpartContact(
      tripID,
      delivery: trip[deliveryCallMarker] == true,
    );
    if (!context.mounted) return;
    await _offerPhoneCall(context, counterpart: counterpart);
  }

  /// Llamada normal a un número externo (destinatario de un envío).
  Future<void> dialExternalNumber(BuildContext context, String rawPhone) async {
    final phone = rawPhone.replaceAll(RegExp(r'[^0-9+]'), '');
    if (RegExp(r'\d').allMatches(phone).length < 7) {
      _message(context, 'El número del destinatario no es válido.');
      return;
    }
    try {
      final opened = await launchUrl(
        Uri(scheme: 'tel', path: phone),
        mode: kIsWeb ? LaunchMode.platformDefault : LaunchMode.externalApplication,
      );
      if (!opened && context.mounted) {
        _message(context, 'No se pudo abrir la aplicación Teléfono.');
      }
    } catch (error) {
      if (context.mounted) {
        _message(context, friendlyActionError('No se pudo abrir la llamada', error));
      }
    }
  }

  Future<void> startTripCall({
    required BuildContext context,
    required ExpressService service,
    required Map<String, dynamic> trip,
    bool askMethod = true,
    bool allowPhoneFallback = true,
  }) async {
    final tripID = trip['id']?.toString() ?? '';
    if (tripID.isEmpty) {
      _message(context, 'No encontramos el viaje para iniciar la llamada.');
      return;
    }

    if (_startingTripCall) return;

    // Orden: 1) llamada por internet si ambos tienen sobreposición y la opción
    // activa; 2) plan B con llamada normal si el otro compartió su número;
    // 3) si nada es posible, se ofrece el chat del viaje.
    final passengerID = trip['passenger_id']?.toString() ?? '';
    final driverID = trip['driver_id']?.toString() ?? '';
    final counterpartID = service.userId == passengerID ? driverID : passengerID;
    if (counterpartID.isEmpty) {
      _message(context, 'No encontramos a la otra persona de este viaje.');
      return;
    }
    Map<String, dynamic> route;
    try {
      route = await service
          .callRouteForCounterpart(counterpartID)
          .timeout(_tripCallStepTimeout);
    } catch (error, stack) {
      unawaited(AppErrorReporter.capture(
        error, stack,
        source: 'private_voice_call',
        eventName: 'call_route_failed',
        fatal: false,
      ));
      if (context.mounted) {
        _message(
            context,
            isSessionClosedError(error)
                ? kSessionClosedCallNotice
                : error is TimeoutException
                ? 'Tu conexión está lenta. Intenta de nuevo o escríbele por el chat.'
                : 'No pudimos preparar la llamada. Intenta de nuevo.');
      }
      return;
    }
    if (!context.mounted) return;
    final zegoAvailable = route['route'] == 'internet';
    final isDelivery = trip[deliveryCallMarker] == true;
    final counterpart = await _counterpartContact(tripID, delivery: isDelivery);
    if (!context.mounted) return;
    if (!zegoAvailable) {
      // ZEGO apagado, o la otra persona no está disponible por internet:
      // se ofrece la llamada normal con su número registrado, salvo que el
      // interruptor de la llamada normal esté apagado.
      if (!allowPhoneFallback) {
        _message(context,
            'La llamada por internet no está disponible ahora. Escríbele por el chat.');
        return;
      }
      await _offerPhoneCall(context, counterpart: counterpart);
      return;
    }
    final counterpartPhone = counterpart?.phone;
    if (askMethod && counterpartPhone != null) {
      final choice = await showModalBottomSheet<String>(
        context: context,
        showDragHandle: true,
        builder: (sheetContext) => SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('¿Cómo quieres llamar?',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                const SizedBox(height: 10),
                ListTile(
                  leading: const Icon(Icons.wifi_calling_3_rounded),
                  title: const Text('Llamar por internet'),
                  subtitle: const Text('Llamada dentro de Express'),
                  onTap: () => Navigator.pop(sheetContext, 'internet'),
                ),
                ListTile(
                  leading: const Icon(Icons.phone_rounded),
                  title: const Text('Llamar por teléfono normal'),
                  subtitle: Text(counterpartPhone),
                  onTap: () => Navigator.pop(sheetContext, 'phone'),
                ),
              ],
            ),
          ),
        ),
      );
      if (choice == null || !context.mounted) return;
      if (choice == 'phone') {
        await _offerPhoneCall(context, counterpart: counterpart);
        return;
      }
    }

    // Android needs runtime permission in addition to RECORD_AUDIO in the
    // manifest. Never send a ZEGO invitation that would result in a silent call.
    if (!kIsWeb) {
      try {
        var microphone = await Permission.microphone.status;
        if (!microphone.isGranted) {
          microphone = await Permission.microphone.request();
        }
        if (!microphone.isGranted) {
          unawaited(AppErrorReporter.event(
            'zego_microphone_permission_denied',
            source: 'private_voice_call',
            message: 'Private voice call stopped before invitation: no microphone permission',
            context: {'permanently_denied': microphone.isPermanentlyDenied},
          ));
          if (context.mounted) {
            _message(
              context,
              microphone.isPermanentlyDenied
                  ? (defaultTargetPlatform == TargetPlatform.iOS
                      ? 'El micrófono está bloqueado. Abre Ajustes > Express y permite Micrófono.'
                      : 'El micrófono está bloqueado. Abre Ajustes > Aplicaciones > Express > Permisos y permite Micrófono.')
                  : 'Para hablar en una llamada, permite el acceso al micrófono e inténtalo otra vez.',
            );
          }
          return;
        }
      } catch (error, stack) {
        unawaited(AppErrorReporter.capture(
          error, stack,
          source: 'private_voice_call',
          eventName: 'zego_microphone_permission_request_failed',
          fatal: false,
        ));
        if (context.mounted) {
          _message(context, 'No pudimos comprobar el permiso del micrófono. Revisa los permisos de Express.');
        }
        return;
      }
      if (!context.mounted) return;
    }

    // Plan B: con el cupo agotado o sin conexión, la llamada normal de siempre.
    Future<void> phonePlanB() async {
      if (!context.mounted) return;
      if (_sessionClosed) {
        _message(context, kSessionClosedCallNotice);
        return;
      }
      if (!allowPhoneFallback) {
        _message(context,
            'La llamada por internet no está disponible ahora. Escríbele por el chat.');
        return;
      }
      await _offerPhoneCall(context, counterpart: counterpart);
    }

    // En la web el cupo agotado solo se sabe al enviar: ya se sabe, no se espera.
    if (kIsWeb && _memory.monthlyLimitActive) {
      await phonePlanB();
      return;
    }

    final attempt = ++_tripCallAttempt;
    _sessionClosed = false;
    _startingTripCall = true;
    _activeCallLogID = null;
    _showConnectingCallOverlay(
      context,
      attempt: attempt,
      tripID: tripID,
      onTimedOut: phonePlanB,
    );
    unawaited(
      AppErrorReporter.event(
        'zego_call_connecting_ui_shown',
        source: 'private_voice_call',
        message: 'Private call connecting feedback shown',
        context: {'trip_id': tripID},
      ),
    );

    try {
      await syncForSession(force: true).timeout(_tripCallStepTimeout);
      if (!_isTripCallAttemptActive(attempt)) return;
      if (!kIsWeb && _provider != 'stream' && !_nativeSignalingConnected) {
        // Ya se intentó y no conectó: no se registra otra llamada ni se espera.
        _hideConnectingCallOverlay();
        _startingTripCall = false;
        await phonePlanB();
        return;
      }

      final result = await _invoke({
        'action': 'prepare',
        if (isDelivery) 'deliveryId': tripID else 'tripId': tripID,
        ..._callSupport,
      }).timeout(_tripCallStepTimeout);
      if (!_isTripCallAttemptActive(attempt)) return;

      if (result['provider'] == 'stream') {
        final callID = result['callID']?.toString() ?? '';
        final callLogID = result['callLogID']?.toString() ?? '';
        _activeCallLogID = callLogID.isEmpty ? null : callLogID;
        if (callID.isEmpty) {
          throw StateError('La sesión privada de llamada está incompleta.');
        }
        await _connectStream(result, service.userId);
        if (!_isTripCallAttemptActive(attempt)) return;
        // La pantalla de llamada toma el relevo: se puede estar pidiendo el
        // micrófono y no debe vencer el aviso.
        _hideConnectingCallOverlay();
        final peerName =
            result['peerUserName']?.toString() ?? 'Usuario Express';
        if (kIsWeb) {
          _webCallLogID = _activeCallLogID;
          final started = await browser_voice
              .startExpressStreamVoice(
                callType: result['callType']?.toString() ?? 'default',
                callID: callID,
                peerUserName: peerName,
              )
              .timeout(const Duration(seconds: 60));
          if (!started) throw StateError('Web voice invitation rejected');
        } else {
          await ExpressStreamNativeCall.instance
              .start(callID: callID, peerName: peerName)
              .timeout(const Duration(seconds: 60));
        }
        _startingTripCall = false;
        _activeCallLogID = null;
        // En Android `start` termina cuando contestan o se cierra la llamada.
        if (kIsWeb && context.mounted) {
          _message(context, 'Llamada privada enviada.');
        }
        return;
      }
      await _leaveStream();
      if (!kIsWeb) {
        await _rememberProvider('zegocloud');
        await prepareSystemCallingUI();
      }

      final appID = int.tryParse(result['appID']?.toString() ?? '');
      final token = result['token']?.toString() ?? '';
      final userID = result['userID']?.toString() ?? '';
      final userName = callerDisplayName(result['userName']?.toString());
      final peerUserID = result['peerUserID']?.toString() ?? '';
      final peerUserName =
          result['peerUserName']?.toString() ?? 'Usuario Express';
      final callID = result['callID']?.toString() ?? '';
      final callLogID = result['callLogID']?.toString() ?? '';
      _activeCallLogID = callLogID.isEmpty ? null : callLogID;
      final resourceID = result['resourceID']?.toString().trim();
      final timeoutSeconds =
          int.tryParse(result['inviteTimeoutSeconds']?.toString() ?? '') ?? 30;

      if (appID == null ||
          token.isEmpty ||
          userID.isEmpty ||
          peerUserID.isEmpty ||
          callID.isEmpty) {
        throw StateError('La sesión privada de llamada está incompleta.');
      }

      if (kIsWeb) {
        // The entire call setup on Chrome MUST stay on the Web SDK path.
        // Never initialize/renew the Flutter Call Kit from a browser.
        // The trip-scoped server token may differ from the bootstrap token.
        browser_voice.setExpressBrowserVoiceEventHandler(_onWebCallEvent);
        browser_voice.setExpressBrowserVoiceNameResolver(_resolveWebPeerName);
        browser_voice.setExpressBrowserVoiceEndedChecker(_webCallEnded);
        final ready = await browser_voice.initializeExpressBrowserVoice(
          appID: appID,
          token: token,
          userID: userID,
          userName: userName,
        ).timeout(_tripCallStepTimeout);
        if (!ready) throw StateError('Web voice SDK not ready');
        _initialized = true;
        _initializedSupabaseUserId = service.userId;
        _appID = appID;
        _zegoUserID = userID;
        _provider = 'zegocloud';
        _providerSeenAt = DateTime.now();
        _scheduleTokenRefresh(result);
      } else if (!_initialized ||
          _appID != appID ||
          _zegoUserID != userID ||
          _initializedSupabaseUserId != service.userId) {
        await uninitialize();
        final navigatorKey = _navigatorKey;
        if (navigatorKey != null) {
          ZegoUIKitPrebuiltCallInvitationService().setNavigatorKey(navigatorKey);
        }
        await ZegoUIKitPrebuiltCallInvitationService().init(
          appID: appID,
          token: token,
          userID: userID,
          userName: userName,
          plugins: [_signalingPlugin],
          // Android call notifications must be eligible to show over the
          // lock screen while Express is backgrounded. ZEGO owns the UI.
          notificationConfig: ZegoCallInvitationNotificationConfig(
            androidNotificationConfig: ZegoCallAndroidNotificationConfig(
              // Sin pantalla completa: Android abriría sus ajustes y Google Play lo restringe a llamadas.
              showOnLockedScreen: false,
              showOnFullScreen: false,
            ),
          ),
          config: ZegoCallInvitationConfig(
            // ZEGO shows background calls only while "display over other apps"
            // (SYSTEM_ALERT_WINDOW) is granted; init() asks the user for it.
            permissions: const <ZegoCallInvitationPermission>[
              ZegoCallInvitationPermission.microphone,
            ],
          ),
          requireConfig: _voiceCallConfig,
          uiConfig: expressInvitationUIConfig(),
          ringtoneConfig: ZegoCallRingtoneConfig(
            incomingCallPath: 'assets/sounds/express_llamada_entrante.wav',
            outgoingCallPath: 'assets/sounds/express_llamada_saliente.wav',
          ),
          innerText: _spanishInvitationText(),
          invitationEvents: _invitationEvents,
        );
        _initialized = true;
        _initializedSupabaseUserId = service.userId;
        _appID = appID;
        _zegoUserID = userID;
        _provider = 'zegocloud';
        _providerSeenAt = DateTime.now();
        _scheduleTokenRefresh(result);
      } else {
        await ZegoUIKitPrebuiltCallController().room.renewToken(token);
        _providerSeenAt = DateTime.now();
      }

      if (!_isTripCallAttemptActive(attempt)) return;

      if (!kIsWeb && !await _waitForNativeSignalingConnected()) {
        throw StateError(
          'No hay conexión para llamadas. Vuelve a abrir Express e inténtalo.',
        );
      }

      if (kIsWeb) {
        final sent = await browser_voice.sendExpressBrowserVoice(
          callID: callID,
          peerUserID: peerUserID,
          peerUserName: peerUserName,
          timeoutSeconds: timeoutSeconds,
          resourceID: resourceID ?? '',
          callerLabel: result['callerLabel']?.toString() ?? '',
        ).timeout(_tripCallStepTimeout);
        if (!_isTripCallAttemptActive(attempt)) return;
        if (!sent) throw StateError('Web voice invitation rejected');
        unawaited(AppErrorReporter.event(
          'zego_web_invitation_sent',
          source: 'private_voice_call',
          message: 'Browser Call Kit sent a voice invitation',
          context: {'call_id': callID},
        ));
        _hideConnectingCallOverlay();
        _startingTripCall = false;
        _webCallLogID = _activeCallLogID;
        _activeCallLogID = null;
        browser_voice.setExpressBrowserVoiceEventHandler(_onWebCallEvent);
        if (context.mounted) {
          _message(context, 'Llamada privada enviada.');
        }
        return;
      }

      final signalingState = _signalingPlugin.getConnectionState().toString();
      unawaited(
        AppErrorReporter.event(
          'zego_invitation_send_attempt',
          source: 'private_voice_call',
          message: 'Sending ZEGOCLOUD trip invitation',
          context: {
            'call_id': callID,
            'signaling_state': signalingState,
            'system_calling_ui_ready': _systemCallingUiReady,
            'service_initialized': _initialized,
            'resource_id_configured':
                resourceID != null && resourceID.isNotEmpty,
          },
        ),
      );

      final sent = await ZegoUIKitPrebuiltCallInvitationService().send(
        invitees: [ZegoCallUser(peerUserID, peerUserName)],
        isVideoCall: false,
        callID: callID,
        resourceID:
            resourceID == null || resourceID.isEmpty ? null : resourceID,
        timeoutSeconds: timeoutSeconds,
        notificationTitle: 'Llamada de Express',
        // Nombre de quien llama (no del que recibe), como en la web.
        notificationMessage:
            '${(result['callerLabel']?.toString() ?? '').trim().isEmpty ? 'Tu viaje' : result['callerLabel'].toString().trim()} te está llamando.',
        customData: jsonEncode({
          'trip_id': tripID,
          'call_log_id': callLogID,
          'privacy': 'phone_numbers_hidden',
        }),
      ).timeout(_tripCallStepTimeout);
      if (!_isTripCallAttemptActive(attempt)) return;

      if (!sent) {
        unawaited(
          AppErrorReporter.warning(
            'ZEGOCLOUD send() returned false',
            source: 'private_voice_call',
            eventName: 'zego_invitation_send_failed',
            context: {
              'call_id': callID,
              'signaling_state': signalingState,
              'system_calling_ui_ready': _systemCallingUiReady,
              'service_initialized': _initialized,
              'resource_id_configured':
                  resourceID != null && resourceID.isNotEmpty,
            },
          ),
        );
        throw StateError('No se pudo enviar la invitación de llamada.');
      }

      unawaited(
        AppErrorReporter.event(
          'zego_invitation_send_success',
          source: 'private_voice_call',
          message: 'ZEGOCLOUD trip invitation sent',
          context: {
            'call_id': callID,
            'signaling_state': signalingState,
          },
        ),
      );

      _hideConnectingCallOverlay();
      _startingTripCall = false;
      _activeCallLogID = null;
      if (!context.mounted) return;
      _message(
        context,
        'Llamando por Express. Tu número de teléfono permanece privado.',
      );
    } catch (error, stack) {
      if (!_isTripCallAttemptActive(attempt)) return;

      final callLogID = _activeCallLogID;
      _activeCallLogID = null;
      _hideConnectingCallOverlay();
      _startingTripCall = false;
      if (callLogID != null && _webCallLogID == callLogID) _webCallLogID = null;
      // La librería no respondió a tiempo: no debe quedar timbrando.
      if (_provider == 'stream' && error is TimeoutException) {
        await uninitialize();
      }

      if (callLogID != null && callLogID.isNotEmpty) {
        unawaited(
          _invoke({
            'action': 'event',
            'callLogID': callLogID,
            'event': 'failed',
          }).catchError((_) => <String, dynamic>{}),
        );
      }

      final limit =
          classifyVoiceFailure(error) == VoiceFailureKind.monthlyLimit;
      if (limit) {
        _noteMonthlyLimit(error);
      } else if (!error.toString().contains('peer_calls_unavailable') &&
          !error.toString().contains('customer_call_too_early')) {
        unawaited(
          AppErrorReporter.capture(
            error,
            stack,
            source: 'private_voice_call',
            eventName: error is TimeoutException
                ? 'zego_trip_call_timeout'
                : 'zego_trip_call_failed',
            fatal: false,
            context: {'trip_id': tripID},
          ),
        );
      }
      if (!context.mounted) return;
      // La otra persona no puede recibir por Stream, o Stream falló: llamada
      // normal.
      if (error.toString().contains('peer_calls_unavailable') ||
          error.toString().contains('stream_unavailable')) {
        await phonePlanB();
        return;
      }
      if (allowPhoneFallback &&
          (limit ||
              error is TimeoutException ||
              error.toString().contains('voice_zim_not_connected') ||
              error.toString().contains('No hay conexión para llamadas'))) {
        await phonePlanB();
        return;
      }
      final message = error is TimeoutException
          ? 'La conexión de llamada tardó demasiado. Intenta nuevamente.'
          : expressVoiceCallMessage(error);
      _message(context, message);
    }
  }

  void _message(BuildContext context, String text) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(text)),
    );
  }
}


class _ExpressCallConnectingOverlay extends StatefulWidget {
  final VoidCallback onCancel;
  final Duration timeout;

  const _ExpressCallConnectingOverlay({
    required this.onCancel,
    required this.timeout,
  });

  @override
  State<_ExpressCallConnectingOverlay> createState() =>
      _ExpressCallConnectingOverlayState();
}

class _ExpressCallConnectingOverlayState
    extends State<_ExpressCallConnectingOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseController;
  late final Animation<double> _pulse;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 850),
    )..repeat(reverse: true);
    _pulse = Tween<double>(begin: .92, end: 1.08).animate(
      CurvedAnimation(
        parent: _pulseController,
        curve: Curves.easeInOut,
      ),
    );
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: Material(
        color: Colors.black.withValues(alpha: .38),
        child: SafeArea(
          child: Center(
            child: Container(
              width: 290,
              padding: const EdgeInsets.fromLTRB(22, 24, 22, 22),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
                borderRadius: BorderRadius.circular(26),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x33000000),
                    blurRadius: 28,
                    offset: Offset(0, 12),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Stack(
                    alignment: Alignment.center,
                    children: [
                      SizedBox(
                        width: 78,
                        height: 78,
                        child: CircularProgressIndicator(
                          strokeWidth: 4,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      ),
                      ScaleTransition(
                        scale: _pulse,
                        child: CircleAvatar(
                          radius: 27,
                          backgroundColor:
                              Theme.of(context).colorScheme.primary,
                          child: const Icon(
                            Icons.call_rounded,
                            color: Colors.white,
                            size: 29,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'Conectando llamada…',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w900,
                        ),
                  ),
                  const SizedBox(height: 7),
                  Text(
                    'Estamos conectando de forma privada con la otra persona.',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: Theme.of(context)
                              .colorScheme
                              .onSurfaceVariant,
                          height: 1.35,
                        ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Si tarda más de ${widget.timeout.inSeconds} segundos, se cerrará automáticamente.',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: widget.onCancel,
                      icon: const Icon(Icons.close_rounded),
                      label: const Text('Cancelar'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
