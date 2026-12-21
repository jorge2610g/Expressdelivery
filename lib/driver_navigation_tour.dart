import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'design/express_tokens.dart';
const driverNavigationTourSeenKey = 'driver_navigation_tour_seen_v1';

const _blue = ExpressColors.blue;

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

/// Elementos reales de la pantalla del conductor que la guía señala. Cada uno
/// se mide con su GlobalKey; si no está en pantalla, ese paso se omite.
class DriverTourKeys {
  DriverTourKeys._();
  static final banner = GlobalKey(debugLabel: 'driverTourBanner');
  static final voice = GlobalKey(debugLabel: 'driverTourVoice');
  static final route = GlobalKey(debugLabel: 'driverTourRoute');
  static final locate = GlobalKey(debugLabel: 'driverTourLocate');
  static final exit = GlobalKey(debugLabel: 'driverTourExit');
  static final panel = GlobalKey(debugLabel: 'driverTourPanel');
}

Rect? _globalRect(GlobalKey key) {
  final box = key.currentContext?.findRenderObject();
  if (box is! RenderBox || !box.attached || !box.hasSize) return null;
  return box.localToGlobal(Offset.zero) & box.size;
}

/// Guía de la navegación. Se abre solo la primera vez que el conductor toca
/// Navegar. No bloquea nada: sin capa sobre el mapa, solo un aro sobre el
/// elemento real y una tarjeta pequeña que nunca queda detrás del panel
/// inferior.
class DriverNavigationTour extends StatefulWidget {
  final bool navActive;
  final VoidCallback onFinish;
  const DriverNavigationTour({
    super.key,
    required this.navActive,
    required this.onFinish,
  });

  @override
  State<DriverNavigationTour> createState() => _DriverNavigationTourState();
}

class _DriverNavigationTourState extends State<DriverNavigationTour> {
  int _step = 0;
  Timer? _timer;
  final GlobalKey _cardKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    // Los elementos aparecen y se mueven (panel, banner): se vuelve a medir.
    _timer = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void didUpdateWidget(DriverNavigationTour old) {
    super.didUpdateWidget(old);
    if (old.navActive && !widget.navActive) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.onFinish();
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Rect? _target(int step) {
    switch (step) {
      case 0:
      case 4:
        return _globalRect(DriverTourKeys.banner);
      case 1:
        return _globalRect(DriverTourKeys.voice);
      case 2:
        final a = _globalRect(DriverTourKeys.route);
        final b = _globalRect(DriverTourKeys.locate);
        if (a == null) return b;
        if (b == null) return a;
        return a.expandToInclude(b);
      default:
        return _globalRect(DriverTourKeys.exit);
    }
  }

  /// Primer paso desde [from] cuyo elemento está en pantalla.
  int? _available(int from) {
    for (var i = from; i < driverNavigationTourSteps.length; i++) {
      if (_target(i) != null) return i;
    }
    return null;
  }

  void _next() {
    final n = _available(_step + 1);
    if (n == null) {
      widget.onFinish();
    } else {
      setState(() => _step = n);
    }
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final size = media.size;
    final step = _available(_step) ?? -1;
    final spot = step < 0 ? null : _target(step);
    if (spot == null) return const SizedBox.shrink();
    final info = driverNavigationTourSteps[step];
    final more = _available(step + 1) != null;
    final panel = _globalRect(DriverTourKeys.panel);
    final safeTop = media.padding.top + 8;
    final limitBottom = math.min(
      size.height - media.padding.bottom - 8,
      (panel?.top ?? size.height) - 8,
    );

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) widget.onFinish();
      },
      child: Stack(
        children: [
          // Tocar fuera de la tarjeta cierra la guía; el toque sigue su camino
          // (translúcido), así el mapa y los botones siempre responden.
          Positioned.fill(
            child: Listener(
              behavior: HitTestBehavior.translucent,
              onPointerDown: (e) {
                final card = _globalRect(_cardKey);
                if (card == null || !card.contains(e.position)) {
                  widget.onFinish();
                }
              },
              child: const SizedBox.expand(),
            ),
          ),
          Positioned.fromRect(
            rect: spot.inflate(4),
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: _blue, width: 3),
                ),
              ),
            ),
          ),
          Positioned.fill(
            child: CustomSingleChildLayout(
              delegate: _CardLayout(
                spot: spot.inflate(4),
                safeTop: safeTop,
                limitBottom: limitBottom,
                width: size.width,
              ),
              child: _card(info, step, more),
            ),
          ),
        ],
      ),
    );
  }

  Widget _card(DriverNavigationTourStep info, int step, bool more) {
    final last = !more;
    return Semantics(
      container: true,
      label: 'Guía de navegación, paso ${step + 1} de 5',
      child: Material(
        key: _cardKey,
        color: Colors.white,
        elevation: 8,
        borderRadius: BorderRadius.circular(20),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                info.title,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: ExpressColors.text,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                info.text,
                style: const TextStyle(
                  fontSize: 14,
                  height: 1.4,
                  color: ExpressColors.textSoft,
                ),
              ),
              ...[
                const SizedBox(height: 8),
                Row(
                  children: [
                    for (var i = 0; i < driverNavigationTourSteps.length; i++)
                      Container(
                        margin: const EdgeInsets.only(right: 6),
                        width: i == step ? 20 : 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: i == step ? _blue : ExpressColors.border,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    const Spacer(),
                    Text(
                      '${step + 1} de 5',
                      style: const TextStyle(fontSize: 12, color: ExpressColors.textSoft),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 4),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  TextButton(
                    onPressed: widget.onFinish,
                    style: TextButton.styleFrom(
                      minimumSize: const Size(72, 48),
                      foregroundColor: ExpressColors.textSoft,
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
    );
  }
}

/// Coloca la tarjeta debajo del elemento si cabe sobre el panel inferior; si
/// no, arriba; si tampoco, en el hueco libre más cercano. Siempre dentro del
/// rectángulo visible.
class _CardLayout extends SingleChildLayoutDelegate {
  final Rect spot;
  final double safeTop;
  final double limitBottom;
  final double width;
  const _CardLayout({
    required this.spot,
    required this.safeTop,
    required this.limitBottom,
    required this.width,
  });

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints c) => BoxConstraints(
        maxWidth: math.max(0.0, math.min(330.0, c.maxWidth - 24)),
        maxHeight: math.max(0.0, limitBottom - safeTop),
      );

  @override
  Offset getPositionForChild(Size size, Size child) {
    var left = (size.width - child.width) / 2;
    left = left.clamp(12.0, math.max(12.0, size.width - child.width - 12));
    var top = spot.bottom + 12;
    if (top + child.height > limitBottom) {
      top = spot.top - 12 - child.height;
    }
    top = top.clamp(safeTop, math.max(safeTop, limitBottom - child.height));
    return Offset(left, top);
  }

  @override
  bool shouldRelayout(_CardLayout o) =>
      o.spot != spot ||
      o.safeTop != safeTop ||
      o.limitBottom != limitBottom ||
      o.width != width;
}
