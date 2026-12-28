import 'dart:async';

import 'package:flutter/material.dart';

import 'design/passenger_palette.dart';
import 'passenger_category_art.dart';
import 'splash_start_stub.dart'
    if (dart.library.js_interop) 'splash_start_web.dart' as web;

/// Segundos que el arranque ya lleva dibujado en la página web; 0 si no hay.
double _alreadyDrawn() => web.startupSplashSeconds() ?? 0;

/// Quiénes esperan todavía al abrir la web. El arranque de la página se queda
/// encima, sin saltos ni repetirse, hasta que no queda ninguno.
int _waiting = 0;

void _hold() => _waiting++;

void _release() {
  _waiting--;
  // Tras el cuadro: otra pantalla de carga pudo tomar el relevo.
  WidgetsBinding.instance.addPostFrameCallback((_) {
    if (_waiting == 0) web.endStartupSplash();
  });
}

class ExpressLaunchGate extends StatefulWidget {
  final Widget child;
  final Duration minimumDuration;

  const ExpressLaunchGate({
    super.key,
    required this.child,
    // Lo que tarda el logo en dibujarse completo.
    this.minimumDuration = const Duration(milliseconds: 1450),
  });

  @override
  State<ExpressLaunchGate> createState() => _ExpressLaunchGateState();
}

class _ExpressLaunchGateState extends State<ExpressLaunchGate> {
  Timer? timer;
  bool ready = false;

  @override
  void initState() {
    super.initState();
    _hold();
    final drawn = Duration(milliseconds: (_alreadyDrawn() * 1000).round());
    final left = widget.minimumDuration - drawn;
    timer = Timer(left.isNegative ? Duration.zero : left, () {
      if (!mounted) return;
      setState(() => ready = true);
      _release();
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    if (!ready) _release();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        widget.child,
        IgnorePointer(
          ignoring: ready,
          child: AnimatedOpacity(
            opacity: ready ? 0 : 1,
            duration: const Duration(milliseconds: 320),
            curve: Curves.easeOut,
            child: const ExpressSplashPage(waiting: false),
          ),
        ),
      ],
    );
  }
}

/// Trazado del logo de Express (arranque.py, viewBox 84 146 326 220).
const String expressLogoPathData =
    'M 196 168 L 196 183 214 183 C 259 183, 273 192, 301 239 C 324 278, 335 288, 354 290 C 363 291, 365 292, 368 297 C 370 302, 368 307, 363 310 C 361 312, 357 312, 321 312 L 282 312 278 309 C 274 304, 274 298, 278 294 L 281 291 261 291 L 242 291 238 288 C 234 283, 234 278, 238 273 L 240 270 218 270 L 196 270 196 314 L 196 358 298 358 L 401 358 401 256 L 401 154 298 154 L 196 154 196 168 M 95 207 C 92 210, 93 212, 96 214 C 98 216, 99 216, 160 216 C 229 216, 227 216, 227 210 C 227 205, 229 205, 160 205 L 96 205 95 207 M 134 239 C 132 241, 131 244, 134 246 C 135 248, 141 248, 196 248 C 236 248, 257 248, 258 247 C 261 246, 261 241, 258 239 C 256 237, 248 237, 196 237 C 137 237, 136 237, 134 239';

/// Convierte el trazado (solo M, L y C absolutas) en un [Path] de Flutter.
Path expressLogoPath() {
  final tokens = RegExp(r'[MLC]|-?\d+(\.\d+)?')
      .allMatches(expressLogoPathData)
      .map((m) => m.group(0)!)
      .toList();
  final path = Path();
  var i = 0;
  var cmd = 'M';
  double n() => double.parse(tokens[i++]);
  while (i < tokens.length) {
    if (RegExp(r'[MLC]').hasMatch(tokens[i])) cmd = tokens[i++];
    if (cmd == 'M') {
      path.moveTo(n(), n());
      cmd = 'L';
    } else if (cmd == 'L') {
      path.lineTo(n(), n());
    } else {
      path.cubicTo(n(), n(), n(), n(), n(), n());
    }
  }
  return path;
}

/// Pinta el logo: la línea lo traza (progreso 0 a 1) y luego se rellena.
class ExpressLogoPainter extends CustomPainter {
  final double draw;
  final double fill;
  final Color color;
  final Path _path = expressLogoPath();

  ExpressLogoPainter({
    required this.draw,
    required this.fill,
    this.color = PassengerPalette.blue,
  });

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 326);
    canvas.translate(-84, -146);
    if (fill > 0) {
      canvas.drawPath(
        _path,
        Paint()
          ..color = color.withValues(alpha: fill.clamp(0.0, 1.0))
          ..style = PaintingStyle.fill,
      );
    }
    if (draw > 0) {
      final line = Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4;
      for (final metric in _path.computeMetrics()) {
        canvas.drawPath(metric.extractPath(0, metric.length * draw.clamp(0.0, 1.0)), line);
      }
    }
  }

  @override
  bool shouldRepaint(ExpressLogoPainter old) =>
      old.draw != draw || old.fill != fill || old.color != color;
}

