import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart' show Marker;
import 'package:latlong2/latlong.dart' show LatLng;

import 'map_vehicle_heading.dart';

/// Medidas de los marcadores compactos del mapa: círculo pequeño con palito;
/// el punto exacto es la punta del palito. Siempre activos (sin interruptor).
class CompactMapMarkers {
  CompactMapMarkers._();

  static const double pinWidth = 56;
  static const double pinHeight = 50;
}

/// Círculo pequeño + palito que toca el suelo. Usar con
/// `Marker(alignment: Alignment.topCenter, width: pinWidth, height: pinHeight)`.
class CompactMapPin extends StatelessWidget {
  final Color color;
  final String? label;
  final IconData? icon;
  final String? tag;

  const CompactMapPin({
    super.key,
    required this.color,
    this.label,
    this.icon,
    this.tag,
  });

  @override
  Widget build(BuildContext context) {
    // Modo oscuro: palito, base y etiqueta en blanco para que se vean sobre el mapa.
    final dark = Theme.of(context).brightness == Brightness.dark;
    final line = dark ? Colors.white : const Color(0xFF16181D);
    final tagText = dark ? const Color(0xFF16181D) : Colors.white;
    return Column(
      mainAxisAlignment: MainAxisAlignment.end,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (tag != null)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            margin: const EdgeInsets.only(bottom: 2),
            decoration: BoxDecoration(
              color: line,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              tag!,
              maxLines: 1,
              style: TextStyle(
                color: tagText,
                fontSize: 10,
                fontWeight: FontWeight.w800,
                height: 1.1,
              ),
            ),
          ),
        Container(
          width: 20,
          height: 20,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: color,
            border: Border.all(color: Colors.white, width: 2),
            boxShadow: const [
              BoxShadow(color: Color(0x66000000), blurRadius: 3, offset: Offset(0, 1)),
            ],
          ),
          child: icon != null
              ? Icon(icon, size: 11, color: Colors.white)
              : Text(
                  label ?? '',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.w900,
                    height: 1,
                  ),
                ),
        ),
        Container(width: 2, height: 12, color: line),
        Container(
          width: 6,
          height: 6,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: line,
          ),
        ),
      ],
    );
  }
}

/// Marcador de un punto de referencia (recogida A, destino B). Por defecto es
/// el círculo pequeño con palito que toca el suelo; `stick: false` usa el
/// marcador `classic`. La ubicación de la persona y los vehículos nunca llevan
/// palito (punto azul y silueta del vehículo).
Marker mapPointMarker({
  required LatLng point,
  required double width,
  required double height,
  required Widget classic,
  required Color color,
  String? label,
  IconData? icon,
  String? tag,
  bool stick = true,
}) {
  if (!stick) {
    return Marker(point: point, width: width, height: height, child: classic);
  }
  return Marker(
    point: point,
    width: CompactMapMarkers.pinWidth,
    height: CompactMapMarkers.pinHeight,
    alignment: Alignment.topCenter,
    child: CompactMapPin(color: color, label: label, icon: icon, tag: tag),
  );
}

IconData compactVehicleIcon(String type) => switch (type) {
      'motorcycle' => Icons.two_wheeler_rounded,
      'motocar' => Icons.electric_rickshaw_rounded,
      _ => Icons.directions_car_rounded,
    };


/// Shared marker for passenger and driver. Artwork points north; rotation stays
/// map-relative so panning/rotating the map does not change geographic heading.
class ExpressMapVehicleMarker extends StatefulWidget {
  final String vehicleType;
  final double? headingDegrees;
  final LatLng? position;
  final bool navigating;
  final double scale;

  const ExpressMapVehicleMarker({
    super.key,
    required this.vehicleType,
    this.headingDegrees,
    this.position,
    this.navigating = false,
    this.scale = 1,
  });

  @override
  State<ExpressMapVehicleMarker> createState() =>
      _ExpressMapVehicleMarkerState();
}

