import 'dart:io';

import 'package:expressdelivery/passenger_service_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

String _between(String src, String start, String end) {
  final a = src.indexOf(start);
  expect(a, greaterThanOrEqualTo(0), reason: start);
  final b = src.indexOf(end, a);
  expect(b, greaterThan(a), reason: end);
  return src.substring(a, b);
}

void main() {
  final src = File('lib/video_style_home.dart').readAsStringSync();

  test('el Inicio de Viajes usa «¿A dónde vamos?» y no el asa «Desliza»', () {
    final view = _between(src, 'class _RideHomeView', 'class _RideHomePlaceCard');
    expect(view, contains("'¿A dónde vamos?'"));
    expect(view, contains("'Lugares guardados'"));
    expect(view, contains("'Agregar casa'"));
    expect(view, contains("'Agregar trabajo'"));
    expect(view, contains("placement: 'map_home'"));
    expect(view, contains("message: 'Programar'"));
    expect(view, isNot(contains('Desliza')));
    expect(view, isNot(contains('_HomeFoldHandle')));
    expect(view, isNot(contains("'¿A dónde vas?'")));
  });

  test('el inicio de Viajes conserva la calificación pendiente y su anuncio', () {
    final view = _between(src, 'class _RideHomeView', 'class _RideHomePlaceCard');
    expect(view, contains('_PendingRatingCard('));
    expect(view, contains('onRatePending(data.pendingRating!)'));
    expect(view, contains("placement: 'taxi_complete'"));
    expect(view, contains("placement: 'taxi_home_top'"));
    expect(
      view.indexOf("'taxi_complete'"),
      lessThan(view.indexOf("'taxi_home_top'")),
    );
    expect(view, contains('data.openRide == null'));
  });

  test('programar desde el inicio se restaura si no hay destino y hay chip', () {
    final method = _between(
      src,
      'Future<void> _scheduleFromHome()',
      'Future<void> _pickDestination()',
    );
    expect(method, contains('final previous = scheduledFor;'));
    expect(method, contains('destination == null'));
    expect(method, contains('scheduledFor = previous'));
    final view = _between(src, 'class _RideHomeView', 'class _RideHomePlaceCard');
    expect(view, contains("'Programado · \${_formatSchedule(scheduledFor!)}'"));
    expect(view, contains('onPressed: onClearSchedule'));
    expect(view, contains('width: 44'));
    final map = _between(src, 'class _RideHomeMapCard', 'class _SavedPlacesGrid');
    expect(map, contains("label: 'Buscar destino'"));
    expect(map, contains('conductores cerca'));
    expect(map, isNot(contains('motos cerca')));
  });

  test('Viajes usa la persona con la mano levantada en la barra', () {
    expect(passengerServiceBarIcons['ride'], Icons.emoji_people_rounded);
    expect(
      File('lib/passenger_service_bar.dart').readAsStringSync(),
      contains('Icons.emoji_people_rounded'),
    );
  });

  test('la rama !routeConfirmed no pinta «Confirma tu ruta»', () {
    final branch = _between(
      src,
      '] else if (!routeConfirmed) ...[',
      '  Future<void> _editFare',
    );
    expect(branch.length, lessThan(900));
    expect(branch, isNot(contains('Confirma tu ruta')));
    expect(branch, isNot(contains('Confirmar ruta y continuar')));
    expect(branch, contains('_RideShimmer'));
  });

  test('el token blueTint existe en claro y oscuro', () {
    final tokens =
        File('lib/design/express_tokens.dart').readAsStringSync();
    expect(tokens, contains('blueTint = Color(0xFFEAF1FB)'));
    expect(tokens, contains('static const blueTint = Color(0xFF16263D)'));
  });
}
