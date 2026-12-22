import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'driver_floating_offer_policy.dart';

/// Oferta que el conductor eligió desde la tarjeta flotante. La pantalla del
/// conductor la lee al volver a primer plano y abre su flujo existente para
/// esa oferta; la tarjeta nunca escribe en el servidor.
final ValueNotifier<String?> driverFloatingOfferFocus = ValueNotifier<String?>(null);

/// Acción que acompaña al foco: abrir el detalle, aceptar, contraofertar o
/// rechazar desde la tarjeta nativa. Se escribe justo antes de
/// [driverFloatingOfferFocus]; quien atiende el foco la consume.
final ValueNotifier<FloatingOfferIntent?> driverFloatingOfferIntent =
    ValueNotifier<FloatingOfferIntent?>(null);

/// Acción elegida por el conductor en la tarjeta nativa. El conductor nunca
/// envía montos: solo un [stepIndex] (0..2) que Dart recalcula con la fila
/// fresca del servidor. [fareAmount] es el precio que vio, para detectar cambios.
class FloatingOfferIntent {
  const FloatingOfferIntent({
    required this.offerId,
    this.action = 'open',
    this.stepIndex,
    this.fareAmount,
    this.sequential,
    this.service,
  });

  final String offerId;

  /// 'open', 'accept', 'counter', 'decline' (✕) o 'dismiss' (deslizar).
  final String action;
  final int? stepIndex;
  final String? fareAmount;

  /// Solo para 'decline'/'dismiss': si la tarjeta era de precio fijo uno a uno
  /// y de qué servicio ('taxi', 'delivery' o 'market'). Null = Dart lo deduce de su caché.
  final bool? sequential;
  final String? service;

  @override
  String toString() =>
      'FloatingOfferIntent($offerId, $action, step=$stepIndex, fare=$fareAmount)';
}

/// Acciones nativas que Dart acepta. Cualquier otra se descarta.
const Set<String> driverFloatingKnownActions = <String>{
  'open', 'accept', 'counter', 'decline', 'dismiss', 'reject',
};

/// Estado del reloj de la tarjeta nativa de una oferta. [deadline] es el fin
/// visual que ya tenía la tarjeta (null si nunca se mostró afuera) y
/// [dismissed] que el conductor la cerró con ✕ o deslizando.
class FloatingOfferDisplayState {
  const FloatingOfferDisplayState({this.deadline, this.dismissed = false});

  final DateTime? deadline;
  final bool dismissed;

  /// ¿Este reloj es del turno que vence en [turn]? En precio fijo la misma
  /// solicitud puede volver al mismo conductor en otra vuelta: el reloj y el
  /// descarte del turno anterior ya no valen. Sin turno (ofertado), siempre sí.
  bool belongsToTurn(DateTime? turn) =>
      turn == null ||
      deadline == null ||
      turn.difference(deadline!).abs() <= const Duration(seconds: 3);

  /// La tarjeta ya no está vigente: fue descartada o su reloj terminó.
  bool isOverAt(DateTime now) =>
      dismissed || (deadline != null && !deadline!.isAfter(now));
}

/// Descartes (✕ o deslizar) que la tarjeta guardó mientras el motor no vivía.
class FloatingOfferDismissal {
  const FloatingOfferDismissal({
    required this.offerId,
    required this.action,
    this.sequential,
    this.service,
  });

  final String offerId;
  final String action;
  final bool? sequential;
  final String? service;
}

/// Oferta abierta desde el aviso de Android. Es independiente de la ventana
/// flotante: el ajuste del overlay no debe bloquear el detalle.
final ValueNotifier<String?> driverNotificationOfferFocus = ValueNotifier<String?>(null);

/// Ajuste voluntario del conductor: «Ventana flotante de ofertas». Nunca se
/// activa por defecto ni se solicita el permiso desde este módulo.
const String driverFloatingOfferSettingKey =
    'express_driver_floating_offer_enabled_v1';

class DriverFloatingOfferSettings {
  const DriverFloatingOfferSettings({this.accountId});
  // Do not transfer an opt-in permission preference between driver accounts.
  final String? accountId;
  String get _key => accountId == null || accountId!.isEmpty
      ? driverFloatingOfferSettingKey
      : '$driverFloatingOfferSettingKey:$accountId';