class _ExpressMapVehicleMarkerState extends State<ExpressMapVehicleMarker> {
  final _course = MapVehicleHeading();
  double _angle = 0;

  void _updateCourse() {
    final point = widget.position;
    final raw = widget.headingDegrees;
    final heading = point == null
        ? (raw != null && raw.isFinite && raw >= 0 && raw < 360 ? raw : 0.0)
        : _course.update(point, reportedDegrees: raw);
    _angle = MapVehicleHeading.shortestTurn(_angle, heading);
  }

  @override
  void initState() {
    super.initState();
    _updateCourse();
  }

  @override
  void didUpdateWidget(ExpressMapVehicleMarker oldWidget) {
    super.didUpdateWidget(oldWidget);
    _updateCourse();
  }

  @override
  Widget build(BuildContext context) {
    final type = expressMapVehicleType(widget.vehicleType);
    final label = switch (type) {
      'motorcycle' => 'Moto',
      'motocar' => 'Motocar',
      'car' => 'Auto',
      _ => 'Vehículo',
    };
    return Semantics(
      label: widget.navigating ? '$label en viaje' : label,
      image: true,
      child: Transform.scale(
        scale: widget.scale,
        child: TweenAnimationBuilder<double>(
          tween: Tween<double>(begin: _angle, end: _angle),
          duration: const Duration(milliseconds: 450),
          curve: Curves.easeOutCubic,
          builder: (context, angle, child) =>
              Transform.rotate(angle: angle * math.pi / 180, child: child),
          child: widget.navigating
              ? const CustomPaint(
                  size: Size(30, 30),
                  painter: _NavigationArrow(),
                )
              : type == 'unknown'
              ? const Icon(
                  Icons.location_on_rounded,
                  size: 34,
                  color: Color(0xFF0B57D0),
                )
              : TopDownVehicle(
                  kind: mapVehicleKind(vehicleType: type),
                  width: 18,
                ),
        ),
      ),
    );
  }
}

class _NavigationArrow extends CustomPainter {
  const _NavigationArrow();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 52, size.height / 52);
    canvas.drawCircle(
      const Offset(26, 26),
      24,
      Paint()..color = const Color(0x220B57D0),
    );
    final arrow = Path()
      ..moveTo(26, 5)
      ..quadraticBezierTo(27, 5, 28, 8)
      ..lineTo(43, 43)
      ..quadraticBezierTo(44, 47, 40, 45)
      ..lineTo(26, 36)
      ..lineTo(12, 45)
      ..quadraticBezierTo(8, 47, 9, 43)
      ..lineTo(24, 8)
      ..quadraticBezierTo(25, 5, 26, 5)
      ..close();
    canvas.drawShadow(arrow, const Color(0xAA001E4A), 4, false);
    canvas.drawPath(
      arrow,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.drawPath(
      arrow,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF24B6FF), Color(0xFF0753D9)],
        ).createShader(const Rect.fromLTWH(8, 5, 36, 42)),
    );
    canvas.drawPath(
      Path()
        ..moveTo(26, 8)
        ..lineTo(26, 36)
        ..lineTo(40, 45)
        ..close(),
      Paint()..color = const Color(0x55002D8F),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_NavigationArrow oldDelegate) => false;
}


/// Servicio que decide la silueta y el color del vehículo en el mapa.
enum MapVehicleKind { car, comfort, moto, motoPlus, motocar }

MapVehicleKind mapVehicleKind({String? vehicleType, String? category}) {
  final c = (category ?? '').toLowerCase();
  if (c == 'comfort' || c == 'xl') return MapVehicleKind.comfort;
  final t = expressMapVehicleType(vehicleType);
  if (t == 'motorcycle') {
    return c == 'motorcycle_comfort' ? MapVehicleKind.motoPlus : MapVehicleKind.moto;
  }
  if (t == 'motocar') return MapVehicleKind.motocar;
  if (c == 'motorcycle_comfort') return MapVehicleKind.motoPlus;
  if (c == 'motorcycle') return MapVehicleKind.moto;
  if (c == 'motocar') return MapVehicleKind.motocar;
  return MapVehicleKind.car;
}

