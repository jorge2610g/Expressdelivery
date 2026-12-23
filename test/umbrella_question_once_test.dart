import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Calificar y la pregunta de la sombrilla salen solo en «Llegaste a …»
/// (pasajero) y en la hoja al terminar (conductor): sin barras ni ventanas
/// repetidas en Inicio.
void main() {
  final home = File('lib/video_style_home.dart').readAsStringSync();

  test('Inicio no repite la calificación ni la sombrilla', () {
    expect(home, isNot(contains('_PendingRatingCard')));
    expect(home, isNot(contains('Toca aquí para dejar tu calificación')));
    expect(home, isNot(contains('_askUmbrellaIfPending')));
    expect(home, isNot(contains('¿El conductor tenía sombrilla?')));
  });

  test('siguen «Llegaste a …» y la hoja del conductor al terminar', () {
    expect(home, contains('unawaited(_showArrived(currentPending!));'));
    expect(home, contains('askUmbrella: askUmbrella,'));
    expect(home, contains('await _ratePending(currentPending!);'));
  });
}
