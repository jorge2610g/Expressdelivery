import 'dart:async';
import 'dart:html' as html;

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
    final dynamic e = event;
    double? heading;
    try {
      final ios = e.webkitCompassHeading;
      if (ios is num) {
        heading = ios.toDouble();
      } else if (e.alpha is num && (absoluteEvent || e.absolute == true)) {
        heading = 360 - (e.alpha as num).toDouble();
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