  Future<bool> isEnabled() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(_key) ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> setEnabled(bool enabled) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_key, enabled);
    } catch (_) {}
  }

  String get _dismissedKey => accountId == null || accountId!.isEmpty
      ? '$driverFloatingOfferSettingKey:bubble_dismissed_v1'
      : '$driverFloatingOfferSettingKey:bubble_dismissed_v1:$accountId';

  /// El conductor descartó la burbuja. Se respeta hasta que vuelva a abrir Express
  /// (nueva sesión) o reactive el ajuste.
  Future<bool> isBubbleDismissed() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(_dismissedKey) ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> setBubbleDismissed(bool dismissed) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_dismissedKey, dismissed);
    } catch (_) {}
  }
}

/// Tarjeta que la ventana nativa muestra. Solo datos ya visibles para el
/// conductor en la app: no se inventan precios ni direcciones.
class FloatingOfferCard {
  const FloatingOfferCard({
    required this.offerId,
    required this.service,
    required this.priceLabel,
    required this.routeLabel,
    required this.expiresAt,
    this.displayDurationSeconds = 30,
    this.passengerPhotoUrl,
    this.pickupLabel,
    this.destinationLabel,
    this.passengerChip,
    this.dispatchStyle,
    this.tripLabel,
    this.pickupDistanceLabel,
    this.paymentLabel,
    this.fareAmount,
    this.counterLabels = const <String>[],
    this.counterTotals = const <String>[],
    this.personName,
    this.personSub,
    this.personVerified = false,
    this.priceCaption,
    this.serviceTag,
    this.note,
    this.acceptLabel,
    this.actions = 'open_only',
    this.sharedDeadline,
  });

  /// Deadline visual que ya llevaba la ventana de la app al pasar a segundo
  /// plano. La tarjeta nativa lo usa tal cual en vez de calcular uno nuevo.
  final DateTime? sharedDeadline;

  FloatingOfferCard withSharedDeadline(DateTime deadline) => FloatingOfferCard(
        offerId: offerId,
        service: service,
        priceLabel: priceLabel,
        routeLabel: routeLabel,
        expiresAt: expiresAt,
        displayDurationSeconds: displayDurationSeconds,
        passengerPhotoUrl: passengerPhotoUrl,
        pickupLabel: pickupLabel,
        destinationLabel: destinationLabel,
        passengerChip: passengerChip,
        dispatchStyle: dispatchStyle,
        tripLabel: tripLabel,
        pickupDistanceLabel: pickupDistanceLabel,
        paymentLabel: paymentLabel,
        fareAmount: fareAmount,
        counterLabels: counterLabels,
        counterTotals: counterTotals,
        personName: personName,
        personSub: personSub,
        personVerified: personVerified,
        priceCaption: priceCaption,
        serviceTag: serviceTag,
        note: note,
        acceptLabel: acceptLabel,
        actions: actions,
        sharedDeadline: deadline,
      );

  final String offerId;
  final FloatingOfferService service;
  final String priceLabel;
  final String routeLabel;
  final DateTime expiresAt;

  /// Foto del pasajero para la ventana nativa. Null si no hay o no es https.
  final String? passengerPhotoUrl;

  /// Native display only. The server's offer expiry stays unchanged.
  final int displayDurationSeconds;

  /// Textos de la tarjeta inferior (todos opcionales; sin dato se muestra «—»).
  final String? pickupLabel;
  final String? destinationLabel;
  final String? passengerChip;

  /// 'bidding' o 'sequential' (precio fijo uno a uno).
  final String? dispatchStyle;
  final String? tripLabel;
  final String? pickupDistanceLabel;
  final String? paymentLabel;

  /// Precio tal como vino de la fila; Dart lo compara con el precio fresco.
  final String? fareAmount;

  /// «+ Bs 1»… (3 textos). Vacío = sin «Pedir más por este viaje».
  final List<String> counterLabels;

  /// Total que pediría con cada paso, para el botón «Contraofertar · Bs 16».
  final List<String> counterTotals;

  /// Pasajero («Camila R.») o local («La Caleta»). Null = se muestra el servicio.
  final String? personName;

  /// «★ 4.9 (37)», «Recoger un pedido» o «Llevar un paquete».
  final String? personSub;
  final bool personVerified;

  /// «Ofrece», «Precio fijo», «Tarifa del pedido»…
  final String? priceCaption;

