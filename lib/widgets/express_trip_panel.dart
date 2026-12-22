import 'package:flutter/material.dart';

/// Panel inferior sobre el mapa, montado como el del viaje de taxi del
/// pasajero: un `Align` abajo, con la altura de su contenido y sin una hoja
/// deslizable alrededor. Así el arrastre sobre la tarjeta (`ExpressTripCard`)
/// es siempre de la tarjeta: sube y baja desde cualquier parte, también desde
/// las etapas, y nunca desaparece de la pantalla.
///
/// Si el contenido no cabe en [maxHeight], el panel se desplaza. El
/// `ScrollController` que recibe [builder] es el del panel: pásalo a la
/// tarjeta para que, abierta del todo, el arrastre llegue al final.
class ExpressTripPanel extends StatefulWidget {
  final double maxHeight;
  final Color color;
  final EdgeInsetsGeometry padding;
  final List<Widget> Function(BuildContext context, ScrollController scroll)
  builder;

  /// Alto real del panel, cada vez que cambia: para encuadrar el mapa.
  final ValueChanged<double>? onHeight;

  const ExpressTripPanel({
    super.key,
    required this.maxHeight,
    required this.color,
    required this.builder,
    this.onHeight,
    this.padding = const EdgeInsets.fromLTRB(14, 10, 14, 22),
  });

  @override
  State<ExpressTripPanel> createState() => _ExpressTripPanelState();
}

class _ExpressTripPanelState extends State<ExpressTripPanel> {
  final ScrollController _scroll = ScrollController();
  final GlobalKey _box = GlobalKey();
  double? _height;

  void _measure() {
    if (widget.onHeight == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final height = _box.currentContext?.size?.height;
      if (height == null || height == _height) return;
      _height = height;
      widget.onHeight!(height);
    });
  }

  @override
  void initState() {
    super.initState();
    _measure();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.bottomCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: widget.maxHeight),
        child: NotificationListener<SizeChangedLayoutNotification>(
          onNotification: (_) {
            _measure();
            return false;
          },
          child: SizeChangedLayoutNotifier(
            child: Container(
          key: _box,
          width: double.infinity,
          decoration: BoxDecoration(
            color: widget.color,
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(24),
            ),
            boxShadow: const [
              BoxShadow(color: Color(0x33000000), blurRadius: 16),
            ],
          ),
          // Sin física «siempre desplazable»: mientras el contenido cabe, el
          // panel no compite por el gesto y la tarjeta lo recibe entero.
          child: SingleChildScrollView(
            controller: _scroll,
            primary: false,
            physics: const ClampingScrollPhysics(),
            padding: widget.padding,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: widget.builder(context, _scroll),
            ),
          ),
            ),
          ),
        ),
      ),
    );
  }
}
