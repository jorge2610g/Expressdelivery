import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final src = File('lib/driver_tutorials_page.dart').readAsStringSync();
  final start = src.indexOf('class _TutorialFullscreenPage ');
  final end = src.indexOf('class _VideoFrameCover');
  final cls = src.substring(start, end);

  test('boton de pantalla completa en el reproductor', () {
    expect(src, contains("'Pantalla completa'"));
    expect(src, contains('Icons.fullscreen_rounded'));
    expect(src, contains('_TutorialFullscreenPage('));
  });

  test('la pantalla completa reutiliza el controlador sin liberarlo', () {
    expect(start, greaterThan(0));
    expect(cls, isNot(contains('controller.dispose')));
    expect(cls, isNot(contains('_c.dispose')));
    expect(cls, isNot(contains('VideoPlayerController.networkUrl')));
  });

  test('restaura orientacion y UI al salir', () {
    final d = cls.substring(cls.indexOf('void dispose()'));
    expect(d, contains('SystemUiMode.edgeToEdge'));
    expect(d, contains('setPreferredOrientations'));
    expect(d, contains('_hideTimer?.cancel()'));
    expect(d, contains('removeListener(_onVideoTick)'));
    expect(cls, contains('SystemUiMode.immersiveSticky'));
    expect(cls, contains('kIsWeb'));
  });

  test('se cierra sola al terminar el video, una vez', () {
    expect(cls, contains('_closing'));
    expect(cls, contains('>= total - 1'));
    expect(cls, contains('maybePop'));
  });
}