/// Vehículo 3D visto desde arriba (frente hacia arriba), sin palito. Auto
/// plomo, confort perla azulada y moto azul Express.
class TopDownVehicle extends StatelessWidget {
  final MapVehicleKind kind;
  final double width;

  const TopDownVehicle({super.key, required this.kind, this.width = 44});

  static String assetFor(MapVehicleKind kind) => switch (kind) {
        MapVehicleKind.car => 'assets/map_markers/car_standard.png',
        MapVehicleKind.comfort => 'assets/map_markers/car_comfort.png',
        MapVehicleKind.moto => 'assets/map_markers/moto_map.png',
        // Moto Plus se ve igual que la moto por ahora (sin sombrilla).
        MapVehicleKind.motoPlus => 'assets/map_markers/moto_map.png',
        MapVehicleKind.motocar => 'assets/map_markers/motocar_map.png',
      };

  /// Alto visible del dibujo dentro de su imagen (0 a 1). Se usa para que
  /// auto, moto y motocar se vean del mismo largo con el mismo `width`.
  static double visibleHeightRatio(MapVehicleKind kind) => switch (kind) {
        MapVehicleKind.car || MapVehicleKind.comfort => 0.917,
        MapVehicleKind.moto || MapVehicleKind.motoPlus => 0.972,
        MapVehicleKind.motocar => 0.948,
      };

  @override
  Widget build(BuildContext context) {
    final fit = 0.95 / visibleHeightRatio(kind);
    return Image.asset(
      assetFor(kind),
      width: width * fit,
      height: width * fit * 1.5,
      fit: BoxFit.contain,
      cacheWidth: 192,
      filterQuality: FilterQuality.high,
      gaplessPlayback: true,
    );
  }
}

/// Marcador de un vehículo: silueta que gira según su rumbo, con minutos
/// opcionales encima. Se centra sobre el punto.
Marker mapVehicleMarker({
  required LatLng point,
  required MapVehicleKind kind,
  double? headingDegrees,
  String? tag,
  double scale = 1,
  Key? key,
}) {
  // Tamaño parecido al punto azul de «tu ubicación» (18): no tapa la cuadra.
  final w = 18.0 * scale.clamp(.75, 1.2);
  return Marker(
    point: point,
    width: 88,
    height: 100,
    child: _TopDownVehicleMarker(
      key: key,
      kind: kind,
      position: point,
      headingDegrees: headingDegrees,
      tag: tag,
      width: w,
    ),
  );
}

class _TopDownVehicleMarker extends StatefulWidget {
  final MapVehicleKind kind;
  final LatLng position;
  final double? headingDegrees;
  final String? tag;
  final double width;

  const _TopDownVehicleMarker({
    super.key,
    required this.kind,
    required this.position,
    required this.headingDegrees,
    required this.tag,
    required this.width,
  });

  @override
  State<_TopDownVehicleMarker> createState() => _TopDownVehicleMarkerState();
}

class _TopDownVehicleMarkerState extends State<_TopDownVehicleMarker> {
  final _course = MapVehicleHeading();
  double _angle = 0;

  void _update() {
    final raw = widget.headingDegrees;
    final heading = _course.update(widget.position, reportedDegrees: raw);
    _angle = MapVehicleHeading.shortestTurn(_angle, heading);
  }

  @override
  void initState() {
    super.initState();
    _update();
  }

