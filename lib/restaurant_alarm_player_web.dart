import 'dart:html' as html;
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Verdadero cuando el navegador no deja sonar hasta que alguien toque la página.
final ValueNotifier<bool> restaurantAlarmBlocked = ValueNotifier(false);

JSObject? _ctx;
JSObject? _source;
final Map<String, JSObject> _buffers = {};
// Cada orden de sonar o callar invalida las anteriores que aún estén cargando.
int _turn = 0;

JSObject? _context() {
  if (_ctx != null) return _ctx;
  final ctor = globalContext['AudioContext'] ?? globalContext['webkitAudioContext'];
  if (ctor == null) return null;
  final ctx = _ctx = (ctor as JSFunction).callAsConstructor<JSObject>();
  // El primer toque en cualquier parte habilita el sonido, y lo que esperaba empieza a sonar.
  void unlock(html.Event _) {
    ctx.callMethod('resume'.toJS);
    _checkBlocked();
  }

  html.document.addEventListener('pointerdown', unlock, true);
  html.document.addEventListener('keydown', unlock, true);
  return ctx;
}

void _checkBlocked() => Future<void>.delayed(const Duration(milliseconds: 400), () {
      restaurantAlarmBlocked.value =
          _source != null && (_ctx?['state'] as JSString?)?.toDart == 'suspended';
    });

/// Toca `assets/sounds/pedido_[sound].mp3`; con [loop] se repite hasta [restaurantAlarmStop].
void restaurantAlarmPlay(String sound, {bool loop = false}) {
  restaurantAlarmStop();
  _start(sound, loop, _turn).catchError((_) {});
}

Future<void> _start(String sound, bool loop, int turn) async {
  final ctx = _context();
  if (ctx == null) return;
  ctx.callMethod('resume'.toJS);
  if (!_buffers.containsKey(sound)) {
    final data = await rootBundle.load('assets/sounds/pedido_$sound.mp3');
    final bytes = Uint8List.fromList(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
    _buffers[sound] =
        await ctx.callMethod<JSPromise<JSObject>>('decodeAudioData'.toJS, bytes.buffer.toJS).toDart;
  }
  if (turn != _turn) return;
  final source = ctx.callMethod<JSObject>('createBufferSource'.toJS);
  source['buffer'] = _buffers[sound];
  source['loop'] = loop.toJS;
  source.callMethod('connect'.toJS, ctx['destination']);
  source.callMethod('start'.toJS);
  _source = source;
  _checkBlocked();
}

void restaurantAlarmStop() {
  _turn++;
  final source = _source;
  _source = null;
  restaurantAlarmBlocked.value = false;
  try {
    source?.callMethod('stop'.toJS);
  } catch (_) {}
}
