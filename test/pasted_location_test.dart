import 'package:expressdelivery/map_provider.dart';
import 'package:expressdelivery/pasted_location.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

const _david = LatLng(8.4273, -82.4309);

void _expectPoint(LatLng? point, double lat, double lng,
    [double tolerance = 0.00001]) {
  expect(point, isNotNull);
  expect(point!.latitude, closeTo(lat, tolerance));
  expect(point.longitude, closeTo(lng, tolerance));
}

void main() {
  test('Plus Code completo, con o sin texto alrededor', () {
    for (final text in [
      '66WV9HRF+P9',
      '66wv9hrf+p9',
      '  66WV9HRF+P9, David, Panamá ',
    ]) {
      _expectPoint(parsePastedLocation(text), 8.3918125, -82.4265625);
    }
  });

  test('Plus Code corto se completa con la referencia', () {
    _expectPoint(parsePastedLocation('9HRF+P9 David', reference: _david),
        8.3918125, -82.4265625);
    // La referencia en otra celda de un grado: se pasa a la vecina.
    _expectPoint(
        parsePastedLocation('9HRF+P9', reference: const LatLng(7.95, -81.95)),
        8.3918125, -82.4265625);
    expect(parsePastedLocation('9HRF+P9 David'), isNull);
  });

  test('Plus Code corto junto al borde de la celda salta a la vecina', () {
    // La referencia está justo pasado el grado 9 y el punto justo antes.
    _expectPoint(
        parsePastedLocation('XGXX+XX', reference: const LatLng(9.001, -82.475)),
        parsePastedLocation('66WVXGXX+XX')!.latitude,
        parsePastedLocation('66WVXGXX+XX')!.longitude);
    expect(parsePastedLocation('66WVXGXX+XX')!.latitude, lessThan(9));
    // Y al revés: referencia antes del grado 9, punto justo después.
    _expectPoint(
        parsePastedLocation('2G22+22', reference: const LatLng(8.999, -82.475)),
        parsePastedLocation('66XV2G22+22')!.latitude,
        parsePastedLocation('66XV2G22+22')!.longitude);
    expect(parsePastedLocation('66XV2G22+22')!.latitude, greaterThan(9));
  });

  test('coordenadas pegadas', () {
    for (final text in [
      '8.391813, -82.426563',
      '(8.391813,-82.426563)',
      '8.391813 -82.426563',
      '8,391813 -82,426563',
      '8,391813, -82,426563',
    ]) {
      _expectPoint(parsePastedLocation(text), 8.391813, -82.426563);
    }
    _expectPoint(parsePastedLocation('-33.4489, -70.6693'), -33.4489, -70.6693);
    expect(parsePastedLocation('91.000000, -82.000000'), isNull);
    expect(parsePastedLocation('8.000000, -182.000000'), isNull);
  });

  test('enlaces largos de Google Maps', () {
    _expectPoint(
        parsePastedLocation(
            'https://www.google.com/maps/place/X/@8.40,-82.40,17z/data=!3d8.391813!4d-82.426563'),
        8.391813, -82.426563);
    _expectPoint(
        parsePastedLocation('https://www.google.com/maps/@8.391813,-82.426563,17z'),
        8.391813, -82.426563);
    _expectPoint(
        parsePastedLocation('https://maps.google.com/?q=8.391813,-82.426563'),
        8.391813, -82.426563);
    expect(parsePastedLocation('https://maps.app.goo.gl/AbCd123'), isNull);
  });

  test('las direcciones normales no se confunden', () {
    for (final text in [
      'Fresia 2039',
      'Av. Balmaceda 123, Iquique',
      'Calle 5, 12',
      'Calle 8.5, 12.3',
      'Pasaje 3 1/2 + 45',
      'Hotel A+B, David',
      'C++',
      '',
    ]) {
      expect(parsePastedLocation(text, reference: _david), isNull,
          reason: text);
    }
  });

  test('el buscador devuelve un solo punto sin buscar en Mapbox', () async {
    final results = await ExpressMapProvider.searchAddress(
      query: '66WV9HRF+P9, David',
      countryCode: 'PA',
      proximity: _david,
    );
    expect(results, hasLength(1));
    expect(results.single.label, '66WV9HRF+P9, David');
    expect(results.single.latitude, closeTo(8.3918125, 0.00001));
  });
}