  @override
  void didUpdateWidget(_TopDownVehicleMarker old) {
    super.didUpdateWidget(old);
    _update();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final tag = widget.tag;
    return Stack(
      alignment: Alignment.center,
      clipBehavior: Clip.none,
      children: [
        TweenAnimationBuilder<double>(
          tween: Tween<double>(begin: _angle, end: _angle),
          duration: const Duration(milliseconds: 450),
          curve: Curves.easeOutCubic,
          builder: (context, angle, child) =>
              Transform.rotate(angle: angle * math.pi / 180, child: child),
          child: TopDownVehicle(kind: widget.kind, width: widget.width),
        ),
        if (tag != null)
          Positioned(
            top: 0,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: dark ? Colors.white : const Color(0xFF16181D),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                tag,
                maxLines: 1,
                style: TextStyle(
                  color: dark ? const Color(0xFF16181D) : Colors.white,
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  height: 1.1,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Tú: punto azul con franja que apunta hacia donde mira el teléfono. Sin
/// rumbo (`headingDegrees == null`) se ve solo el punto.
Marker mapMeDotMarker({required LatLng point, double? headingDegrees}) {
  return Marker(
    point: point,
    width: 80,
    height: 80,
    child: IgnorePointer(child: _MeDot(headingDegrees: headingDegrees)),
  );
}

class _MeDot extends StatefulWidget {
  final double? headingDegrees;

  const _MeDot({required this.headingDegrees});

  @override
  State<_MeDot> createState() => _MeDotState();
}

class _MeDotState extends State<_MeDot> {
  late double _unwrapped = widget.headingDegrees ?? 0;

  @override
  void didUpdateWidget(_MeDot old) {
    super.didUpdateWidget(old);
    final h = widget.headingDegrees;
    // Gira por el camino más corto: 359° -> 1° no da la vuelta larga.
    if (h != null) _unwrapped = MapVehicleHeading.shortestTurn(_unwrapped, h);
  }

  @override
  Widget build(BuildContext context) {
    final h = widget.headingDegrees;
    return Stack(
      alignment: Alignment.center,
      children: [
        if (h != null)
          AnimatedRotation(
            turns: _unwrapped / 360,
            duration: const Duration(milliseconds: 250),
            child: const CustomPaint(size: Size(80, 80), painter: _ConePainter()),
          ),
        Container(
          width: 18,
          height: 18,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: const Color(0xFF2F6BFF),
            border: Border.all(color: Colors.white, width: 3),
            boxShadow: const [
              BoxShadow(color: Color(0x66000000), blurRadius: 5, offset: Offset(0, 2)),
            ],
          ),
        ),
      ],
    );
  }
}

class _ConePainter extends CustomPainter {
  const _ConePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final path = Path()
      ..moveTo(c.dx, c.dy)
      ..lineTo(c.dx - 24, 2)
      ..quadraticBezierTo(c.dx, -4, c.dx + 24, 2)
      ..close();
    canvas.drawPath(
      path,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          colors: [Color(0xA62F6BFF), Color(0x002F6BFF)],
        ).createShader(Rect.fromLTWH(0, 0, size.width, size.height / 2)),
    );
  }

  @override
  bool shouldRepaint(_ConePainter old) => false;
}

/// Ícono de un punto de interés grande (destino o recogida): cuadro azul
/// Express con borde blanco y palito, legible en mapa claro y oscuro.
class SquarePointPin extends StatelessWidget {
  const SquarePointPin({super.key, required this.icon, required this.dark});

  final IconData icon;
  final bool dark;

  static const Color _blue = Color(0xFF0B57D0);

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: _blue,
            borderRadius: BorderRadius.circular(13),
            border: Border.all(color: Colors.white, width: 3),
            boxShadow: const [
              BoxShadow(color: Color(0x55000000), blurRadius: 8, offset: Offset(0, 4)),
            ],
          ),
          child: Icon(icon, size: 26, color: Colors.white),
        ),
        Container(
          width: 3,
          height: 22,
          decoration: const BoxDecoration(
            color: _blue,
            boxShadow: [BoxShadow(color: Colors.white, spreadRadius: 1)],
          ),
        ),
      ],
    );
  }
}
