import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

const driverNavigationTourSeenKey = 'driver_navigation_tour_seen_v1';

const _blue = Color(0xFF0B57D0);

/// Ya se mostró en este teléfono (guardado por dispositivo, no por cuenta).
Future<bool> driverNavigationTourSeen() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(driverNavigationTourSeenKey) == true;
  } catch (_) {
    // Si no se puede leer, no se molesta al conductor con la guía.
    return true;
  }
}

Future<void> markDriverNavigationTourSeen() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(driverNavigationTourSeenKey, true);
  } catch (_) {}
}

class DriverNavigationTourStep {
  final String title;
  final String text;
  const DriverNavigationTourStep(this.title, this.text);
}

const driverNavigationTourSteps = <DriverNavigationTourStep>[
  DriverNavigationTourStep(
    'Toca Navegar',
    'Te guía paso a paso hasta el punto de recogida o de destino.',
  ),
  DriverNavigationTourStep(
    'Sigue la flecha de arriba',
    'Ahí ves hacia dónde girar y a cuántos metros.',
  ),
  DriverNavigationTourStep(
    'Voz de la ruta',
    'Te avisa cada giro hablando. Toca el parlante para silenciarla.',
  ),
  DriverNavigationTourStep(
    'Mira toda la ruta',
    'El botón de ruta muestra el recorrido completo. La mira te devuelve a tu posición.',
  ),
  DriverNavigationTourStep(
    'Si te desvías, no pasa nada',
    'La ruta se recalcula sola. Toca Salir para cerrar la navegación.',
  ),
  DriverNavigationTourStep(
    'Al llegar',
    'Verás Llegaste en verde y la navegación se cierra. Para el siguiente tramo, toca Navegar otra vez.',
  ),
];

/// Guía interactiva de seis pasos sobre el mapa del conductor.
/// [navButtonRect] devuelve la posición global del botón real «Navegar»
/// (null si no está a la vista; entonces se dibuja una referencia).
class DriverNavigationTour extends StatefulWidget {
  final Rect? Function() navButtonRect;
  final VoidCallback onFinish;
  const DriverNavigationTour({
    super.key,
    required this.navButtonRect,
    required this.onFinish,
  });

  @override
  State<DriverNavigationTour> createState() => _DriverNavigationTourState();
}

