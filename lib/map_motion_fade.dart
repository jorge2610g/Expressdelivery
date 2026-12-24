import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_map/flutter_map.dart';

import 'map_provider.dart';

/// Esconde una capa de marcadores mientras la cámara del mapa se mueve.
///
/// En Android el mapa base lo dibuja el SDK nativo de Mapbox, que copia la
/// cámara con un pequeño retraso; los marcadores de Flutter se mueven al
/// instante y parecen caminar por las calles. Va como hijo de [FlutterMap].
/// Con el resto de mapas base no hay retraso y el hijo se ve siempre.
class MapMotionFade extends StatefulWidget {
  const MapMotionFade({super.key, required this.child, this.active});

  final Widget child;

  /// Solo para pruebas: fuerza si actúa o no. Sin valor, actúa cuando el mapa
  /// base visible es el nativo de Android.
  final bool? active;

  static const Duration fadeOut = Duration(milliseconds: 80);
  static const Duration fadeIn = Duration(milliseconds: 160);

  /// Tiempo sin cambios de cámara para volver a mostrar. El mapa nativo pide su
  /// último cuadro a los 120 ms.
  static const Duration settle = Duration(milliseconds: 220);

  @override
  State<MapMotionFade> createState() => _MapMotionFadeState();
}

class _MapMotionFadeState extends State<MapMotionFade> {
  MapCamera? _camera;
  Timer? _settle;
  bool _moving = false;

  bool get _active =>
      widget.active ?? ExpressMapProvider.nativeBasemapVisible;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final camera = MapCamera.of(context);
    final last = _camera;
    _camera = camera;
    // La primera cámara no es un movimiento.
    if (last == null || !_active) return;
    if (last.center == camera.center &&
        last.zoom == camera.zoom &&
        last.rotation == camera.rotation) {
      return;
    }
    // Sin setState: después de esto siempre viene un build.
    _moving = true;
    _settle?.cancel();
    _settle = Timer(MapMotionFade.settle, () {
      setState(() => _moving = false);
    });
  }

  @override
  void dispose() {
    _settle?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: ExpressMapProvider.basemapChanges,
      child: widget.child,
      builder: (context, child) {
        final hidden = _moving && _active;
        return IgnorePointer(
          ignoring: hidden,
          child: AnimatedOpacity(
            opacity: hidden ? 0 : 1,
            duration: hidden ? MapMotionFade.fadeOut : MapMotionFade.fadeIn,
            alwaysIncludeSemantics: true,
            child: child,
          ),
        );
      },
    );
  }
}
