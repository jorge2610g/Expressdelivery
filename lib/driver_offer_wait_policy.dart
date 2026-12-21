/// Cierre de la espera «Esperando confirmación del pasajero» del conductor.
///
/// El pasajero que rechaza una oferta deja `driver_offers.status = 'declined'`
/// (RPC de rechazo) y envía la notificación `ride_offer_declined`. Si cancela o
/// vence la solicitud, el estado de `ride_requests` cambia. Esta regla pura
/// decide si la espera debe cerrarse y con qué aviso; devuelve null mientras la
/// oferta siga pendiente (o ya fue elegida: el viaje se carga por otra vía).
String? driverOfferWaitEndMessage({
  required String? offerStatus,
  String? rideStatus,
  DateTime? offerExpiresAt,
  required DateTime now,
  bool delivery = false,
}) {
  final who = delivery ? 'cliente' : 'pasajero';
  final offer = offerStatus?.toLowerCase();
  if (offer == 'selected' || offer == 'accepted') return null;
  final ride = rideStatus?.toLowerCase();
  if (ride == 'cancelled' || ride == 'canceled') {
    return delivery
        ? 'El cliente canceló la solicitud.'
        : 'El pasajero canceló la solicitud.';
  }
  if (ride == 'expired') return 'La solicitud venció.';
  if (offer == 'declined' || offer == 'rejected' || offer == 'cancelled') {
    if (ride == 'driver_selected' || ride == 'accepted') {
      return 'La solicitud fue asignada a otro conductor.';
    }
    // Vencimiento propio de la oferta: no es un rechazo.
    if (offerExpiresAt != null &&
        !offerExpiresAt.toUtc().isAfter(now.toUtc())) {
      return null;
    }
    return 'El $who rechazó tu oferta.';
  }
  return null;
}

/// ¿La espera terminó porque el pasajero eligió esta oferta? (caso B: el viaje
/// ya existe y el conductor debe entrar directo, sin esperar al contador).
/// Solo taxi: en envíos el flujo sigue por su propia vía.
bool driverOfferWaitConfirmed({
  required String? offerStatus,
  String? rideStatus,
}) {
  final offer = offerStatus?.toLowerCase();
  if (offer != 'selected' && offer != 'accepted') return false;
  final ride = rideStatus?.toLowerCase();
  return ride != 'cancelled' && ride != 'canceled' && ride != 'expired';
}
