/// A pilot link identifies one request, not a session or authorization.
final _requestId = RegExp(
  r'^[a-f0-9]{8}-[a-f0-9]{4}-4[a-f0-9]{3}-[89ab][a-f0-9]{3}-[a-f0-9]{12}$',
);

bool validWhatsAppRideRequestId(String value) => _requestId.hasMatch(value);

String? whatsAppRideRequestId(Uri uri) {
  if (uri.path != '/' && uri.path.isNotEmpty) return null;
  final entries = uri.queryParametersAll['mototaxi_prueba'];
  if (entries == null || entries.length != 1) return null;
  final id = entries.single;
  return validWhatsAppRideRequestId(id) ? id : null;
}

Uri whatsAppRideEntryUri(String id) {
  if (!validWhatsAppRideRequestId(id)) {
    throw ArgumentError('Identificador de solicitud inválido.');
  }
  return Uri.https('expressviajes.online', '/', {'mototaxi_prueba': id});
}

/// Fixed to the configured business number, never a number from the URL.
Uri? whatsAppPilotReturnUri(String number) {
  if (!RegExp(r'^591[0-9]{4}6085$').hasMatch(number)) return null;
  return Uri.https('wa.me', '/$number');
}

bool whatsAppPilotZone(Map<dynamic, dynamic>? zone) =>
    zone?['zone_key'] == 'iquique' &&
    zone?['country_code'] == 'CL' &&
    zone?['currency_code'] == 'CLP';
