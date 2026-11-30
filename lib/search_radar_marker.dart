import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'map_vehicle_marker.dart';

/// Conductor al que se le está ofreciendo el viaje: la moto con un radar
/// alrededor y la burbuja «Pensando…» arriba, como si estuviera decidiendo.
class SearchRadarMarker extends StatefulWidget {
  final String vehicleType;
  final double? headingDegrees;

  const SearchRadarMarker({
    super.key,
    required this.vehicleType,
    this.headingDegrees,
  });

  @override
  State<SearchRadarMarker> createState() => _SearchRadarMarkerState();
}

class _SearchRadarMarkerState extends State<SearchRadarMarker>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        return Stack(
          alignment: Alignment.center,
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: CustomPaint(painter: _RadarPainter(_controller.value)),
            ),
            ExpressMapVehicleMarker(
              vehicleType: widget.vehicleType,
              headingDegrees: widget.headingDegrees,
              scale: 1.15,
            ),
            Positioned(
              top: 0,
              child: _ThinkingBubble(phase: _controller.value),
            ),
          ],
        );
      },
    );
  }
}

class _RadarPainter extends CustomPainter {
  final double t;
  const _RadarPainter(this.t);

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final maxRadius = math.min(size.width, size.height) / 2 - 18;
    const blue = Color(0xFF2E6BFF);
    for (var i = 0; i < 3; i++) {
      final p = (t + i / 3) % 1.0;
      final radius = 14 + (maxRadius - 14) * p;
      final alpha = (1 - p) * .26;
      canvas.drawCircle(
        center,
        radius,
        Paint()..color = blue.withValues(alpha: alpha * .6),
      );
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4
          ..color = blue.withValues(alpha: alpha + .08),
      );
    }
    final rect = Rect.fromCircle(center: center, radius: maxRadius);
    final angle = t * 2 * math.pi;
    canvas.drawArc(
      rect,
      angle - 1.0,
      1.0,
      true,
      Paint()
        ..shader = SweepGradient(
          startAngle: angle - 1.0,
          endAngle: angle,
          colors: const [Color(0x002E6BFF), Color(0x442E6BFF)],
          transform: const GradientRotation(0),
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_RadarPainter old) => old.t != t;
}

class _ThinkingBubble extends StatelessWidget {
  final double phase;
  const _ThinkingBubble({required this.phase});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(99),
        boxShadow: const [
          BoxShadow(blurRadius: 8, color: Color(0x33000000)),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < 3; i++)
            Container(
              width: 6,
              height: 6,
              margin: const EdgeInsets.only(right: 3),
              decoration: BoxDecoration(
                color: const Color(0xFF2E6BFF).withValues(
                  alpha: .25 + .75 * ((math.sin((phase * 3 - i * .45) * math.pi * 2) + 1) / 2),
                ),
                shape: BoxShape.circle,
              ),
            ),
          const Text(
            'Pensando…',
            key: ValueKey('search-radar-thinking'),
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: Color(0xFF101828),
            ),
          ),
        ],
      ),
    );
  }
}
