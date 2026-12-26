import 'dart:async';

import 'package:flutter/widgets.dart';

/// Avisa cuando su hijo vuelve a verse (pestaña de un IndexedStack, ruta que
/// tapaba la pantalla o regreso a la app). Un mapa nativo quieto pierde su
/// textura mientras está oculto y nadie le pide otro cuadro al volver.
/// No avisa en el primer montaje y devuelve siempre el mismo hijo.
class MapShownAgain extends StatefulWidget {
  const MapShownAgain({super.key, required this.child, required this.onShown});

  final Widget child;
  final VoidCallback onShown;

  @override
  State<MapShownAgain> createState() => _MapShownAgainState();
}

class _MapShownAgainState extends State<MapShownAgain>
    with WidgetsBindingObserver {
  /// Repasos por si la textura todavía no estaba lista en el primer intento.
  static const _retries = [
    Duration(milliseconds: 150),
    Duration(milliseconds: 500),
    Duration(milliseconds: 1200),
  ];

  final _timers = <Timer>[];
  bool? _visible;
  // Cambia con cada vuelta u ocultación: anula lo que quedaba pendiente.
  int _turn = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final visible =
        Visibility.of(context) && TickerMode.valuesOf(context).enabled;
    final before = _visible;
    _visible = visible;
    if (!visible) {
      _cancel();
    } else if (before == false) {
      _notify();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // También llega tras un simple «inactive»: repintar de más no molesta.
    if (state == AppLifecycleState.resumed && _visible == true) _notify();
  }

  void _cancel() {
    _turn++;
    for (final timer in _timers) {
      timer.cancel();
    }
    _timers.clear();
  }

  void _notify() {
    _cancel();
    final turn = _turn;
    void shown() {
      if (mounted && turn == _turn) widget.onShown();
    }

    WidgetsBinding.instance
      ..addPostFrameCallback((_) => shown())
      // Al volver a la app puede no haber ningún cuadro programado.
      ..ensureVisualUpdate();
    for (final delay in _retries) {
      _timers.add(Timer(delay, shown));
    }
  }

  @override
  void dispose() {
    _cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
