import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';

/// Android usa el SDK oficial de Mapbox (el mismo motor y los mismos estilos
/// que la web). iOS no está en este alcance y sigue con las teselas de siempre.
final bool expressMapboxNativeSupported =
    !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

const String _darkStyle = 'mapbox://styles/mapbox/dark-v11';
const String _lightStyle = 'mapbox://styles/mapbox/streets-v12';

/// Mapa de Mapbox dibujado por el SDK nativo, detrás de flutter_map. Hace lo
/// mismo que la web: flutter_map sigue dibujando marcadores, rutas y gestos,
/// y este mapa solo copia su cámara. Mapbox mide el mundo en teselas de 512 px
/// y flutter_map en 256 px: el zoom de Mapbox es el de flutter_map menos 1.
class ExpressMapboxNativeBasemap extends StatefulWidget {
  const ExpressMapboxNativeBasemap({
    super.key,
    required this.token,
    required this.dark,
    required this.latitude,
    required this.longitude,
    required this.zoom,
    this.rotation = 0,
    this.onLoaded,
  });

  final String token;
  final bool dark;
  final double latitude;
  final double longitude;
  final double zoom;

  /// Rotación de flutter_map en grados (sentido horario del mapa).
  final double rotation;
  final void Function(int milliseconds)? onLoaded;

  @override
  State<ExpressMapboxNativeBasemap> createState() =>
      _ExpressMapboxNativeBasemapState();
}

class _ExpressMapboxNativeBasemapState
    extends State<ExpressMapboxNativeBasemap> {
  MapboxMap? _map;
  late final Stopwatch _clock = Stopwatch()..start();
  bool _loadedReported = false;

  @override
  void initState() {
    super.initState();
    // El token debe estar puesto antes de crear el mapa.
    MapboxOptions.setAccessToken(widget.token);
  }

  CameraOptions _camera() => CameraOptions(
        center: Point(coordinates: Position(widget.longitude, widget.latitude)),
        zoom: (widget.zoom - 1).clamp(0.0, 22.0),
        bearing: (-widget.rotation) % 360,
        pitch: 0,
      );

  Future<void> _onCreated(MapboxMap map) async {
    _map = map;
    // flutter_map es quien atiende los dedos; este mapa solo se deja mover.
    try {
      await map.gestures.updateSettings(GesturesSettings(
        rotateEnabled: false,
        scrollEnabled: false,
        pitchEnabled: false,
        pinchToZoomEnabled: false,
        doubleTapToZoomInEnabled: false,
        doubleTouchToZoomOutEnabled: false,
        quickZoomEnabled: false,
        simultaneousRotateAndPinchToZoomEnabled: false,
      ));
      await map.compass.updateSettings(CompassSettings(enabled: false));
      await map.scaleBar.updateSettings(ScaleBarSettings(enabled: false));
      // La atribución de Mapbox la muestra la propia app (igual que en web).
      await map.logo.updateSettings(LogoSettings(enabled: false));
      await map.attribution.updateSettings(AttributionSettings(enabled: false));
      await map.setCamera(_camera());
    } catch (_) {
      // El mapa sigue visible aunque un ajuste no se pueda aplicar.
    }
  }

  @override
  void didUpdateWidget(covariant ExpressMapboxNativeBasemap oldWidget) {
    super.didUpdateWidget(oldWidget);
    final map = _map;
    if (map == null) return;
    if (oldWidget.token != widget.token) {
      MapboxOptions.setAccessToken(widget.token);
    }
    if (oldWidget.dark != widget.dark) {
      map.loadStyleURI(widget.dark ? _darkStyle : _lightStyle);
    }
    if (oldWidget.latitude != widget.latitude ||
        oldWidget.longitude != widget.longitude ||
        oldWidget.zoom != widget.zoom ||
        oldWidget.rotation != widget.rotation) {
      map.setCamera(_camera());
    }
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: MapWidget(
        // Cambiar de token rehace el mapa; claro/oscuro solo cambia el estilo.
        key: ValueKey<String>(widget.token),
        styleUri: widget.dark ? _darkStyle : _lightStyle,
        // ignore: experimental_member_use
        androidHostingMode: AndroidPlatformViewHostingMode.TLHC_VD,
        // Sin reconocedores: el mapa nativo no se queda con los gestos.
        gestureRecognizers: const <Factory<OneSequenceGestureRecognizer>>{},
        onMapCreated: _onCreated,
        onMapLoadedListener: (_) {
          if (_loadedReported) return;
          _loadedReported = true;
          widget.onLoaded?.call(_clock.elapsedMilliseconds);
        },
      ),
    );
  }
}
