// La respuesta real de Stream (sin datos personales) se lee con la librería de
// Android. Sin `camera_facing` fallaba y ninguna llamada llegaba a conectar.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:stream_video/open_api/video/coordinator/api.dart';

void main() {
  Map<String, dynamic> body() =>
      jsonDecode(File('test/fixtures/stream_get_call.json').readAsStringSync())
          as Map<String, dynamic>;

  test('la llamada creada por el servidor se puede leer', () {
    final call = GetCallResponse.fromJson(body())!.call;
    expect(call.settings.video.enabled, isFalse);
    expect(call.settings.limits.maxDurationSeconds, 300);
  });

  test('con camera_facing vacío la librería falla: el servidor lo manda', () {
    final broken = body();
    broken['call']['settings']['video']['camera_facing'] = '';
    expect(() => GetCallResponse.fromJson(broken), throwsA(anything));
    expect(
      File('supabase/functions/zego-call/index.ts').readAsStringSync(),
      contains("camera_facing: 'front'"),
    );
  });
}
