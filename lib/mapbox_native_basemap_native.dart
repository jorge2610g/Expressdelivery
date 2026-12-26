import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
// Mapbox trae su propio Size; aquí se usa el de Flutter.
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart' hide Size;

import 'map_camera_lag.dart';

/// Android usa el SDK oficial de Mapbox (el mismo motor y los mismos estilos
/// que la web). iOS no está en este alcance y sigue con las teselas de siempre.
final bool expressMapboxNativeSupported =
    !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

const String _darkStyle = 'mapbox://styles/mapbox/dark-v11';
const String _lightStyle = 'mapbox://styles/mapbox/streets-v12';

/// Cuánto sobresale el mapa nativo por cada lado, para que al compensar el
/// retraso no se vean bordes vacíos.
const double _overscan = 48;

/// Mapa de Mapbox dibujado por el SDK nativo, detrás de flutter_map. Hace lo
/// mismo que la web: flutter_map sigue dibujando marcadores, rutas y gestos,
/// y este mapa solo copia su cámara. Mapbox mide el mundo en teselas de 512 px
/// y flutter_map en 256 px: el zoom de Mapbox es el de flutter_map menos 1.
class ExpressMapboxNativeBasemap extends StatefulWidget {
  const ExpressMapboxNativeBasemap({
    super.key,
    required this.token,
    required this.dark,
    this.night = false,
    required this.latitude,
    required this.longitude,
    required this.zoom,
    this.rotation = 0,
    this.onLoaded,
    this.onFailed,
  });

  final String token;
  final bool dark;
  /// Colores «Noche» (ver express_night_map.dart); implica [dark].
  final bool night;
  final double latitude;
  final double longitude;
  final double zoom;

  /// Rotación de flutter_map en grados (sentido horario del mapa).
  final double rotation;
  final void Function(int milliseconds)? onLoaded;

  /// El mapa no cargó (error de estilo/token o demasiado lento).
  final VoidCallback? onFailed;

  @override
  State<ExpressMapboxNativeBasemap> createState() =>
      _ExpressMapboxNativeBasemapState();
}

