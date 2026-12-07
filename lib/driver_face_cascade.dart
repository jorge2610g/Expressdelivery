import 'dart:async';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import 'driver_face_detector.dart';

const String kFaceCascadeUrl =
    'https://cdn.jsdelivr.net/npm/tracking@1.1.3/build/data/face-min.js';

Float64List? _cached;
Future<Float64List?>? _loading;

/// Descarga (una sola vez) los datos del detector de caras. Devuelve null si
/// no se pudo (sin red, por ejemplo): entonces la ayuda en vivo sigue sin
/// reconocer caras y la captura nunca se bloquea.
Future<Float64List?> loadFaceCascade({http.Client? client}) {
  final cached = _cached;
  if (cached != null) return Future.value(cached);
  return _loading ??= _download(client).then((value) {
    if (value == null) _loading = null; // permite reintentar más tarde
    return value;
  });
}

Future<Float64List?> _download(http.Client? client) async {
  final c = client ?? http.Client();
  try {
    final res = await c
        .get(Uri.parse(kFaceCascadeUrl))
        .timeout(const Duration(seconds: 10));
    if (res.statusCode != 200) return null;
    return _cached = parseFaceCascade(res.body);
  } catch (_) {
    return null;
  } finally {
    if (client == null) c.close();
  }
}
