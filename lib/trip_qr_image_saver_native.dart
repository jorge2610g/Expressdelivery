import 'dart:typed_data';

import 'package:gal/gal.dart';

/// Guarda [bytes] en la galería del teléfono. Devuelve true si quedó guardada.
Future<bool> saveTripQrImage(String filename, Uint8List bytes) async {
  try {
    if (!await Gal.hasAccess()) {
      if (!await Gal.requestAccess()) return false;
    }
    final dot = filename.lastIndexOf('.');
    final name = dot > 0 ? filename.substring(0, dot) : filename;
    await Gal.putImageBytes(bytes, name: name);
    return true;
  } catch (_) {
    return false;
  }
}
