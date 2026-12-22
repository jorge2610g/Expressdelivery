import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final src = File('lib/video_style_home.dart').readAsStringSync();

  test('pedido de restaurante del conductor reutiliza la tarjeta del taxi', () {
    expect(src, contains('class _DriverOrderTripCard'));
    expect(src, contains('return _DriverActiveTripCard('));
    for (final t in ['Ve al local', 'En el local', 'Llevando el pedido', 'En el destino']) {
      expect(src, contains("'$t'"));
    }
    for (final t in ['Llegué al local', 'Pedido recogido', 'Llegué con el cliente', 'Entregar pedido']) {
      expect(src, contains(t));
    }
  });

  test('la tarjeta del taxi sigue arrastrándose (abre y cierra con el dedo)', () {
    expect(src, contains('return DriverServiceCard('));
    final card = File('lib/driver_service_card.dart').readAsStringSync();
    expect(card, contains('onVerticalDragUpdate'));
    expect(card, contains('_settle(velocity'));
  });

  test('sin tarjetas ni colores inventados del pedido', () {
    for (final gone in [
      '_RestaurantTopBar',
      '_RestaurantOfferView',
      '_RestaurantActiveSheet',
      '_RestaurantDeliveredPage',
      '_rsBg',
      '_rsPanel',
      '_rsBlue',
      '_rsOrange',
      '_rsGreen',
    ]) {
      expect(src, isNot(contains(gone)), reason: gone);
    }
  });

  test('calificación pendiente oculta con viaje o pedido activo', () {
    // La calificación vive solo en el panel sin servicio en curso.
    final active = src.substring(
      src.indexOf('class _DriverBottomPanel extends'),
      src.indexOf('class _DriverHomeHeader extends'),
    );
    expect(active, isNot(contains('pendingRating')));
    expect(src, contains('if (!hasActiveDriverService) {\n                            return _DriverIdlePanel('));
  });
}
