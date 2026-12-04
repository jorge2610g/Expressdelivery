import 'dart:async';
import 'dart:html' as html;
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

/// Convierte el evento de orientación del navegador en rumbo geográfico.
/// Android entrega `alpha` (antihorario, con `absolute`); iPhone entrega
/// `webkitCompassHeading` (horario, ya geográfico).
Stream<double> deviceCompassHeading() {
  late StreamController<double> controller;
  StreamSubscription<html.Event>? sub;
  StreamSubscription<html.Event>? absSub;
  double? last;

  void emit(double? heading) {
    if (heading == null || !heading.isFinite) return;
    final value = (heading % 360 + 360) % 360;
    if (last != null) {
      var diff = (value - last!).abs();
      if (diff > 180) diff = 360 - diff;
      if (diff < 3) return;
    }
    last = value;
    if (!controller.isClosed) controller.add(value);
  }

  void handle(html.Event event, {required bool absoluteEvent}) {
    double? heading;
    try {
      // Lectura directa de propiedades JS: el tipo Dart del evento no expone
      // alpha ni webkitCompassHeading y un acceso dinámico lanzaría error.
      final obj = event as JSObject;
      final ios = obj.getProperty<JSAny?>('webkitCompassHeading'.toJS);
      final alpha = obj.getProperty<JSAny?>('alpha'.toJS);
      final abs = obj.getProperty<JSAny?>('absolute'.toJS);
      if (ios.isA<JSNumber>()) {
        heading = (ios as JSNumber).toDartDouble;
      } else if (alpha.isA<JSNumber>() &&
          (absoluteEvent || (abs.isA<JSBoolean>() && (abs as JSBoolean).toDart))) {
        heading = 360 - (alpha as JSNumber).toDartDouble;
      }
    } catch (_) {
      return;
    }
    emit(heading);
  }

  controller = StreamController<double>(
    onListen: () {
      try {
        sub = html.window
            .on['deviceorientation']
            .listen((e) => handle(e, absoluteEvent: false));
        absSub = html.window
            .on['deviceorientationabsolute']
            .listen((e) => handle(e, absoluteEvent: true));
      } catch (_) {}
    },
    onCancel: () async {
      await sub?.cancel();
      await absSub?.cancel();
    },
  );
  return controller.stream;
}
