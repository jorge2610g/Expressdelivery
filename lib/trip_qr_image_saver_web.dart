// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use
import 'dart:html' as html;
import 'dart:typed_data';

/// Descarga [bytes] como archivo desde el navegador.
Future<bool> saveTripQrImage(String filename, Uint8List bytes) async {
  try {
    final dot = filename.lastIndexOf('.');
    final ext = dot > 0 ? filename.substring(dot + 1) : 'png';
    final mime = ext == 'jpg' ? 'image/jpeg' : 'image/$ext';
    final blob = html.Blob([bytes], mime);
    final url = html.Url.createObjectUrlFromBlob(blob);
    final a = html.AnchorElement(href: url)..download = filename;
    html.document.body?.append(a);
    a.click();
    a.remove();
    html.Url.revokeObjectUrl(url);
    return true;
  } catch (_) {
    return false;
  }
}