/// Nieve suave de Navidad (16 copos que caen sin parar).
class _SnowPainter extends CustomPainter {
  final double t;
  _SnowPainter(this.t);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = PassengerPalette.blueBorder;
    for (var i = 0; i < 16; i++) {
      final x = ((i * 61 + 17) % 360) / 360 * size.width;
      final phase = ((i * .37) % 2.6) / 2.6;
      final y = -40 + ((t + phase) % 1) * (size.height + 60);
      canvas.drawCircle(Offset(x, y), (5 + i % 4 * 2) / 2, paint);
    }
  }

  @override
  bool shouldRepaint(_SnowPainter old) => old.t != t;
}

/// Arranque «Logo que se dibuja» (maqueta 4.24 punto 2). Traza el logo en 1 s,
/// lo rellena de 0,9 a 1,25 s y sube el nombre de 1,1 a 1,45 s. Después se
/// queda con el logo dibujado mientras la app carga; el desvanecimiento lo
/// hace quien lo muestra (ExpressLaunchGate o la pantalla que lo reemplaza).
class ExpressSplashPage extends StatefulWidget {
  /// Solo para pruebas: fecha usada para decidir si es Navidad.
  final DateTime? now;

  /// false si solo es el fondo de otra cosa: no retiene el arranque de la web.
  final bool waiting;

  const ExpressSplashPage({super.key, this.now, this.waiting = true});

  @override
  State<ExpressSplashPage> createState() => _ExpressSplashPageState();
}

class _ExpressSplashPageState extends State<ExpressSplashPage>
    with TickerProviderStateMixin {
  static const _total = Duration(milliseconds: 1450);
  late final AnimationController controller;
  late final AnimationController snow;
  bool _reduced = false;

  @override
  void initState() {
    super.initState();
    if (widget.waiting) _hold();
    final drawn = _alreadyDrawn();
    controller = AnimationController(
      vsync: this,
      duration: _total,
      value: (drawn * 1000 / _total.inMilliseconds).clamp(0.0, 1.0),
    );
    snow = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2600),
      value: drawn / 2.6 % 1,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduced = MediaQuery.disableAnimationsOf(context);
    if (reduced) {
      // Sin movimiento: el logo ya dibujado, solo se desvanece al salir.
      controller.value = 1;
      snow.stop();
    } else {
      if (!controller.isAnimating && controller.value < 1) controller.forward();
      if (_xmas && !snow.isAnimating) snow.repeat();
    }
    _reduced = reduced;
  }

  bool get _xmas => passengerChristmasSeason(widget.now ?? DateTime.now());

  @override
  void dispose() {
    controller.dispose();
    snow.dispose();
    if (widget.waiting) _release();
    super.dispose();
  }

  // Progreso (0 a 1) de un tramo dado en segundos de la línea de tiempo.
  double _span(double a, double b, [Curve curve = Curves.linear]) {
    final t = controller.value * _total.inMilliseconds / 1000;
    return curve.transform(((t - a) / (b - a)).clamp(0.0, 1.0));
  }

  @override
  Widget build(BuildContext context) {
    final xmas = _xmas;
    return Material(
      color: Colors.white,
      child: LayoutBuilder(
        builder: (context, box) {
          final w = (box.maxWidth * .46).clamp(120.0, 170.0);
          final h = w * 220 / 326;
          return Stack(
            fit: StackFit.expand,
            children: [
              if (xmas && !_reduced)
                AnimatedBuilder(
                  animation: snow,
                  builder: (_, __) => CustomPaint(painter: _SnowPainter(snow.value)),
                ),
              Center(
                child: AnimatedBuilder(
                  animation: controller,
                  builder: (_, __) {
                    final up = _span(1.1, 1.45, Curves.easeOut);
                    final hat = _span(1.05, 1.6, Curves.easeOutBack);
                    return Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          width: w,
                          height: h,
                          child: Stack(
                            clipBehavior: Clip.none,
                            children: [
                              Positioned.fill(
                                child: CustomPaint(
                                  key: const ValueKey('logo-arranque'),
                                  painter: ExpressLogoPainter(
                                    draw: _span(0, 1, Curves.easeInOut),
                                    fill: _span(.9, 1.25),
                                  ),
                                ),
                              ),
                              if (xmas)
                                Positioned(
                                  left: w * .51,
                                  top: -w * .39 - (1 - hat) * 120,
                                  width: w * .67,
                                  height: w * .52,
                                  child: Opacity(
                                    opacity: _reduced ? 1 : hat.clamp(0.0, 1.0),
                                    child: Transform.rotate(
                                      angle: 12 * 3.14159265 / 180,
                                      child: Image.asset(
                                        'assets/arranque/gorro.webp',
                                        key: const ValueKey('gorro-arranque'),
                                        fit: BoxFit.contain,
                                        excludeFromSemantics: true,
                                        errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 18),
                        Opacity(
                          opacity: up,
                          child: Transform.translate(
                            offset: Offset(0, 12 * (1 - up)),
                            child: const Text(
                              'Express',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: PassengerPalette.ink,
                                fontSize: 34,
                                height: 1,
                                fontWeight: FontWeight.w900,
                                letterSpacing: -1,
                              ),
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
