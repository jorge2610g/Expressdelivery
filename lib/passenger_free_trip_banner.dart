import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'core/supabase_client.dart';
import 'design/passenger_palette.dart';

/// Fondo de «Tu próximo viaje es gratis». Lo elige el panel por zona y entorno.
class FreeTripBackground {
  const FreeTripBackground(this.style, [this.imageUrl]);
  static const blue = FreeTripBackground('blue');

  final String style;
  final String? imageUrl;

  bool get christmas => style == 'christmas';
  bool get hasImage =>
      style == 'image' && (imageUrl ?? '').startsWith('https://');

  static FreeTripBackground fromJson(Object? raw) => raw is Map
      ? FreeTripBackground(
          raw['style']?.toString() ?? 'blue', raw['image_url']?.toString())
      : blue;

  /// Si no se puede leer, queda el azul de siempre.
  static Future<FreeTripBackground> load() async {
    try {
      return fromJson(await supabase.rpc('passenger_free_trip_background_v1'));
    } catch (_) {
      return blue;
    }
  }
}

/// Banner del beneficio «viaje gratis» ya ganado.
class PassengerFreeTripBanner extends StatelessWidget {
  final VoidCallback onTap;
  final FreeTripBackground background;
  const PassengerFreeTripBanner({
    super.key,
    required this.onTap,
    this.background = FreeTripBackground.blue,
  });

  @override
  Widget build(BuildContext context) {
    final decorated = background.christmas || background.hasImage;
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Material(
        color: PassengerPalette.blueDark,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: const ValueKey('passenger-home-free-trip'),
          onTap: onTap,
          child: Stack(
            children: [
              if (background.christmas) ...[
                const Positioned.fill(
                  child: _ChristmasBackdrop(key: ValueKey('free-trip-christmas')),
                ),
                Positioned(
                  right: 2,
                  bottom: 5,
                  width: 84,
                  height: 84,
                  child: Image.asset(
                    'assets/categorias/cat_rperson_navidad.webp',
                    fit: BoxFit.fitHeight,
                    alignment: Alignment.bottomLeft,
                    excludeFromSemantics: true,
                  ),
                ),
              ] else if (background.hasImage) ...[
                Positioned.fill(
                  child: Image.network(
                    background.imageUrl!,
                    key: const ValueKey('free-trip-image'),
                    fit: BoxFit.cover,
                    excludeFromSemantics: true,
                    errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                  ),
                ),
                // Para que el texto blanco se lea sobre cualquier foto.
                const Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [Color(0xCC0B3E91), Color(0x000B3E91)],
                      ),
                    ),
                  ),
                ),
              ],
              Container(
                constraints: BoxConstraints(minHeight: decorated ? 112 : 96),
                padding: decorated
                    ? EdgeInsets.fromLTRB(
                        16, 22, background.christmas ? 90 : 16, 14)
                    : const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              'Tu próximo viaje es gratis',
                              maxLines: 1,
                              style: TextStyle(
                                fontSize: decorated ? 16 : 17,
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                              ),
                            ),
                          ),
                          const SizedBox(height: 6),
                          const Text(
                            'Se aplica solo al pedir tu viaje',
                            style: TextStyle(
                                fontSize: 13, color: Color(0xFFDCE6FA)),
                          ),
                          const SizedBox(height: 6),
                          Container(
                            constraints: const BoxConstraints(minHeight: 30),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 5),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(15),
                            ),
                            child: const Text(
                              'Pedir viaje',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                color: PassengerPalette.blueDark,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (!decorated) ...[
                      const SizedBox(width: 14),
                      const CircleAvatar(
                        radius: 30,
                        backgroundColor: Color(0x24FFFFFF),
                        child: Icon(Icons.card_giftcard_rounded,
                            size: 30, color: Colors.white),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Noche azul con luces que parpadean, nieve y pinos (`FONDO_NAV` de la maqueta).
class _ChristmasBackdrop extends StatefulWidget {
  const _ChristmasBackdrop({super.key});

  @override
  State<_ChristmasBackdrop> createState() => _ChristmasBackdropState();
}

class _ChristmasBackdropState extends State<_ChristmasBackdrop>
    with SingleTickerProviderStateMixin {
  late final _blink = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1800));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _blink.stop();
    } else if (!_blink.isAnimating) {
      _blink.repeat();
    }
  }

  @override
  void dispose() {
    _blink.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: CustomPaint(painter: _ChristmasPainter(_blink)),
      );
}

