import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Contratos del flujo «Pedir un viaje» con menos pantallas: la ruta se
/// confirma una vez, el punto de encuentro se cambia en el mismo panel y los
/// diálogos repetidos se unificaron. El comportamiento visual se valida en el
/// teléfono; aquí se fija que no vuelvan las pantallas y diálogos eliminados.
void main() {
  late String home;

  setUpAll(() {
    home = File('lib/video_style_home.dart').readAsStringSync();
  });

  String section(String from, String to) {
    final start = home.indexOf(from);
    final end = home.indexOf(to, start + from.length);
    expect(start, isNonNegative, reason: 'falta $from');
    expect(end, greaterThan(start), reason: 'falta $to');
    return home.substring(start, end);
  }

  test('Solicitar ya no abre la pantalla «Punto de encuentro» y conserva las verificaciones', () {
    final body = section(
      'Future<void> _createServiceBody() async {',
      'if (zoneOutsideCoverage || rideServices.isEmpty) {',
    );
    expect(body, isNot(contains('PickupConfirmationPage')));
    expect(body, isNot(contains('Navigator.push')));
    expect(body, contains('if (!await ensurePassengerVerified(context)) return;'));
    // Pegado a esquina y límite de 200 m, automáticos y sin abrir pantalla.
    expect(body, contains('final from = await _snapPickupForRequest(originalPickup);'));
  });

  test('el punto de recogida se ajusta solo con la misma función que la pantalla de ajuste', () {
    final snap = section(
      'Future<PickedLocation> _snapPickupForRequest(',
      'Future<void> _pickDestination() async {',
    );
    expect(snap, contains('snapPickupAutomatically('));
    expect(snap, contains('return current;'));
    final picker = File('lib/location_picker.dart').readAsStringSync();
    expect(picker, contains('snapPickupLatLng('));
  });

  test('el código muerto de la pantalla antigua «Elige tu viaje» ya no existe', () {
    expect(home, isNot(contains('class _RideOfferCard')));
    expect(home, isNot(contains('class _RideChoiceCard')));
    expect(home, isNot(contains('_RideChoiceCard(')));
  });

  test('la ruta se confirma sola al elegir destino, origen o lugar guardado', () {
    expect(home, contains('Future<void> _fitRouteAndConfirm() async {'));
    final pickDestination = section(
      'Future<void> _pickDestination() async {',
      'Future<void> _fitRoute() async {',
    );
    expect(pickDestination, contains('await _fitRouteAndConfirm();'));
    final pickPickup = section(
      'Future<void> _pickPickup() async {',
      'Future<void> _adjustPickupPoint() async {',
    );
    expect(pickPickup, contains('await _fitRouteAndConfirm();'));
    final saved = section(
      'void _applySavedPlace(Map<String, dynamic> row) {',
      '/// «Ver todos»',
    );
    expect(saved, contains('_fitRouteAndConfirm()'));
    // Los avisos de cobertura y seguridad siguen corriendo en _confirmRoute.
    expect(home, contains('Aviso de seguridad'));
  });

  test('el panel de servicios trae «Punto de encuentro · Cambiar» y un solo botón Solicitar', () {
    final list = section('class _RideListCardState', 'class _RideServiceSlots');
    expect(list, contains("'Punto de encuentro · '"));
    expect(list, contains("ValueKey('ride-pickup-line')"));
    expect(list, contains("'Solicitar ' +"));
    expect(list, isNot(contains("'Confirmar ' + p.selectedLabel")));
    expect(list, isNot(contains("'Confirmar · ofreces '")));
    // «Tu oferta» se escribe en línea: ya no abre un diálogo.
    expect(list, isNot(contains('onEditFare')));
    expect(list, contains("ValueKey('offer-amount-field')"));
  });

  test('«Cuándo» es una sola hoja con fecha y hora', () {
    final body = section(
      'Future<void> _chooseSchedule(BuildContext context) async {',
      'Future<void> _choosePayment(BuildContext context) async {',
    );
    expect(body, contains('showPassengerScheduleSheet('));
    expect(body, isNot(contains('showDatePicker(')));
    expect(body, isNot(contains('showTimePicker(')));
    expect(body, contains('Programa el viaje con al menos 15 minutos de anticipación.'));
  });

  test('cupones: una sola entrada que abre «Tus cupones»', () {
    final banner = section(
      'Widget _unappliedCouponBanner(BuildContext context, bool busy) {',
      'Widget _couponBanner(',
    );
    expect(banner, isNot(contains('onAddCoupon')));
    expect('p.onCoupon'.allMatches(banner).length, greaterThanOrEqualTo(3));
  });

  test('«¿Seguimos buscando?» se muestra dentro de la tarjeta de búsqueda, sin diálogos', () {
    final decision = section(
      'Future<void> _showSearchRenewalDecision(',
      'Future<void> _searchAgainFor(',
    );
    expect(decision, isNot(contains('showDialog')));
    expect(home, contains('_SearchRenewalInline('));
    expect(home, contains('renewalPrompt: renewalPrompt,'));
  });

  test('cancelar la búsqueda pide una sola hoja de motivos', () {
    final cancel = section(
      'Future<void> _cancelOpenRide(Map<String, dynamic> ride) async {',
      'Future<void> _cancelActiveTrip(',
    );
    expect('askPassengerCancellationWithFee('.allMatches(cancel).length, 1);
    expect(cancel, isNot(contains('showDialog')));
  });
}
