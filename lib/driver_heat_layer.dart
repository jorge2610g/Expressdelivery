import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

/// Zona del mapa de calor: centro e intensidad de 0 a 1. Nunca una cantidad.
typedef DriverHeatCell = ({double latitude, double longitude, double intensity});

/// Lee la respuesta de `my_driver_heat_glow_v1`.
List<DriverHeatCell> driverHeatCellsOf(Object? raw) {
  if (raw is! List) return const [];
  double? number(Object? value) =>
      value is num ? value.toDouble() : double.tryParse('$value');
  return [
    for (final row in raw.whereType<Map>())
      if ((
        number(row['latitude']),
        number(row['longitude']),
        number(row['intensity'])
      )
          case (final double lat, final double lng, final double i)
          when i > 0)
        (latitude: lat, longitude: lng, intensity: math.min(1.0, i)),
  ];
}

/// De verde a amarillo, naranja y rojo (maqueta: `generador/calor.py`).
const _ramp = <(double, int, int, int, int)>[
  (0, 52, 199, 89, 0),
  (.14, 52, 199, 89, 70),
  (.34, 250, 214, 30, 135),
  (.6, 251, 133, 22, 175),
  (.85, 229, 40, 35, 205),
  (1, 200, 20, 30, 220),
];

/// Color del mapa de calor para un nivel de 0 a 1, como (r, g, b, a).
(int, int, int, int) driverHeatColor(double level) {
  final t = level.clamp(0.0, 1.0);
  for (var i = 1; i < _ramp.length; i++) {
    final (b, rb, gb, bb, ab) = _ramp[i];
    if (t > b) continue;
    final (a, ra, ga, ba, aa) = _ramp[i - 1];
    final f = (t - a) / (b - a);
    int mix(int x, int y) => (x + (y - x) * f).round();
    return (mix(ra, rb), mix(ga, gb), mix(ba, bb), mix(aa, ab));
  }
  return (200, 20, 30, 220);
}

const double _sigma = .0021; // grados: unos 230 m
const double _reach = _sigma * 3;

/// Imagen del mapa de calor y las esquinas que ocupa.
typedef DriverHeatPicture = ({
  Uint8List pixels,
  int width,
  int height,
  LatLng northWest,
  LatLng southEast,
});

/// Suma una mancha difusa por zona; donde se juntan, el color sube.
DriverHeatPicture? paintDriverHeat(List<DriverHeatCell> cells) {
  if (cells.isEmpty) return null;
  final north = cells.map((c) => c.latitude).reduce(math.max) + _reach;
  final south = cells.map((c) => c.latitude).reduce(math.min) - _reach;
  final west = cells.map((c) => c.longitude).reduce(math.min) - _reach;
  final east = cells.map((c) => c.longitude).reduce(math.max) + _reach;
  final step = math.max(.0005, math.max(north - south, east - west) / 320);
  final width = ((east - west) / step).ceil();
  final height = ((north - south) / step).ceil();
  final field = Float64List(width * height);
  final radius = (_reach / step).ceil();
  for (final cell in cells) {
    final cx = (cell.longitude - west) / step;
    final cy = (north - cell.latitude) / step;
    for (var y = math.max(0, cy.floor() - radius);
        y < math.min(height, cy.floor() + radius + 1);
        y++) {
      for (var x = math.max(0, cx.floor() - radius);
          x < math.min(width, cx.floor() + radius + 1);
          x++) {
        final dx = (x + .5 - cx) * step / _sigma;
        final dy = (y + .5 - cy) * step / _sigma;
        field[y * width + x] +=
            cell.intensity * math.exp(-(dx * dx + dy * dy) / 2);
      }
    }
  }
  final pixels = Uint8List(width * height * 4);
  for (var i = 0; i < field.length; i++) {
    final (r, g, b, a) = driverHeatColor(field[i]);
    // Los píxeles van premultiplicados por la transparencia.
    pixels[i * 4] = r * a ~/ 255;
    pixels[i * 4 + 1] = g * a ~/ 255;
    pixels[i * 4 + 2] = b * a ~/ 255;
    pixels[i * 4 + 3] = a;
  }
  return (
    pixels: pixels,
    width: width,
    height: height,
    northWest: LatLng(north, west),
    southEast: LatLng(south, east),
  );
}

/// Colores que brillan donde hay más viajes. Sin números, etiquetas ni toques.
class DriverHeatLayer extends StatefulWidget {
  final List<DriverHeatCell> cells;
  const DriverHeatLayer({super.key, required this.cells});

  @override
  State<DriverHeatLayer> createState() => _DriverHeatLayerState();
}

class _DriverHeatLayerState extends State<DriverHeatLayer>
    with SingleTickerProviderStateMixin {
  // Late unas pocas veces al llegar datos nuevos y se queda quieto: así alumbra
  // sin gastar batería todo el turno.
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
    lowerBound: .7,
    value: 1,
  );
  ui.Image? _image;
  DriverHeatPicture? _picture;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_paint());
  }

  @override
  void didUpdateWidget(DriverHeatLayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.cells, widget.cells)) unawaited(_paint());
  }

  Future<void> _paint() async {
    final generation = ++_generation;
    final picture = paintDriverHeat(widget.cells);
    ui.Image? image;
    if (picture != null) {
      final done = Completer<ui.Image>();
      ui.decodeImageFromPixels(picture.pixels, picture.width, picture.height,
          ui.PixelFormat.rgba8888, done.complete);
      image = await done.future;
    }
    if (!mounted || generation != _generation) {
      image?.dispose();
      return;
    }
    final old = _image;
    setState(() {
      _image = image;
      _picture = picture;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => old?.dispose());
    if (image == null || MediaQuery.disableAnimationsOf(context)) return;
    try {
      for (var i = 0; i < 4; i++) {
        await _pulse.reverse().orCancel;
        await _pulse.forward().orCancel;
      }
    } on TickerCanceled {
      // Llegaron datos nuevos o se cerró la pantalla.
    }
  }

  @override
  void dispose() {
    _generation++;
    _pulse.dispose();
    _image?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final image = _image;
    final picture = _picture;
    if (image == null || picture == null) return const SizedBox.shrink();
    final camera = MapCamera.of(context);
    return MobileLayerTransformer(
      child: IgnorePointer(
        child: Stack(
          children: [
            Positioned.fromRect(
              rect: Rect.fromPoints(
                camera.getOffsetFromOrigin(picture.northWest),
                camera.getOffsetFromOrigin(picture.southEast),
              ),
              child: FadeTransition(
                opacity: _pulse,
                child: RawImage(
                  key: const ValueKey('driver-heat'),
                  image: image,
                  fit: BoxFit.fill,
                  filterQuality: FilterQuality.medium,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
