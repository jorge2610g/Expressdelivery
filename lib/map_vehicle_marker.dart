import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart' show Marker;
import 'package:latlong2/latlong.dart' show LatLng;

import 'map_vehicle_heading.dart';

/// Marcadores compactos del mapa (interruptor del panel:
/// app_settings.compact_map_markers_enabled). Apagado = diseño de siempre.
class CompactMapMarkers {
  CompactMapMarkers._();

  static final ValueNotifier<bool> enabled = ValueNotifier<bool>(false);

  /// Lee el interruptor del servidor (ya viene en la configuración pública).
  static Future<void> refresh(Future<Map<String, dynamic>> Function() load) async {
    try {
      final settings = await load();
      enabled.value = settings['compact_map_markers_enabled'] == true;
    } catch (_) {}
  }

  /// Tamaño del marcador compacto: el punto exacto es la punta del palito.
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
    return Column(
      mainAxisAlignment: MainAxisAlignment.end,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (tag != null)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            margin: const EdgeInsets.only(bottom: 2),
            decoration: BoxDecoration(
              color: const Color(0xFF16181D),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              tag!,
              maxLines: 1,
              style: const TextStyle(
                color: Colors.white,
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
        Container(width: 2, height: 12, color: const Color(0xFF16181D)),
        Container(
          width: 6,
          height: 6,
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            color: Color(0xFF16181D),
          ),
        ),
      ],
    );
  }
}

/// Marcador de un punto: compacto (con palito) si el interruptor está
/// encendido; si no, el widget de siempre con su tamaño de siempre.
Marker mapPointMarker({
  required LatLng point,
  required double width,
  required double height,
  required Widget classic,
  required Color color,
  String? label,
  IconData? icon,
  String? tag,
}) {
  if (!CompactMapMarkers.enabled.value) {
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