class _ChristmasPainter extends CustomPainter {
  _ChristmasPainter(this.blink) : super(repaint: blink);
  final Animation<double> blink;

  static const _w = 354.0, _h = 112.0;
  static const _bulbs = [
    Color(0xFFFBBF24),
    Color(0xFFEF4444),
    Color(0xFF34D399),
    Colors.white,
  ];

  /// Encendida hasta el 45 %; baja a .35 entre el 55 % y el final.
  static double _glow(double t) => t < .55 ? 1 : 1 - (t - .55) / .45 * .65;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = math.max(size.width / _w, size.height / _h);
    canvas.save();
    canvas.translate(
        (size.width - _w * scale) / 2, (size.height - _h * scale) / 2);
    canvas.scale(scale);
    const rect = Rect.fromLTWH(0, 0, _w, _h);
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF0A2F73), Color(0xFF0B57D0)],
        ).createShader(rect),
    );
    for (var n = 0; n < 18; n++) {
      canvas.drawCircle(
        Offset(226 + (n * 47) % 126, 24 + (n * 37) % 74),
        1 + n % 3 * .7,
        Paint()..color = Colors.white.withValues(alpha: .35 + n % 3 * .2),
      );
    }
    _pine(canvas, 236, 98, .8);
    _pine(canvas, 338, 96, 1.1);
    canvas.drawPath(
      Path()
        ..moveTo(150, 112)
        ..quadraticBezierTo(190, 90, 250, 96)
        ..quadraticBezierTo(310, 102, 354, 92)
        ..lineTo(354, 112)
        ..close(),
      Paint()..color = const Color(0xFFE6EEFC),
    );
    canvas.drawPath(
      Path()
        ..moveTo(0, 112)
        ..quadraticBezierTo(60, 102, 150, 107)
        ..quadraticBezierTo(240, 112, 354, 101)
        ..lineTo(354, 112)
        ..close(),
      Paint()..color = Colors.white,
    );
    final wire = Paint()
      ..color = const Color(0xFF1E3A6E)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    final cable = Path()..moveTo(0, 4);
    for (var n = 0; n < 5; n++) {
      cable.quadraticBezierTo(44 + 88.0 * n, 18, 88 + 88.0 * n, 4);
    }
    canvas.drawPath(cable, wire);
    for (var n = 0; 12 + 22 * n < _w; n++) {
      final x = 12 + 22.0 * n;
      final y = 4 + 7 * math.sin(math.pi * x / 88).abs();
      canvas.drawLine(Offset(x, y), Offset(x, y + 4), wire);
      canvas.drawCircle(
        Offset(x, y + 6.5),
        3.4,
        Paint()
          ..color = _bulbs[n % 4]
              .withValues(alpha: _glow((blink.value + n % 2 * .5) % 1)),
      );
    }
    canvas.restore();
  }

  void _pine(Canvas canvas, double x, double y, double k) {
    canvas.save();
    canvas.translate(x, y);
    canvas.scale(k);
    canvas.drawPath(
      Path()
        ..moveTo(0, -34)
        ..lineTo(11, -16)
        ..lineTo(5, -16)
        ..lineTo(15, 0)
        ..lineTo(-15, 0)
        ..lineTo(-5, -16)
        ..lineTo(-11, -16)
        ..close(),
      Paint()..color = const Color(0xFF14532D),
    );
    canvas.drawPath(
      Path()
        ..moveTo(0, -34)
        ..lineTo(5, -26)
        ..quadraticBezierTo(0, -22, -5, -26)
        ..close(),
      Paint()..color = Colors.white,
    );
    canvas.drawRect(const Rect.fromLTWH(-2.5, 0, 5, 6),
        Paint()..color = const Color(0xFF5B3A1E));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ChristmasPainter old) => old.blink != blink;
}
