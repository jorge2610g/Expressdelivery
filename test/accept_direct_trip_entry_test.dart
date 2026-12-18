import 'dart:io';

import 'package:expressdelivery/driver_accept_entry_policy.dart';
import 'package:expressdelivery/driver_offer_wait_policy.dart';
import 'package:flutter_test/flutter_test.dart';

/// Entrada directa al viaje tras aceptar (tarjeta nativa precio fijo y oferta
/// aceptada por el pasajero). Lógica pura + contratos de texto sobre la
/// pantalla del conductor. La velocidad real (<1 s) requiere QA en teléfono.
void main() {
  final t0 = DateTime.utc(2026, 12, 18, 12);

  group('AcceptEntryGuard', () {
    test('protege solo la solicitud que se acepta y mientras dura', () {
      final guard = AcceptEntryGuard();
      expect(guard.isActive(t0), isFalse);
      guard.begin('r1', t0);
      expect(guard.covers('r1', t0), isTrue);
      expect(guard.covers('r2', t0), isFalse);
      expect(guard.covers(null, t0), isFalse);
      expect(
        guard.covers('r1', t0.add(AcceptEntryGuard.inFlightWindow)),
        isFalse,
      );
    });

    test('aceptada deja un margen corto; fallida libera de inmediato', () {
      final guard = AcceptEntryGuard()..begin('r1', t0);
      guard.settle('r1', t0.add(const Duration(seconds: 2)), accepted: true);
      expect(guard.covers('r1', t0.add(const Duration(seconds: 8))), isTrue);
      expect(guard.covers('r1', t0.add(const Duration(seconds: 13))), isFalse);

      final failed = AcceptEntryGuard()..begin('r1', t0);
      failed.settle('r1', t0, accepted: false);
      expect(failed.isActive(t0), isFalse);
    });

    test('settle de otra solicitud no toca la guarda vigente', () {
      final guard = AcceptEntryGuard()..begin('r1', t0);
      guard.settle('r2', t0, accepted: false);
      expect(guard.covers('r1', t0), isTrue);
    });
  });

  group('políticas', () {
    test('un drop de la solicitud aceptándose se ignora; otro no', () {
      final guard = AcceptEntryGuard()..begin('r1', t0);
      expect(shouldIgnoreRideDrop(guard: guard, rideId: 'r1', now: t0), isTrue);
      expect(shouldIgnoreRideDrop(guard: guard, rideId: 'r2', now: t0), isFalse);
    });

    test('la cola al volver solo avanza sin acción ni aceptación en curso', () {
      bool go({bool n = false, bool g = false, bool p = false}) =>
          shouldAdvanceRequestQueueOnResume(
              nativeActionResolving: n, guardActive: g, pendingFocus: p);
      expect(go(), isTrue);
      expect(go(n: true), isFalse);
      expect(go(g: true), isFalse);
      expect(go(p: true), isFalse);
    });

    test('el anuncio de entrada se suprime con acción, aceptación o viaje', () {
      bool ad({bool n = false, bool g = false, bool a = false}) =>
          shouldShowDriverEntryAd(
              nativeActionPending: n, guardActive: g, hasActiveService: a);
      expect(ad(), isTrue);
      expect(ad(n: true), isFalse);
      expect(ad(g: true), isFalse);
      expect(ad(a: true), isFalse);
    });

    test('solo aceptar y contraofertar consumen la oferta', () {
      expect(isConsumingNativeAction('accept'), isTrue);
      expect(isConsumingNativeAction('counter'), isTrue);
      expect(isConsumingNativeAction('open'), isFalse);
      expect(isConsumingNativeAction('decline'), isFalse);
      expect(isConsumingNativeAction(null), isFalse);
    });

    test('una carga anterior no pisa el viaje ya pintado', () {
      expect(
        shouldKeepPaintedTrip(
            loadGeneration: 3,
            currentGeneration: 4,
            loadedHasActiveTrip: false,
            paintedHasActiveTrip: true),
        isTrue,
      );
      // Carga posterior al pintado: manda el servidor.
      expect(
        shouldKeepPaintedTrip(
            loadGeneration: 4,
            currentGeneration: 4,
            loadedHasActiveTrip: false,
            paintedHasActiveTrip: true),
        isFalse,
      );
      // Si la carga vieja ya trae el viaje, se usa.
      expect(
        shouldKeepPaintedTrip(
            loadGeneration: 3,
            currentGeneration: 4,
            loadedHasActiveTrip: true,
            paintedHasActiveTrip: true),
        isFalse,
      );
    });
  });

  group('viaje activo del conductor (filtro de _load)', () {
    test('solo el viaje propio y abierto', () {
      expect(isActiveTripForDriver({'driver_id': 'd', 'status': 'driver_assigned'}, 'd'), isTrue);
      expect(isActiveTripForDriver({'driver_id': 'x', 'status': 'driver_assigned'}, 'd'), isFalse);
      expect(isActiveTripForDriver({'driver_id': 'd', 'status': 'completed'}, 'd'), isFalse);
      expect(isActiveTripForDriver({'driver_id': 'd', 'status': 'cancelled'}, 'd'), isFalse);
    });
  });

  group('caso B: oferta elegida por el pasajero', () {
    test('selected/accepted confirman el viaje', () {
      expect(driverOfferWaitConfirmed(offerStatus: 'selected'), isTrue);
      expect(
        driverOfferWaitConfirmed(
            offerStatus: 'accepted', rideStatus: 'driver_selected'),
        isTrue,
      );
    });

    test('pendiente, rechazada o solicitud cancelada no confirman', () {
      expect(driverOfferWaitConfirmed(offerStatus: 'pending'), isFalse);
      expect(driverOfferWaitConfirmed(offerStatus: 'declined'), isFalse);
      expect(driverOfferWaitConfirmed(offerStatus: null), isFalse);
      expect(
        driverOfferWaitConfirmed(
            offerStatus: 'selected', rideStatus: 'cancelled'),
        isFalse,
      );
    });

    test('la regla de cierre existente sigue sin cerrar una oferta elegida', () {
      expect(
        driverOfferWaitEndMessage(
            offerStatus: 'selected', now: DateTime.utc(2026)),
        isNull,
      );
    });
  });

  group('contrato de la pantalla del conductor', () {
    late String home;
    late String service;
    setUpAll(() {
      home = File('lib/video_style_home.dart').readAsStringSync();
      service = File('lib/services/express_service.dart').readAsStringSync();
    });

    String body(String source, String start, String end) {
      final a = source.indexOf(start);
      expect(a, greaterThan(-1), reason: start);
      final b = source.indexOf(end, a + start.length);
      expect(b, greaterThan(a), reason: end);
      return source.substring(a, b);
    }

    test('el viaje se trae por id con la misma RPC que myTrips', () {
      final find = body(service, 'Future<Map<String, dynamic>?> findMyTrip(',
          'Future<void> advanceTrip(');
      expect(find, contains('myTrips(limit: 12)'));
    });

    test('aceptar precio fijo pinta el viaje con el cartel aún visible', () {
      final accept = body(home, 'Future<void> _acceptRideAtPassengerFare(',
          'Future<void> _customDeliveryOffer(');
      expect(accept, contains('onSuccess: (tripId) => _enterAcceptedTripDirect('));
      expect(accept, contains('_acceptGuard.begin('));
      expect(accept, contains('accepted: false'));
    });

    test('el viaje pintado vacía solicitudes y no se tapa con otra carga', () {
      final paint = body(home, 'bool _paintAcceptedTrip(',
          'Future<void> _enterAcceptedTripDirect(');
      expect(paint, contains('rides: const []'));
      expect(paint, contains('_driverLoadGeneration++'));
      expect(paint, contains('_clearDriverOfferWait()'));
      expect(paint, contains('_closeDriverRequestPopup(showNext: false)'));
      final load = body(home, 'Future<_DriverStateData> _load() async {',
          'void _observeDriverTripTransition(');
      expect(load, contains('shouldKeepPaintedTrip('));
      expect(load, contains('Future.wait<void>(['));
    });

    test('bajas, Realtime y validez del popup respetan la guarda', () {
      final drop = body(home, 'void _dropUnavailableRide(String rideId) {',
          'Future<void> _acceptRideAtPassengerFare(');
      expect(drop, contains('shouldIgnoreRideDrop('));
      final validity = body(home, 'Future<void> _checkDriverPopupValidity() async {',
          '/// Only opens a fresh authorized offer');
      expect(validity, contains('shouldIgnoreRideDrop('));
      expect(home, contains('invalidated &&\n                shouldIgnoreRideDrop('));
    });

    test('al volver a primer plano la cola espera la acción nativa', () {
      final resumed = body(home, '// Primero se lee la acción pendiente',
          '} else if (state == AppLifecycleState.paused) {\n      ExpressCallPresence.stop();');
      expect(resumed, contains('_nativeActionResolvers++;'));
      expect(resumed, contains('shouldAdvanceRequestQueueOnResume('));
      expect(resumed, contains('Future.wait<void>(['));
    });

    test('aceptar desde la tarjeta no pide envíos ni espera la carga completa', () {
      final reval = body(home, 'Future<void> _revalidateFloatingOfferFocus(',
          'void didChangeAppLifecycleState(');
      expect(reval, contains('!isConsumingNativeAction(intent?.action)'));
      expect(reval, contains('Future.wait<void>(['));
      expect(reval, contains('coldAccept'));
    });

    test('acción vieja libera la guarda; Realtime sigue refrescando', () {
      final consume = body(home, 'void _consumePendingFloatingFocus() {',
          '/// Acción de aceptar/contraofertar tomada');
      expect(consume, contains('accepted: false'));
      expect(consume.indexOf('accepted: false'),
          lessThan(consume.indexOf('_markOfferActionInProgress(id)')));
      expect(home, contains('final acceptingThis = invalidated &&'));
      expect(home, contains('_refreshDriverHome(force: true);\n                return;'));
    });

    test('al volver con guarda activa se refresca forzado; contador de lecturas', () {
      expect(home, contains('int _nativeActionResolvers = 0;'));
      expect(home, contains('force: _acceptGuard.isActive(DateTime.now().toUtc())'));
      final paint = body(home, 'bool _paintAcceptedTrip(',
          'Future<void> _enterAcceptedTripDirect(');
      expect(paint, contains('isActiveTripForDriver('));
      expect(service, contains('isActiveTripForDriver(trip, userId)'));
    });

    test('sin anuncio de entrada con acción nativa o aceptación', () {
      expect(home, contains('shouldShowDriverEntryAd('));
    });

    test('caso B: oferta elegida cierra la espera y entra al viaje', () {
      final check = body(home, 'Future<void> _checkDriverOfferStatus() async {',
          'void _startDriverOfferWait(');
      expect(check, contains('driverOfferWaitConfirmed('));
      expect(check, contains("'¡Viaje confirmado!'"));
      expect(check, contains('_enterAcceptedTripDirect('));
    });
  });
}
