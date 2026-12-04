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

/// Marcador de un punto. Con `stick: true` (solo recogida/destino dentro de un
/// viaje activo) es el círculo pequeño con palito que toca el suelo; sin
/// palito se usa el marcador `classic` de siempre.
Marker mapPointMarker({
  required LatLng point,
  required double width,
  required double height,
  required Widget classic,
  required Color color,
  String? label,
  IconData? icon,
  String? tag,
  bool stick = false,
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
                  size: Size(52, 52),
                  painter: _NavigationArrow(),
                )
              : type == 'unknown'
              ? const Icon(
                  Icons.location_on_rounded,
                  size: 34,
                  color: Color(0xFF0B57D0),
                )
              : Image.asset(
                  'assets/map_markers/$type.png',
                  width: 48,
                  height: 56,
                  fit: BoxFit.contain,
                  cacheWidth: 144,
                  filterQuality: FilterQuality.high,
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
enum MapVehicleKind { car, comfort, moto, motocar }

MapVehicleKind mapVehicleKind({String? vehicleType, String? category}) {
  final c = (category ?? '').toLowerCase();
  if (c == 'comfort' || c == 'xl') return MapVehicleKind.comfort;
  final t = expressMapVehicleType(vehicleType);
  if (t == 'motorcycle') return MapVehicleKind.moto;
  if (t == 'motocar') return MapVehicleKind.motocar;
  if (c == 'motorcycle' || c == 'motorcycle_comfort') return MapVehicleKind.moto;
  if (c == 'motocar') return MapVehicleKind.motocar;
  return MapVehicleKind.car;
}

/// Vehículo visto desde arriba (frente hacia arriba), sin palito. Colores:
/// auto plomo, confort gris azulado claro, moto azul Express.
class TopDownVehicle extends StatelessWidget {
  final MapVehicleKind kind;
  final double width;

  const TopDownVehicle({super.key, required this.kind, this.width = 28});

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final color = switch (kind) {
      MapVehicleKind.car => dark ? const Color(0xFFAAB3C0) : const Color(0xFF59616D),
      MapVehicleKind.comfort => dark ? const Color(0xFF9DB6D4) : const Color(0xFF8AA0B8),
      MapVehicleKind.moto => dark ? const Color(0xFF5F8DFF) : const Color(0xFF2F6BFF),
      MapVehicleKind.motocar => dark ? const Color(0xFF5F8DFF) : const Color(0xFF2F6BFF),
    };
    final halo = dark ? const Color(0xFF0F1115) : Colors.white;
    return CustomPaint(
      size: Size(width, width * 36 / 28),
      painter: _TopDownVehiclePainter(kind: kind, color: color, halo: halo),
    );
  }
}

class _TopDownVehiclePainter extends CustomPainter {
  final MapVehicleKind kind;
  final Color color;
  final Color halo;

  const _TopDownVehiclePainter({
    required this.kind,
    required this.color,
    required this.halo,
  });

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 28, size.height / 36);
    final fill = Paint()..color = color;
    final line = Paint()
      ..color = halo
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final glass = Paint()..color = const Color(0x8C0B0E14);
    final shadow = Paint()
      ..color = const Color(0x66000000)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2);
    void shape(Rect r, double radius) {
      final rr = RRect.fromRectAndRadius(r, Radius.circular(radius));
      canvas.drawRRect(rr.shift(const Offset(0, 1)), shadow);
      canvas.drawRRect(rr, fill);
      canvas.drawRRect(rr, line);
    }

    if (kind == MapVehicleKind.moto || kind == MapVehicleKind.motocar) {
      shape(const Rect.fromLTWH(12, 1, 4, 34), 2);
      shape(const Rect.fromLTWH(3, 8, 22, 3.6), 1.8);
      final body = Rect.fromCenter(center: const Offset(14, 20), width: 11.2, height: 14.4);
      canvas.drawOval(body.shift(const Offset(0, 1)), shadow);
      canvas.drawOval(body, fill);
      canvas.drawOval(body, line);
      canvas.drawCircle(const Offset(14, 17), 3.3, glass);
    } else {
      shape(const Rect.fromLTWH(3, 2, 22, 32), 9);
      final windshield = Path()
        ..moveTo(7.5, 12.5)
        ..cubicTo(7.5, 10.5, 9.5, 9.1, 14, 9.1)
        ..cubicTo(18.5, 9.1, 20.5, 10.5, 20.5, 12.5)
        ..lineTo(19.5, 15.5)
        ..lineTo(8.5, 15.5)
        ..close();
      canvas.drawPath(windshield, glass);
      canvas.drawRRect(
        RRect.fromRectAndRadius(const Rect.fromLTWH(8, 21, 12, 6), const Radius.circular(2.5)),
        Paint()..color = const Color(0x660B0E14),
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_TopDownVehiclePainter old) =>
      old.kind != kind || old.color != color || old.halo != halo;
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
  final w = 28.0 * scale.clamp(.7, 1.3);
  return Marker(
    point: point,
    width: 64,
    height: 72,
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

class _MeDot extends StatelessWidget {
  final double? headingDegrees;

  const _MeDot({required this.headingDegrees});

  @override
  Widget build(BuildContext context) {
    final h = headingDegrees;
    return Stack(
      alignment: Alignment.center,
      children: [
        if (h != null)
          AnimatedRotation(
            turns: h / 360,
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
