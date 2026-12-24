import 'dart:io';

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Fuentes reales para las capturas del portal. La carpeta sale de `FLUTTER_ROOT` o,
/// si no está, del ejecutable que corre la prueba (`bin/cache/artifacts/engine/…`).
Future<void> loadPortalShotFonts() async {
  final flutter = Platform.environment['FLUTTER_ROOT'];
  final root = flutter != null
      ? '$flutter/bin/cache/artifacts/material_fonts'
      : '${File(Platform.resolvedExecutable).parent.parent.parent.path}/material_fonts';
  Future<ByteData> read(String name) async =>
      ByteData.sublistView(await File('$root/$name').readAsBytes());
  final roboto = FontLoader('Roboto');
  for (final weight in const ['Regular', 'Medium', 'Bold', 'Black']) {
    roboto.addFont(read('Roboto-$weight.ttf'));
  }
  await roboto.load();
  await (FontLoader('MaterialIcons')..addFont(read('MaterialIcons-Regular.otf'))).load();
}

/// `testWidgets` con las sombras de verdad: el dibujante de las pruebas las pinta
/// como una franja sólida (`debugDisableShadows`). Se restaura al terminar.
void shotWidgets(String name, Future<void> Function(WidgetTester) body) =>
    testWidgets(name, (tester) async {
      debugDisableShadows = false;
      try {
        await body(tester);
      } finally {
        debugDisableShadows = true;
      }
    });