  /// Servicio de la etiqueta: categoría del viaje, «Restaurante» o «Supermercado».
  final String? serviceTag;

  /// Cupón, billetera, lluvia u hora programada; el mismo texto que en la app.
  final String? note;
  final String? acceptLabel;

  /// 'full' (aceptar/contraofertar desde la tarjeta) u 'open_only' (solo abre).
  final String actions;

  Map<String, Object> toMap() => <String, Object>{
        'offerId': offerId,
        'service': service.name,
        'priceLabel': priceLabel,
        'routeLabel': routeLabel,
        'expiresAtMillis': expiresAt.millisecondsSinceEpoch,
        'displayDurationSeconds': displayDurationSeconds.clamp(10, 30).toInt(),
        if (passengerPhotoUrl != null) 'passengerPhotoUrl': passengerPhotoUrl!,
        if (pickupLabel != null) 'pickupLabel': pickupLabel!,
        if (destinationLabel != null) 'destinationLabel': destinationLabel!,
        if (passengerChip != null) 'passengerChip': passengerChip!,
        if (dispatchStyle != null) 'dispatchStyle': dispatchStyle!,
        if (tripLabel != null) 'tripLabel': tripLabel!,
        if (pickupDistanceLabel != null)
          'pickupDistanceLabel': pickupDistanceLabel!,
        if (paymentLabel != null) 'paymentLabel': paymentLabel!,
        if (fareAmount != null) 'fareAmount': fareAmount!,
        if (counterLabels.isNotEmpty) 'counterLabels': counterLabels,
        if (counterTotals.isNotEmpty) 'counterTotals': counterTotals,
        if (personName != null) 'personName': personName!,
        if (personSub != null) 'personSub': personSub!,
        if (personVerified) 'personVerified': true,
        if (priceCaption != null) 'priceCaption': priceCaption!,
        if (serviceTag != null) 'serviceTag': serviceTag!,
        if (note != null) 'note': note!,
        if (acceptLabel != null) 'acceptLabel': acceptLabel!,
        'actions': actions,
        if (sharedDeadline != null)
          'sharedDeadlineMillis': sharedDeadline!.millisecondsSinceEpoch,
      };
}

/// Puente con la ventana nativa. Cualquier fallo del canal (plugin ausente,
/// Android sin permiso, error de plataforma) se trata como «no disponible»:
/// la app sigue con su notificación y su flujo interno.
class DriverFloatingOfferBridge {
  DriverFloatingOfferBridge({
    MethodChannel? channel,
    this.onAction,
    this.onBubbleEvent,
  }) : _channel = channel ?? const MethodChannel('express/floating_offers') {
    _channel.setMethodCallHandler(_handle);
  }

  final MethodChannel _channel;

  /// Acción nativa ('open', 'accept', 'counter', 'decline'). Dart la ejecuta con
  /// las mismas funciones del botón dentro de la app; el servidor valida.
  final void Function(String offerId, String action)? onAction;

  /// Eventos de la burbuja de acceso directo: 'open_app' o 'dismissed'.
  final void Function(String action)? onBubbleEvent;

  Future<dynamic> _handle(MethodCall call) async {
    if (call.method == 'bubbleEvent') {
      final args = Map<String, dynamic>.from(call.arguments as Map);
      final action = args['action']?.toString() ?? '';
      if (action.isNotEmpty) onBubbleEvent?.call(action);
      return null;
    }
    if (call.method == 'action') {
      final args = Map<String, dynamic>.from(call.arguments as Map);
      final offerId = args['offerId']?.toString() ?? '';
      final action = args['action']?.toString() ?? '';
      if (offerId.isNotEmpty && driverFloatingKnownActions.contains(action)) {
        final rawStep = args['stepIndex'];
        final rawSequential = args['sequential'];
        applyFloatingOfferAction(
          offerId,
          action,
          stepIndex: rawStep is num ? rawStep.toInt() : null,
          fareAmount: args['fareAmount']?.toString(),
          sequential: rawSequential is bool ? rawSequential : null,
          service: args['service']?.toString(),
        );
        onAction?.call(offerId, action);
      }
    }
    return null;
  }

  /// Recovers a user's tap if Android reopened Express with a fresh engine.
  /// It returns only the offer ID; DriverMapHome must verify that the current
  /// signed-in driver can still see the unexpired offer on their channel.
  Future<String?> consumePendingOpen() async {
    try {
      return await _channel.invokeMethod<String>('consumePendingOpen');
    } catch (_) {
      return null;
    }
  }