class _DriverNavigationTourState extends State<DriverNavigationTour> {
  int _step = 0;
  Rect? _navRect;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
  }

  void _measure() {
    if (!mounted) return;
    final box = context.findRenderObject();
    final global = widget.navButtonRect();
    if (box is RenderBox && box.hasSize && global != null) {
      final topLeft = box.globalToLocal(global.topLeft);
      setState(() => _navRect = topLeft & global.size);
    }
  }

  void _next() {
    if (_step >= driverNavigationTourSteps.length - 1) {
      widget.onFinish();
    } else {
      setState(() => _step++);
    }
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final size = media.size;
    final top = media.padding.top + 8;
    final bottom = media.padding.bottom;
    final nav = _navRect ??
        Rect.fromLTWH(14, size.height * .55, 134, 44);
    final voice = Rect.fromLTWH(14, nav.top - 2, 48, 48);
    final right = Rect.fromLTWH(size.width - 62, nav.top - 60, 48, 106);
    final banner = Rect.fromLTWH(10, top, size.width - 20, 84);
    final exit = Rect.fromLTWH(16, size.height - bottom - 74, (size.width - 42) / 2, 54);

    final Rect spot;
    switch (_step) {
      case 0:
        spot = nav.inflate(2);
        break;
      case 1:
      case 5:
        spot = banner.inflate(2);
        break;
      case 2:
        spot = voice.inflate(4);
        break;
      case 3:
        spot = right.inflate(4);
        break;
      default:
        spot = exit.inflate(2);
    }
    final last = _step == driverNavigationTourSteps.length - 1;
    final arrived = _step == 5;
    final info = driverNavigationTourSteps[_step];
    // Debajo si cabe; si no, arriba (la burbuja mide unos 230 px).
    final bubbleAbove = spot.bottom + 14 + 240 > size.height;
    const bubbleWidth = 330.0;
    final bubbleW = bubbleWidth.clamp(0, size.width - 24).toDouble();
    final bubbleLeft = (size.width - bubbleW) / 2;
    final arrowCenter =
        (spot.center.dx - bubbleLeft).clamp(28.0, bubbleW - 28).toDouble();

    return Stack(
      children: [
        // Referencias dibujadas para los pasos 2 a 6.
        if (_step >= 1) ...[
          Positioned.fromRect(
            rect: banner,
            child: Container(
              decoration: BoxDecoration(
                color: arrived ? const Color(0xFF12805C) : Colors.black,
                borderRadius: BorderRadius.circular(14),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Row(
                children: [
                  Icon(
                    arrived ? Icons.flag_rounded : Icons.turn_right_rounded,
                    color: Colors.white,
                    size: 44,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          arrived ? 'Llegaste' : 'Gira a la derecha',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          arrived ? 'Estás en el destino' : '120 m',
                          style: const TextStyle(color: Colors.white, fontSize: 16),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (_step == 4)
            Positioned(
              left: 10,
              top: banner.bottom + 8,
              child: Material(
                color: const Color(0xFFB45309),
                borderRadius: BorderRadius.circular(10),
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  child: Text(
                    'Recalculando ruta…',
                    style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ),
          Positioned.fromRect(rect: voice, child: _circle(Icons.volume_up_rounded)),
          Positioned(
            left: right.left,
            top: right.top,
            child: _circle(Icons.alt_route_rounded),
          ),
          Positioned(
            left: right.left,
            top: right.top + 58,
            child: _circle(Icons.my_location_rounded),
          ),
          Positioned.fromRect(
            rect: exit,
            child: Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFD62839), width: 2),
              ),
              alignment: Alignment.center,
              child: const Text(
                'Salir',
                style: TextStyle(
                  color: Color(0xFFD62839),
                  fontWeight: FontWeight.w800,
                  fontSize: 15,
                ),
              ),
            ),
          ),
          Positioned(
            left: exit.right + 10,
            top: exit.top,
            width: exit.width,
            height: exit.height,
            child: Container(
              decoration: BoxDecoration(
                color: _blue,
                borderRadius: BorderRadius.circular(16),
              ),
              alignment: Alignment.center,
              child: const Text(
                'Llegué',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                  fontSize: 15,
                ),
              ),
            ),
          ),
        ],
        if (_step == 0 && _navRect == null)
          Positioned.fromRect(
            rect: nav,
            child: Container(
              decoration: BoxDecoration(
                color: _blue,
                borderRadius: BorderRadius.circular(22),
              ),
              alignment: Alignment.center,
              child: const Text(
                'Navegar',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                  fontSize: 14,
                ),
              ),
            ),
          ),
        // Fondo oscuro con el hueco que resalta el elemento del paso.
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {},
            child: CustomPaint(painter: _SpotlightPainter(spot)),
          ),
        ),
        Positioned(
          left: bubbleLeft,
          width: bubbleW,
          top: bubbleAbove ? null : spot.bottom + 14,
          bottom: bubbleAbove ? size.height - spot.top + 14 : null,
          child: Semantics(
            container: true,
            label: 'Guía de navegación, paso ${_step + 1} de 6',
            child: Material(
              color: Colors.white,
              elevation: 8,
              borderRadius: BorderRadius.circular(20),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 6),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      info.title,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF101828),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      info.text,
                      style: const TextStyle(
                        fontSize: 14,
                        height: 1.4,
                        color: Color(0xFF475467),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        for (var i = 0; i < driverNavigationTourSteps.length; i++)
                          Container(
                            margin: const EdgeInsets.only(right: 6),
                            width: i == _step ? 20 : 8,
                            height: 8,
                            decoration: BoxDecoration(
                              color: i == _step ? _blue : const Color(0xFFD0D5DD),
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                        const Spacer(),
                        Text(
                          '${_step + 1} de 6',
                          style: const TextStyle(fontSize: 12, color: Color(0xFF667085)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        TextButton(
                          onPressed: widget.onFinish,
                          style: TextButton.styleFrom(
                            minimumSize: const Size(72, 48),
                            foregroundColor: const Color(0xFF475467),
                          ),
                          child: const Text('Omitir'),
                        ),
                        FilledButton(
                          onPressed: _next,
                          style: FilledButton.styleFrom(
                            backgroundColor: _blue,
                            minimumSize: const Size(48, 48),
                            padding: const EdgeInsets.symmetric(horizontal: 28),
                          ),
                          child: Text(last ? 'Entendido' : 'Siguiente'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        // Punta de la burbuja hacia el elemento resaltado.
        Positioned(
          left: bubbleLeft + arrowCenter - 8,
          top: bubbleAbove ? null : spot.bottom + 6,
          bottom: bubbleAbove ? size.height - spot.top + 6 : null,
          child: Transform.rotate(
            angle: 0.785398,
            child: Container(width: 16, height: 16, color: Colors.white),
          ),
        ),
      ],
    );
  }

  Widget _circle(IconData icon) => Material(
        color: Colors.white,
        elevation: 4,
        shape: const CircleBorder(),
        child: SizedBox(
          width: 48,
          height: 48,
          child: Icon(icon, color: _blue, size: 24),
        ),
      );
}

class _SpotlightPainter extends CustomPainter {
  final Rect spot;
  const _SpotlightPainter(this.spot);

  @override
  void paint(Canvas canvas, Size size) {
    final hole = RRect.fromRectAndRadius(spot, const Radius.circular(22));
    final path = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addRRect(hole);
    canvas.drawPath(path, Paint()..color = const Color(0xA8101828));
    canvas.drawRRect(
      hole,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = _blue,
    );
  }

  @override
  bool shouldRepaint(_SpotlightPainter old) => old.spot != spot;
}
