import 'dart:async';
import 'dart:html' as html;
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:ui_web' as ui_web;

import 'package:flutter/widgets.dart';

import 'vector_basemap_bearing.dart';

const bool vectorBasemapSupported = true;

JSObject? get _glue {
  final value = globalContext.getProperty<JSAny?>('expressVectorMap'.toJS);
  return value.isA<JSObject>() ? value as JSObject : null;
}

/// Mueve el mapa vectorial para que siga la cámara de flutter_map.
/// flutter_map mide el mundo en teselas de 256 px y Mapbox GL en 512 px:
/// el zoom de GL es el de flutter_map menos 1. La rotación también se pasa
/// (como `bearing`): sin ella, cuando el mapa gira, la ruta y los marcadores
/// giran y el fondo se queda con el norte arriba.
class VectorBasemapController {
  html.Element? _element;

  void move(double latitude, double longitude, double flutterMapZoom,
      {double rotation = 0}) {
    final element = _element;
    final glue = _glue;
    if (element == null || glue == null) return;
    glue.callMethodVarArgs<JSAny?>('move'.toJS, <JSAny?>[
      element as JSObject,
      latitude.toJS,
      longitude.toJS,
      (flutterMapZoom - 1).toJS,
      vectorBasemapBearing(rotation).toJS,
    ]);
  }
}

class ExpressVectorBasemap extends StatefulWidget {
  const ExpressVectorBasemap({
    super.key,
    required this.controller,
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

  final VectorBasemapController controller;
  final String token;
  final bool dark;
  /// Colores «Noche» (ver express_night_map.dart); implica [dark].
  final bool night;
  final double latitude;
  final double longitude;
  final double zoom;
  final double rotation;
  final void Function(int milliseconds)? onLoaded;

  /// El mapa no cargó (error o demasiado lento): quien lo usa cae al raster.
  final VoidCallback? onFailed;

  @override
  State<ExpressVectorBasemap> createState() => _ExpressVectorBasemapState();
}

class _ExpressVectorBasemapState extends State<ExpressVectorBasemap> {
  static int _counter = 0;
  late final String _viewType = 'express-vector-basemap-${_counter++}';
  late final html.DivElement _element;
  Timer? _watchdog;
  bool _loaded = false;
  bool _failed = false;

  void _fail() {
    if (_loaded || _failed || !mounted) return;
    _failed = true;
    widget.onFailed?.call();
  }

  @override
  void initState() {
    super.initState();
    _watchdog = Timer(const Duration(seconds: 12), _fail);
    _element = html.DivElement()
      ..style.width = '100%'
      ..style.height = '100%'
      ..style.pointerEvents = 'none';
    widget.controller._element = _element;
    ui_web.platformViewRegistry.registerViewFactory(_viewType, (int _) => _element);
    WidgetsBinding.instance.addPostFrameCallback((_) => _create());
  }

  void _create() {
    final glue = _glue;
    if (glue == null || !mounted) return;
    glue.callMethodVarArgs<JSAny?>('create'.toJS, <JSAny?>[
      _element as JSObject,
      widget.token.toJS,
      widget.dark.toJS,
      widget.latitude.toJS,
      widget.longitude.toJS,
      (widget.zoom - 1).toJS,
      ((JSNumber ms) {
        _loaded = true;
        _watchdog?.cancel();
        final cb = widget.onLoaded;
        if (cb != null) cb(ms.toDartInt);
      }).toJS,
      vectorBasemapBearing(widget.rotation).toJS,
      (() => _fail()).toJS,
      widget.night.toJS,
    ]);
  }

  @override
  void didUpdateWidget(covariant ExpressVectorBasemap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.dark != widget.dark || oldWidget.night != widget.night) {
      _glue?.callMethodVarArgs<JSAny?>('setDark'.toJS, <JSAny?>[
        _element as JSObject,
        widget.dark.toJS,
        widget.night.toJS,
      ]);
    }
  }

  @override
  void dispose() {
    _watchdog?.cancel();
    _glue?.callMethodVarArgs<JSAny?>(
        'destroy'.toJS, <JSAny?>[_element as JSObject]);
    widget.controller._element = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => HtmlElementView(viewType: _viewType);
}