  /// Como [consumePendingOpen], pero con la acción completa elegida en la
  /// tarjeta (open/accept/counter). Null si no hay toque reciente (> 120 s).
  Future<FloatingOfferIntent?> consumePendingAction() async {
    try {
      final raw = await _channel.invokeMethod<Object?>('consumePendingAction');
      if (raw is! Map) return null;
      final id = raw['offerId']?.toString() ?? '';
      final action = raw['action']?.toString() ?? 'open';
      if (id.isEmpty || !driverFloatingKnownActions.contains(action)) {
        return null;
      }
      final step = raw['stepIndex'];
      return FloatingOfferIntent(
        offerId: id,
        action: action,
        stepIndex: step is num && step >= 0 ? step.toInt() : null,
        fareAmount: raw['fareAmount']?.toString(),
      );
    } catch (_) {
      return null;
    }
  }

  /// Reloj compartido con la tarjeta nativa: deadline visual que ya tenía esa
  /// oferta y si el conductor la descartó. Null si la tarjeta nunca se mostró
  /// (o el canal no existe): entonces la app usa su reloj normal.
  Future<FloatingOfferDisplayState?> offerDisplayState(String offerId) async {
    try {
      final raw = await _channel.invokeMethod<Object?>(
        'offerDisplayState',
        <String, String>{'offerId': offerId},
      );
      if (raw is! Map) return null;
      final millis = raw['deadlineMillis'];
      final deadline = millis is num && millis > 0
          ? DateTime.fromMillisecondsSinceEpoch(millis.toInt(), isUtc: true)
          : null;
      final dismissed = raw['dismissed'] == true;
      if (deadline == null && !dismissed) return null;
      return FloatingOfferDisplayState(deadline: deadline, dismissed: dismissed);
    } catch (_) {
      return null;
    }
  }

  /// ✕ y deslizar guardados por la tarjeta mientras la app no estaba viva.
  /// Lectura única; quien la use debe aplicarla de forma idempotente.
  Future<List<FloatingOfferDismissal>> consumeDismissed() async {
    try {
      final raw = await _channel.invokeMethod<Object?>('consumeDismissed');
      if (raw is! List) return const <FloatingOfferDismissal>[];
      final out = <FloatingOfferDismissal>[];
      for (final item in raw) {
        if (item is! Map) continue;
        final id = item['offerId']?.toString() ?? '';
        final action = item['action']?.toString() ?? '';
        if (id.isEmpty || (action != 'decline' && action != 'dismiss')) continue;
        final seq = item['sequential'];
        out.add(FloatingOfferDismissal(
          offerId: id,
          action: action,
          sequential: seq is bool ? seq : null,
          service: item['service']?.toString(),
        ));
      }
      return out;
    } catch (_) {
      return const <FloatingOfferDismissal>[];
    }
  }

  /// Por qué cerró Android la app la última vez; null si no hay un cierre nuevo.
  Future<Map<String, dynamic>?> takeLastExit() async {
    try {
      final raw = await _channel.invokeMethod<Object?>('takeLastExit');
      return raw is Map ? Map<String, dynamic>.from(raw) : null;
    } catch (_) {
      return null;
    }
  }

