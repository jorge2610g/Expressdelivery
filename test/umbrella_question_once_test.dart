import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// La pregunta de la sombrilla salía dos veces al terminar el viaje: en
/// «Llegaste a …» y en la ventana suelta que quedaba debajo.
void main() {
  test('la ventana suelta solo pregunta por un viaje ya calificado', () {
    final home = File('lib/video_style_home.dart').readAsStringSync();
    final start = home.indexOf('Future<void> _askUmbrellaIfPending()');
    final body = home.substring(start, home.indexOf('showDialog<bool>', start));
    final rated = body.indexOf('ratingAlreadyExists(tripId: tripId)');
    final claimed = body.indexOf('_umbrellaAskedTrips.add(tripId)');
    expect(rated, greaterThan(0));
    expect(claimed, greaterThan(rated));
    // «Llegaste a …» reserva el viaje antes de abrirse.
    expect(home, contains('if (askUmbrella) _umbrellaAskedTrips.add(tripId);'));
  });
}
