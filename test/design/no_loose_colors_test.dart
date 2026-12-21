import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Guía de estilo v3: todo color sale de `lib/design/express_tokens.dart`.
/// Esta prueba falla si aparece en `lib/` (fuera de `lib/design/`) un
/// `Color(0x...)` suelto, un degradado o un difuminado.
///
/// Lista blanca (archivo -> motivo). Mantenerla corta.
const _allowedLooseColor = <String, String>{
  // Colores reales de pintura de vehículos (blanco, rojo, plata...) que el
  // conductor declara; no son colores de marca y deben verse como el coche.
  'lib/vehicle_color_badge.dart': 'colores reales de pintura de vehículos',
};

/// Líneas concretas permitidas (archivo -> fragmento exacto de la línea).
const _allowedLines = <String, String>{
  // Color dinámico que viene de la base de datos (entero ARGB), no un literal.
  'lib/video_style_home.dart': 'Color(0xFF000000 | value)',
};

const _forbidden = <String>[
  'LinearGradient',
  'RadialGradient',
  'SweepGradient',
  'BackdropFilter',
  'ImageFilter.blur',
];

List<File> _dartFiles() => Directory('lib')
    .listSync(recursive: true)
    .whereType<File>()
    .where((f) => f.path.endsWith('.dart'))
    .where((f) => !f.path.replaceAll('\\', '/').startsWith('lib/design/'))
    .toList();

void main() {
  test('no hay Color(0x...) sueltos fuera de lib/design', () {
    final bad = <String>[];
    for (final f in _dartFiles()) {
      final path = f.path.replaceAll('\\', '/');
      if (_allowedLooseColor.containsKey(path)) continue;
      final lines = f.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        if (!lines[i].contains('Color(0x')) continue;
        final okLine = _allowedLines[path];
        if (okLine != null && lines[i].contains(okLine)) continue;
        bad.add('$path:${i + 1}: ${lines[i].trim()}');
      }
    }
    expect(bad, isEmpty,
        reason: 'Usa ExpressColors / ExpressDarkColors / ExpressOverlay:\n'
            '${bad.join('\n')}');
  });

  test('no hay degradados ni difuminados en lib', () {
    final bad = <String>[];
    for (final f in _dartFiles()) {
      final lines = f.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        for (final word in _forbidden) {
          if (lines[i].contains(word)) {
            bad.add('${f.path}:${i + 1}: ${lines[i].trim()}');
          }
        }
      }
    }
    expect(bad, isEmpty,
        reason: 'La guía v3 usa color plano, sin degradados ni blur:\n'
            '${bad.join('\n')}');
  });

  test('solo grosores 500 y 700 (w400 normal permitido)', () {
    final bad = <String>[];
    final re = RegExp(r'FontWeight\.w(100|200|300|600|800|900)\b');
    for (final f in _dartFiles()) {
      final lines = f.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        if (re.hasMatch(lines[i])) bad.add('${f.path}:${i + 1}');
      }
    }
    expect(bad, isEmpty, reason: bad.join('\n'));
  });
}
