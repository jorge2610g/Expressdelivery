import 'package:flutter/services.dart';

/// Botones de la notificación fija de seguimiento del pasajero. Android guarda
/// la acción tocada (extras `trip_action` y `trip_id`) y Dart la lee UNA vez.
/// Nunca se ejecuta sola: la pantalla del pasajero comprueba que el viaje sea
/// el suyo y llama a la misma función que el botón equivalente de la app.
const Set<String> passengerTripNotificationActions = <String>{
  'contact', 'share', 'sos', 'coming', 'rate',
};

class TripNotificationAction {
  const TripNotificationAction({required this.action, required this.tripId});

  final String action;
  final String tripId;

  @override
  String toString() => 'TripNotificationAction($action, $tripId)';
}

class PassengerTripActionBridge {
  PassengerTripActionBridge({MethodChannel? channel, this.onAvailable})
      : _channel = channel ?? const MethodChannel('express/trip_actions') {
    _channel.setMethodCallHandler(_handle);
  }

  final MethodChannel _channel;

  /// Android recibió un botón con la app viva: léelo con [consume].
  final void Function()? onAvailable;

  Future<dynamic> _handle(MethodCall call) async {
    if (call.method == 'tripActionAvailable') onAvailable?.call();
    return null;
  }

  /// Lectura única (arranque en frío incluido). Null si no hay acción reciente.
  Future<TripNotificationAction?> consume() async {
    try {
      final raw = await _channel.invokeMethod<Object?>('consumeTripAction');
      if (raw is! Map) return null;
      final action = raw['action']?.toString() ?? '';
      final tripId = raw['tripId']?.toString() ?? '';
      if (tripId.isEmpty || !passengerTripNotificationActions.contains(action)) {
        return null;
      }
      return TripNotificationAction(action: action, tripId: tripId);
    } catch (_) {
      return null;
    }
  }

  void dispose() {
    _channel.setMethodCallHandler(null);
  }
}