  Future<bool> hasPermission() async {
    try {
      return await _channel.invokeMethod<bool>('hasPermission') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Abre los ajustes oficiales de Android. No concede el permiso.
  Future<void> openPermissionSettings() async {
    try {
      await _channel.invokeMethod<void>('openPermissionSettings');
    } catch (_) {}
  }

  /// Android 14 o más pide un permiso para encender la pantalla con la oferta
  /// y mostrarla sobre el bloqueo. En versiones anteriores ya viene permitido.
  Future<bool> canShowOnLockScreen() async {
    try {
      return await _channel.invokeMethod<bool>('canShowOnLockScreen') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Abre el ajuste oficial de Android para ese permiso. No lo concede.
  Future<void> openLockScreenSettings() async {
    try {
      await _channel.invokeMethod<void>('openLockScreenSettings');
    } catch (_) {}
  }

  Future<bool> show(FloatingOfferCard card) async {
    try {
      return await _channel.invokeMethod<bool>('show', card.toMap()) ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> hide() async {
    try {
      await _channel.invokeMethod<void>('hide');
    } catch (_) {}
  }

  /// Consulta solo la barra realmente dibujada por Android (incluye la de FCM).
  Future<String?> activeOfferId() async {
    try {
      return await _channel.invokeMethod<String>('activeOfferId');
    } catch (_) {
      return null;
    }
  }

  /// Invalida únicamente la barra de esta solicitud, no una oferta posterior.
  Future<bool> hideIfOfferId(String offerId) async {
    try {
      return await _channel.invokeMethod<bool>(
            'hideIfOfferId',
            <String, String>{'offerId': offerId},
          ) ??
          false;
    } catch (_) {
      return false;
    }
  }

  /// Muestra la burbuja circular. Devuelve false si Android no permite la ventana.
  Future<bool> showBubble() async {
    try {
      return await _channel.invokeMethod<bool>('bubbleShow') ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> hideBubble() async {
    try {
      await _channel.invokeMethod<void>('bubbleHide');
    } catch (_) {}
  }

  /// Retira los avisos del sistema de nueva solicitud. Devuelve cuántos retiró.
  Future<int> retireOfferNotifications() async {
    try {
      return await _channel.invokeMethod<int>('cancelOfferNotifications') ?? 0;
    } catch (_) {
      return 0;
    }
  }

  void dispose() {
    _channel.setMethodCallHandler(null);
  }
}

/// La acción de la tarjeta devuelve el foco a la oferta junto con la acción
/// elegida. El flujo existente valida la cuenta, el contexto de prueba, la
/// vigencia, la autorización y el precio antes de ejecutar nada. 'decline' (✕) y
/// 'dismiss' (deslizar) no abren la app: la oferta queda vista, y solo ✕ rechaza
/// el precio fijo.
void applyFloatingOfferAction(
  String offerId,
  String action, {
  int? stepIndex,
  String? fareAmount,
  bool? sequential,
  String? service,
}) {
  if (action == 'open' ||
      action == 'accept' ||
      action == 'counter' ||
      action == 'decline' ||
      action == 'dismiss') {
    driverFloatingOfferIntent.value = FloatingOfferIntent(
      offerId: offerId,
      action: action,
      stepIndex: stepIndex,
      fareAmount: fareAmount,
      sequential: sequential,
      service: service,
    );
    driverFloatingOfferFocus.value = offerId;
  }
}

/// Aplica la política: muestra la tarjeta solo si se cumplen todas las
/// condiciones, y la oculta en cuanto dejan de cumplirse.
class DriverFloatingOfferController {
  DriverFloatingOfferController({
    required this.bridge,
    required this.settings,
    this.onShown,
  });

  final DriverFloatingOfferBridge bridge;
  final DriverFloatingOfferSettings settings;

  /// Se llama solo cuando Android confirma la barra. Sirve para retirar el aviso
  /// del sistema de la misma oferta y no mostrar dos elementos.
  final void Function(String offerId)? onShown;

  String? _shownOfferId;
  String? _shownSignature;
  bool _bubbleShown = false;
  // True while a ride-offer system notification may still be visible.
  bool _offerNotificationPending = false;
  // Bumped only by close(). Syncs run one at a time (see sync), so a later sync
  // can no longer hide a native card that another sync just confirmed.
  int _closeEpoch = 0;
  Future<void> _queue = Future<void>.value();

  String? get shownOfferId => _shownOfferId;

  bool get bubbleShown => _bubbleShown;

  /// Burbuja: solo con Express en segundo plano, conductor en línea y disponible,
  /// ajuste y permiso activos, y no descartada en esta sesión. Es independiente de
  /// la tarjeta de ofertas.
  Future<void> _syncBubble({
    required bool wanted,
  }) async {
    if (wanted && !_bubbleShown) {
      _bubbleShown = await bridge.showBubble();
      debugPrint('[EXPRESS_DIAG] bubble_show_result=$_bubbleShown');
    } else if (!wanted && _bubbleShown) {
      await bridge.hideBubble();
      _bubbleShown = false;
    }
  }

  /// Syncs run one at a time. A sync that starts while a native show is in
  /// flight waits for it, so it cannot hide a card that was just confirmed.
  Future<void> sync({
    required FloatingOfferCard? offer,
    required bool driverOnline,
    required bool driverAvailable,
    required bool appInForeground,
    required DateTime now,
  }) {
    final run = _queue.then((_) => _syncOnce(
          offer: offer,
          driverOnline: driverOnline,
          driverAvailable: driverAvailable,
          appInForeground: appInForeground,
          now: now,
        ));
    _queue = run.catchError((Object _) {});
    return run;
  }

  Future<void> _syncOnce({
    required FloatingOfferCard? offer,
    required bool driverOnline,
    required bool driverAvailable,
    required bool appInForeground,
    required DateTime now,
  }) async {
    final epoch = _closeEpoch;
    final enabled = await settings.isEnabled();
    if (epoch != _closeEpoch) return;
    final granted = enabled && await bridge.hasPermission();
    if (epoch != _closeEpoch) return;
    final dismissed = await settings.isBubbleDismissed();
    if (epoch != _closeEpoch) return;
    debugPrint('[EXPRESS_DIAG] bubble_inputs enabled=$enabled granted=$granted online=$driverOnline avail=$driverAvailable fg=$appInForeground dismissed=$dismissed shown=$_bubbleShown');
    await _syncBubble(
      wanted: granted &&
          driverOnline &&
          driverAvailable &&
          !appInForeground &&
          !dismissed,
    );
    if (epoch != _closeEpoch) {
      // close() ran during the bubble call: the bubble must not stay visible.
      if (_bubbleShown) await _syncBubble(wanted: false);
      return;
    }
    if (offer != null) {
      _offerNotificationPending = true;
    } else if (_offerNotificationPending) {
      // Oferta vencida, aceptada o retirada: su aviso del sistema ya no sirve.
      await bridge.retireOfferNotifications();
      _offerNotificationPending = false;
    }
    final candidate = offer == null
        ? null
        : FloatingOfferCandidate(
            service: offer.service,
            expiresAt: offer.expiresAt,
          );
    final allowed = shouldShowFloatingOffer(
      FloatingOfferContext(
        settingEnabled: enabled,
        overlayPermissionGranted: granted,
        driverOnline: driverOnline,
        driverAvailable: driverAvailable,
        appInForeground: appInForeground,
        now: now,
      ),
      candidate,
    );

    if (allowed && offer != null) {
      final signature = '${offer.offerId}|${offer.priceLabel}|'
          '${offer.routeLabel}|${offer.expiresAt.millisecondsSinceEpoch}|'
          '${offer.actions}|${offer.counterLabels.join(",")}';
      if (_shownSignature == signature) return;
      final shown = await bridge.show(offer);
      // [EXPRESS_DIAG] temporal: resultado nativo de la tarjeta (ventana confirmada o no).
      debugPrint('[EXPRESS_DIAG] card_show offer=${offer.offerId} shown=$shown expiresInMs=${offer.expiresAt.difference(DateTime.now()).inMilliseconds}');
      if (epoch != _closeEpoch) {
        // close() ran while the native show was in flight.
        if (shown) await bridge.hide();
        return;
      }
      _shownOfferId = shown ? offer.offerId : null;
      _shownSignature = shown ? signature : null;
      if (shown) {
        // La tarjeta sustituye al aviso del sistema; no deben competir en pantalla.
        await bridge.retireOfferNotifications();
        onShown?.call(offer.offerId);
      }
    } else if (_shownOfferId != null) {
      await bridge.hide();
      _shownOfferId = null;
      _shownSignature = null;
    }
  }

  /// Recibe invalidación del backend. Cierra SOLO la oferta afectada.
  /// Funciona aunque la barra se haya mostrado directamente desde FCM nativo.
  Future<bool> invalidateOffer(String offerId) async {
    final removed = await bridge.hideIfOfferId(offerId);
    if (_shownOfferId == offerId) {
      ++_closeEpoch;
      _shownOfferId = null;
      _shownSignature = null;
    }
    return removed;
  }

  /// Cierra la tarjeta al aceptar, rechazar, expirar o cambiar el contexto.
  Future<void> close() async {
    ++_closeEpoch;
    _shownOfferId = null;
    _shownSignature = null;
    // Hide even if a native show is still in flight.
    await bridge.hide();
    // Express visible (or driver offline/disabled): the bubble must go too.
    await _syncBubble(wanted: false);
    if (_offerNotificationPending) {
      await bridge.retireOfferNotifications();
      _offerNotificationPending = false;
    }
  }
}
