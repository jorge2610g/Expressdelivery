import 'dart:js_interop';

@JS('expressSplashStart')
external JSNumber? get _start;

@JS('performance.now')
external double _now();

@JS('expressSplashEnd')
external void _end();

/// Segundos que lleva dibujándose el arranque de `web/index.html`; null si no lo hubo o ya se quitó.
double? startupSplashSeconds() {
  final start = _start?.toDartDouble;
  return start == null ? null : (_now() - start) / 1000;
}

/// Desvanece el arranque de la página.
void endStartupSplash() {
  if (_start != null) _end();
}
