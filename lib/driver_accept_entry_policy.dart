/// Entrada directa al viaje después de aceptar (tarjeta nativa o aceptación
/// del pasajero). Reglas puras: sin Flutter ni red, para poder probarlas.
///
/// Mientras una aceptación está en curso (o recién resuelta) la pantalla del
/// conductor no debe retirar el viaje ya pintado, ni abrir de nuevo la misma
/// oferta, ni mostrar anuncios de entrada.
class AcceptEntryGuard {
  /// Ventana máxima de una aceptación en curso (red lenta incluida).
  static const Duration inFlightWindow = Duration(seconds: 25);

  /// Margen tras aceptar con éxito: cubre los eventos Realtime y las cargas
  /// que ya estaban en vuelo cuando se aceptó.
  static const Duration settledWindow = Duration(seconds: 10);

  String? _rideId;
  DateTime? _until;

  /// Id de la solicitud protegida (null si no hay guarda vigente).
  String? get rideId => _rideId;

  /// Empieza a proteger [rideId] (aceptación pedida o acción nativa pendiente).
  void begin(String rideId, DateTime now) {
    if (rideId.isEmpty) return;
    _rideId = rideId;
    _until = now.add(inFlightWindow);
  }

  /// Termina la aceptación. Con éxito se mantiene un margen corto; con fallo
  /// la guarda se libera para que el flujo normal (retirar la oferta) siga.
  void settle(String rideId, DateTime now, {required bool accepted}) {
    if (_rideId != rideId) return;
    if (accepted) {
      _until = now.add(settledWindow);
    } else {
      clear();
    }
  }

  void clear() {
    _rideId = null;
    _until = null;
  }

  bool isActive(DateTime now) {
    final until = _until;
    if (_rideId == null || until == null) return false;
    if (!until.isAfter(now)) {
      clear();
      return false;
    }
    return true;
  }

  /// True si [rideId] es la solicitud protegida ahora mismo.
  bool covers(String? rideId, DateTime now) =>
      rideId != null && isActive(now) && _rideId == rideId;
}

/// Un «retirar solicitud» (UPDATE Realtime, validez del popup, vencimiento)
/// que llega para la solicitud que se está aceptando debe ignorarse: no se
/// reemplaza el estado por una copia sin el viaje.
bool shouldIgnoreRideDrop({
  required AcceptEntryGuard guard,
  required String? rideId,
  required DateTime now,
}) =>
    guard.covers(rideId, now);

/// Al volver a primer plano, la cola de solicitudes solo avanza si no hay una
/// acción nativa por resolver ni una aceptación en curso/recién resuelta.
bool shouldAdvanceRequestQueueOnResume({
  required bool nativeActionResolving,
  required bool guardActive,
  required bool pendingFocus,
}) =>
    !nativeActionResolving && !guardActive && !pendingFocus;

/// El anuncio de entrada del conductor no se muestra si hay una acción nativa
/// pendiente, una aceptación en curso o un viaje recién aceptado.
bool shouldShowDriverEntryAd({
  required bool nativeActionPending,
  required bool guardActive,
  required bool hasActiveService,
}) =>
    !nativeActionPending && !guardActive && !hasActiveService;

/// ¿La acción nativa es aceptar o contraofertar (acciones que consumen la oferta)?
bool isConsumingNativeAction(String? action) =>
    action == 'accept' || action == 'counter';

/// Una carga que empezó antes de pintar el viaje aceptado no debe pisarlo con
/// un resultado sin viaje activo.
bool shouldKeepPaintedTrip({
  required int loadGeneration,
  required int currentGeneration,
  required bool loadedHasActiveTrip,
  required bool paintedHasActiveTrip,
}) =>
    loadGeneration != currentGeneration &&
    paintedHasActiveTrip &&
    !loadedHasActiveTrip;

/// Mismo criterio que `_load` para el viaje activo del conductor: es suyo y
/// no está completado ni cancelado.
bool isActiveTripForDriver(Map<String, dynamic> trip, String driverId) {
  if (trip['driver_id']?.toString() != driverId) return false;
  final status = trip['status']?.toString();
  return status != 'completed' && status != 'cancelled';
}
