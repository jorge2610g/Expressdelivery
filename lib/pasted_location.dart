/// Reconoce una ubicación pegada en un buscador de direcciones: Plus Code,
/// coordenadas o enlace largo de Google Maps. Todo se calcula aquí, sin red.
library;

import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

const _alphabet = '23456789CFGHJMPQRVWX';

// Grados que abarca cada par de caracteres, del primero al quinto.
const _pairDegrees = [20.0, 1.0, 0.05, 0.0025, 0.000125];

// Solo un «+» con código delante y detrás, sin letras ni números pegados.
final _plusCode = RegExp(
  r'(?<![0-9A-Za-zÀ-ÿ+])([23456789CFGHJMPQRVWX]{4}(?:[23456789CFGHJMPQRVWX]{2}){0,2})'
  r'\+([23456789CFGHJMPQRVWX]{2,7})(?![0-9A-Za-zÀ-ÿ+])',
  caseSensitive: false,
);

const _lat = r'(-?\d{1,2}[.,]\d{3,})';
const _lng = r'(-?\d{1,3}[.,]\d{3,})';

// Todo el texto es el par de coordenadas.
final _coordinates = RegExp(
  r'^\s*[(\[]?\s*' + _lat + r'(?:\s*[,;]\s*|\s+)' + _lng + r'\s*[)\]]?\s*$',
);

const _linkNumber = r'(-?\d{1,3}(?:\.\d+)?)';
final _googleHost = RegExp(
  r'(google\.[a-z.]+/maps|maps\.google\.[a-z.]+)',
  caseSensitive: false,
);
// En orden: !3d!4d es el lugar; @ es solo el centro de la vista.
final _linkPatterns = [
  RegExp('!3d$_linkNumber!4d$_linkNumber'),
  RegExp('[?&](?:q|query)=$_linkNumber(?:,|%2C)\\s*$_linkNumber',
      caseSensitive: false),
  RegExp('@$_linkNumber,$_linkNumber'),
];

/// El punto que dice [text], o null si es una dirección normal. [reference] solo
/// hace falta para los Plus Code cortos («9HRF+P9 David»).
LatLng? parsePastedLocation(String text, {LatLng? reference}) {
  final clean = text.trim();
  if (clean.isEmpty) return null;

  if (_googleHost.hasMatch(clean)) {
    for (final pattern in _linkPatterns) {
      final match = pattern.firstMatch(clean);
      if (match != null) return _point(match[1]!, match[2]!);
    }
    return null;
  }

  final pair = _coordinates.firstMatch(clean);
  if (pair != null) return _point(pair[1]!, pair[2]!);

  final code = _plusCode.firstMatch(clean);
  if (code == null) return null;
  final prefix = code[1]!.toUpperCase();
  final suffix = code[2]!.toUpperCase();
  if (prefix.length == 8) return _decode(prefix + suffix);
  if (reference == null) return null;
  return _recoverNearest(prefix + suffix, 8 - prefix.length, reference);
}

LatLng? _point(String latitude, String longitude) {
  final lat = double.tryParse(latitude.replaceAll(',', '.'));
  final lng = double.tryParse(longitude.replaceAll(',', '.'));
  if (lat == null || lng == null || lat.abs() > 90 || lng.abs() > 180) {
    return null;
  }
  return LatLng(lat, lng);
}

/// Centro del cuadro de un código completo (sin el «+»).
LatLng? _decode(String code) {
  var lat = -90.0, lng = -180.0;
  var latSize = 20.0, lngSize = 20.0;
  final pairs = math.min(code.length, 10);
  for (var i = 0; i + 1 < pairs; i += 2) {
    latSize = lngSize = _pairDegrees[i ~/ 2];
    lat += _alphabet.indexOf(code[i]) * latSize;
    lng += _alphabet.indexOf(code[i + 1]) * lngSize;
  }
  // Del carácter 11 en adelante, una rejilla de 4 columnas y 5 filas.
  for (var i = 10; i < code.length; i++) {
    latSize /= 5;
    lngSize /= 4;
    final digit = _alphabet.indexOf(code[i]);
    lat += (digit ~/ 4) * latSize;
    lng += (digit % 4) * lngSize;
  }
  lat += latSize / 2;
  lng += lngSize / 2;
  if (lat > 90 || lng > 180) return null;
  return LatLng(lat, lng);
}

/// `recoverNearest` de Open Location Code: completa el código con el comienzo
/// del de la referencia y, si quedó a más de media celda, pasa a la vecina.
LatLng? _recoverNearest(String short, int missing, LatLng reference) {
  final refLat = reference.latitude.clamp(-90.0, 90.0);
  var refLng = reference.longitude;
  while (refLng < -180) {
    refLng += 360;
  }
  while (refLng >= 180) {
    refLng -= 360;
  }

  // Lado de la celda que falta: 20^(2 - faltantes / 2) grados.
  final resolution = math.pow(20, 2 - missing ~/ 2).toDouble();
  final half = resolution / 2;

  var lat = math.min(refLat, 90 - 1e-10) + 90;
  var lng = refLng + 180;
  final prefix = StringBuffer();
  for (var i = 0; i < missing; i += 2) {
    final size = _pairDegrees[i ~/ 2];
    final latDigit = (lat / size).floor();
    final lngDigit = (lng / size).floor();
    prefix
      ..write(_alphabet[latDigit])
      ..write(_alphabet[lngDigit]);
    lat -= latDigit * size;
    lng -= lngDigit * size;
  }

  final area = _decode('$prefix$short');
  if (area == null) return null;
  var latitude = area.latitude;
  var longitude = area.longitude;
  if (refLat + half < latitude && latitude - resolution >= -90) {
    latitude -= resolution;
  } else if (refLat - half > latitude && latitude + resolution <= 90) {
    latitude += resolution;
  }
  if (refLng + half < longitude) {
    longitude -= resolution;
  } else if (refLng - half > longitude) {
    longitude += resolution;
  }
  if (longitude < -180) longitude += 360;
  if (longitude > 180) longitude -= 360;
  return LatLng(latitude, longitude);
}