class _ExpressMapboxNativeBasemapState extends State<ExpressMapboxNativeBasemap>
    with SingleTickerProviderStateMixin {
  MapboxMap? _map;

  /// El mapa nativo va por detrás de flutter_map (ver map_camera_lag.dart):
  /// mientras hay movimiento, cada cuadro se redibuja su transformación.
  final _history = MapCameraHistory();
  // Tamaño visible del mapa, del último layout.
  Size? _view;
  final _frame = ValueNotifier<int>(0);
  late final Ticker _ticker;
  late final Stopwatch _clock = Stopwatch()..start();
  bool _loadedReported = false;
  bool _failedReported = false;
  bool _styleLoaded = false;
  Timer? _watchdog;
  Timer? _repaint;

  void _fail() {
    if (_loadedReported || _styleLoaded || _failedReported || !mounted) return;
    _failedReported = true;
    widget.onFailed?.call();
  }

  @override
  void dispose() {
    _watchdog?.cancel();
    _repaint?.cancel();
    _ticker.dispose();
    _frame.dispose();
    // Nada le habla al mapa nativo después de quitarlo de la pantalla.
    _map = null;
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick);
    _watchdog = Timer(const Duration(seconds: 12), _fail);
    // El token debe estar puesto antes de crear el mapa.
    MapboxOptions.setAccessToken(widget.token);
  }

  CameraOptions _camera() => CameraOptions(
        center: Point(coordinates: Position(widget.longitude, widget.latitude)),
        zoom: (widget.zoom - 1).clamp(0.0, 22.0),
        bearing: (-widget.rotation) % 360,
        pitch: 0,
      );

  MapCameraSample _sample(ExpressMapboxNativeBasemap w) => MapCameraSample(
        latitude: w.latitude,
        longitude: w.longitude,
        zoom: w.zoom,
        rotation: w.rotation,
      );

  // Se usa la marca del cuadro, no el tiempo transcurrido del Ticker.
  Duration get _frameTime => SchedulerBinding.instance.currentFrameTimeStamp;

  void _trackCamera(ExpressMapboxNativeBasemap previous) {
    final t = _frameTime;
    if (_history.isEmpty) {
      _history.record(t - const Duration(milliseconds: 16), _sample(previous));
    }
    _history.record(t, _sample(widget), view: _view);
    if (!_ticker.isActive) _ticker.start();
  }

  void _onTick(Duration _) {
    if (_history.settled(_frameTime)) {
      _history.clear();
      _ticker.stop();
      // Ya quieto: el TextureView se queda un cuadro atrás.
      unawaited(_repaintNative());
    }
    _frame.value++;
  }

  Future<void> _repaintNative() async {
    try {
      await _map?.triggerRepaint();
    } catch (_) {}
  }

  Matrix4 _compensation(Size view) {
    _view = view;
    final shown = _history.isEmpty ? null : _history.shownAt(_frameTime);
    if (shown == null) return Matrix4.identity();
    return coverView(
      lagCompensation(shown, _sample(widget), view) ?? Matrix4.identity(),
      view,
      _overscan,
    );
  }

  /// Modo oscuro: la misma paleta azul marino/grafito que pinta la web sobre
  /// dark-v11 (fondo, agua, edificios, calles y letras). Se repite cada vez
  /// que el estilo termina de cargar.
  Future<void> _paintDark() async {
    final map = _map;
    if (map == null || !widget.dark) return;
    // «Noche» cambia los mismos valores que el oscuro, así se puede volver de
    // uno a otro repintando, sin recargar el estilo.
    final night = widget.night;
    final land = night ? '#1e2636' : '#17233a';
    final water = night ? '#0b2a6b' : '#0f1c33';
    final building = night ? '#222b3d' : '#26385a';
    final park = night ? '#1f3138' : '#17402f';
    try {
      final layers = await map.getStyleLayers();
      Future<void> p(String id, String key, Object value) async {
        try {
          await map.setStyleLayerProperty(id, key, value);
        } catch (_) {}
      }

      for (final l in layers) {
        if (l == null) continue;
        final id = l.id;
        final t = l.type;
        if (t == 'background') {
          await p(id, 'background-color', land);
        } else if (t == 'fill') {
          if (id.contains('water')) {
            await p(id, 'fill-color', water);
          } else if (id.contains('building')) {
            await p(id, 'fill-color', building);
          } else if (id == 'landuse') {
            // Parques, pasto, bosque y canchas en verde; el resto, como la tierra.
            await p(id, 'fill-color', [
              'match',
              ['get', 'class'],
              [
                'park',
                'grass',
                'wood',
                'scrub',
                'pitch',
                'golf_course',
                'cemetery',
                'agriculture'
              ],
              park,
              land
            ]);
          } else if (id.contains('national-park')) {
            await p(id, 'fill-color', park);
          } else {
            await p(id, 'fill-color', land);
          }
        } else if (t == 'fill-extrusion') {
          await p(id, 'fill-extrusion-color', building);
        } else if (t == 'line') {
          if (RegExp(r'road|bridge|tunnel|ferry').hasMatch(id)) {
            if (RegExp(r'case|casing').hasMatch(id)) {
              await p(id, 'line-color', night ? land : '#121c30');
            } else if (night) {
              // El estilo oscuro junta las calles en pocas capas: el tono
              // sale de la clase de cada calle.
              await p(id, 'line-color', [
                'match',
                ['get', 'class'],
                [
                  'motorway',
                  'motorway_link',
                  'trunk',
                  'trunk_link',
                  'primary',
                  'primary_link'
                ],
                '#46546f',
                ['secondary', 'secondary_link', 'tertiary', 'tertiary_link'],
                '#38445d',
                '#2c364c'
              ]);
            } else if (RegExp(r'motorway|trunk|primary|secondary')
                .hasMatch(id)) {
              await p(id, 'line-color', '#5b72a0');
            } else {
              await p(id, 'line-color', '#34476a');
            }
          } else if (id.contains('waterway')) {
            await p(id, 'line-color', water);
          } else if (id.contains('admin')) {
            await p(id, 'line-color', night ? '#38445d' : '#34445a');
          }
        } else if (t == 'symbol') {
          await p(id, 'text-color', night ? '#8d9bb7' : '#ffffff');
          await p(id, 'text-halo-color', night ? '#181f2e' : '#17233a');
          await p(id, 'text-halo-width', 1.4);
        }
      }
    } catch (_) {
      // Si la paleta no se puede aplicar, queda el estilo oscuro de Mapbox.
    }
  }

  /// Mueve el mapa nativo. Con TextureView, un mapa quieto muestra el cuadro
  /// anterior al último hasta que vuelve a dibujar (mapbox-maps-flutter #1154):
  /// al terminar el movimiento se pide un cuadro más para que las calles
  /// coincidan con los marcadores.
  Future<void> _moveNativeCamera() async {
    final map = _map;
    if (map == null) return;
    _repaint?.cancel();
    _repaint = Timer(const Duration(milliseconds: 120), _repaintNative);
    try {
      await map.setCamera(_camera());
    } catch (_) {
      // El mapa se quitó mientras se movía.
    }
  }

  Future<void> _onCreated(MapboxMap map) async {
    if (!mounted) return;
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
      if (mounted) await _moveNativeCamera();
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
      unawaited(map
          .loadStyleURI(widget.dark ? _darkStyle : _lightStyle)
          .catchError((_) {}));
    } else if (oldWidget.night != widget.night) {
      unawaited(_paintDark());
    }
    if (oldWidget.latitude != widget.latitude ||
        oldWidget.longitude != widget.longitude ||
        oldWidget.zoom != widget.zoom ||
        oldWidget.rotation != widget.rotation) {
      _trackCamera(oldWidget);
      unawaited(_moveNativeCamera());
    }
  }

  @override
  Widget build(BuildContext context) {
    final map = MapWidget(
      // Cambiar de token rehace el mapa; claro/oscuro solo cambia el estilo.
      key: ValueKey<String>(widget.token),
      styleUri: widget.dark ? _darkStyle : _lightStyle,
      // Obligatorio con TLHC_VD. Sin esto, Android 14 o superior usa
      // SurfaceView, Flutter lo mete en una pantalla virtual y la app se
      // cierra si el mapa cambia de tamaño justo antes de quitarse (al elegir
      // el destino: se cierra el teclado y se van el buscador y la tarjeta
      // «Cerca de ti»). Ver mapbox-maps-flutter #887.
      textureView: true,
      // ignore: experimental_member_use
      androidHostingMode: AndroidPlatformViewHostingMode.TLHC_VD,
      // Sin reconocedores: el mapa nativo no se queda con los gestos.
      gestureRecognizers: const <Factory<OneSequenceGestureRecognizer>>{},
      onMapCreated: _onCreated,
      onStyleLoadedListener: (_) {
        // Estilo cargado: ya no hay riesgo de pantalla en blanco.
        _styleLoaded = true;
        _watchdog?.cancel();
        _paintDark();
      },
      onMapLoadedListener: (_) {
        if (_loadedReported) return;
        _loadedReported = true;
        _watchdog?.cancel();
        widget.onLoaded?.call(_clock.elapsedMilliseconds);
      },
    );
    // La forma del árbol no cambia nunca: el mapa nativo no se recrea.
    return IgnorePointer(
      child: LayoutBuilder(
        builder: (context, constraints) => Stack(
          clipBehavior: Clip.hardEdge,
          children: [
            Positioned(
              left: -_overscan,
              top: -_overscan,
              right: -_overscan,
              bottom: -_overscan,
              child: AnimatedBuilder(
                animation: _frame,
                child: map,
                builder: (context, child) => Transform(
                  alignment: Alignment.center,
                  transform: _compensation(constraints.biggest),
                  child: child,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
