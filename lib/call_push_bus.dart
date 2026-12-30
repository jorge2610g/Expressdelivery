/// Puente entre el aviso FCM con la app abierta y las llamadas, sin que las
/// notificaciones dependan del cliente de voz.
void Function(Map<String, dynamic> data)? expressCallPushHandler;

/// iPhone: aviso de llamada que la persona tocó, hasta que la app pueda
/// atenderlo (al abrir en frío todavía no hay sesión ni pantalla).
Map<String, dynamic>? _openedCall;
void Function()? expressOpenedCallHandler;

void expressOpenedCall(Map<String, dynamic> data) {
  _openedCall = Map<String, dynamic>.from(data);
  expressOpenedCallHandler?.call();
}

/// Lo entrega una sola vez.
Map<String, dynamic>? takeExpressOpenedCall() {
  final data = _openedCall;
  _openedCall = null;
  return data;
}
