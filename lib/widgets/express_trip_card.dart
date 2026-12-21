import 'package:flutter/material.dart';

import '../design/express_tokens.dart';

/// Colores de la tarjeta de viaje (guía v3, un solo tema claro).
class ExpressTripColors {
  const ExpressTripColors._();

  static Color text(BuildContext context) => ExpressColors.text;

  static Color muted(BuildContext context) => ExpressColors.textSoft;

  static Color surface(BuildContext context) => ExpressColors.surface;

  static Color soft(BuildContext context) => ExpressColors.tile;

  static Color border(BuildContext context) => ExpressColors.control;
}

/// Botón rápido de la tarjeta de viaje (Chat, Llamar, Código...).
class ExpressTripQuickAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool danger;
  final Color? accent;

  const ExpressTripQuickAction({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.danger = false,
    this.accent,
  });

  @override
  Widget build(BuildContext context) {
    final color = danger
        ? ExpressColors.danger
        : (accent ?? ExpressColors.blue);
    return Material(
      color: ExpressColors.control,
      borderRadius: BorderRadius.circular(ExpressRadii.pill),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(ExpressRadii.pill),
        child: SizedBox(
          height: 52,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 19, color: color),
              const SizedBox(height: 2),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  style: TextStyle(
                    fontFamily: ExpressType.family,
                    color: danger ? ExpressColors.danger : ExpressColors.text,
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Parte visual de la tarjeta del viaje de taxi del pasajero, reutilizable
/// con otros datos (p. ej. pedido de restaurante): barra para abrir/cerrar,
/// ficha compacta (foto, título de etapa, línea secundaria), acciones rápidas
/// y detalle desplegable.
class ExpressTripCard extends StatefulWidget {
  /// Foto o icono a la izquierda de la ficha compacta.
  final Widget leading;

  /// Título grande de la etapa.
  final String title;
  final Color? titleColor;

  /// Línea secundaria (vehículo y placa, o local y estado de pago).
  final String subtitle;

  /// Elementos a la derecha de la ficha (miniatura, PIN, precio...).
  final List<Widget> trailing;

  /// Contenido entre la ficha y las acciones (p. ej. recargo por lluvia).
  final Widget? afterHeader;

  /// Acciones rápidas; se reparten el ancho en partes iguales.
  final List<Widget> actions;

  /// Contenido siempre visible debajo de las acciones (avisos, etapas).
  final Widget? belowActions;

  /// Detalle que sube y baja con la tarjeta.
  final Widget? details;

  /// Desplazamiento del panel que contiene la tarjeta, si lo hay. Con la
  /// tarjeta abierta del todo, el arrastre sobre ella mueve este panel para
  /// llegar al final del detalle cuando no cabe en pantalla.
  final ScrollController? scrollController;

  const ExpressTripCard({
    super.key,
    required this.leading,
    required this.title,
    required this.subtitle,
    this.titleColor,
    this.trailing = const [],
    this.afterHeader,
    this.actions = const [],
    this.belowActions,
    this.details,
    this.scrollController,
  });

  @override
  State<ExpressTripCard> createState() => _ExpressTripCardState();
}

class _ExpressTripCardState extends State<ExpressTripCard>
    with SingleTickerProviderStateMixin {
  // 0 = cerrada (compacta), 1 = abierta. Sigue al dedo al arrastrar.
  late final AnimationController _open = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 260),
  );
  final GlobalKey _detailsKey = GlobalKey();
  // El arrastre en curso desplaza el panel en vez de abrir o cerrar.
  bool _scrollingPanel = false;

  double get _detailsHeight {
    final h = (_detailsKey.currentContext?.size?.height) ?? 0;
    return h > 40 ? h : 280;
  }

  void _settle({double velocity = 0}) {
    final target = velocity.abs() > 300
        ? (velocity < 0 ? 1.0 : 0.0)
        : (_open.value > .5 ? 1.0 : 0.0);
    _open.animateTo(target, curve: Curves.easeOutCubic);
  }

  /// Con la tarjeta abierta, mueve el panel que la contiene mientras quede
  /// detalle por ver (hacia arriba) o el panel no esté al inicio (hacia
  /// abajo). Devuelve true si el arrastre se usó para eso.
  bool _scrollPanel(double dy) {
    final controller = widget.scrollController;
    if (controller == null || !controller.hasClients || _open.value < 1) {
      return false;
    }
    final position = controller.position;
    final canMove = dy < 0
        ? position.pixels < position.maxScrollExtent
        : position.pixels > position.minScrollExtent;
    if (!canMove && !_scrollingPanel) return false;
    _scrollingPanel = true;
    controller.jumpTo(
      (position.pixels - dy).clamp(
        position.minScrollExtent,
        position.maxScrollExtent,
      ),
    );
    return true;
  }

  @override
  void dispose() {
    _open.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final muted = ExpressTripColors.muted(context);
    final border = ExpressTripColors.border(context);
    final actions = widget.actions;
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onVerticalDragStart: (_) => _scrollingPanel = false,
      onVerticalDragUpdate: (d) {
        if (_scrollPanel(d.delta.dy)) return;
        _open.value = (_open.value - d.delta.dy / _detailsHeight).clamp(
          0.0,
          1.0,
        );
      },
      onVerticalDragEnd: (d) {
        if (_scrollingPanel) {
          _scrollingPanel = false;
          return;
        }
        _settle(velocity: d.primaryVelocity ?? 0);
      },
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: ExpressTripColors.surface(context),
          borderRadius: BorderRadius.circular(ExpressRadii.sheet),
          boxShadow: const [
            BoxShadow(
              color: ExpressOverlay.blackA1F,
              blurRadius: 16,
              offset: Offset(0, -4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _settle(velocity: _open.value > .5 ? 400 : -400),
              child: SizedBox(
                width: double.infinity,
                height: 34,
                child: Center(
                  child: AnimatedBuilder(
                    animation: _open,
                    builder: (_, __) {
                      final open = _open.value > .5;
                      return Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 38,
                            height: 4,
                            decoration: BoxDecoration(
                              color: border,
                              borderRadius: BorderRadius.circular(9),
                            ),
                          ),
                          const SizedBox(height: 3),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                open
                                    ? Icons.keyboard_arrow_down_rounded
                                    : Icons.keyboard_arrow_up_rounded,
                                size: 15,
                                color: muted,
                              ),
                              const SizedBox(width: 3),
                              Text(
                                open
                                    ? 'Desliza hacia abajo para ocultar'
                                    : 'Desliza hacia arriba para ver más',
                                style: TextStyle(
                                  fontFamily: ExpressType.family,
                                  color: muted,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
            ),
            // Vista compacta: siempre visible y deja ver el mapa.
            Row(
              children: [
                widget.leading,
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: ExpressType.family,
                          color:
                              widget.titleColor ??
                              ExpressTripColors.text(context),
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        widget.subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: ExpressType.family,
                          color: muted,
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
                ...widget.trailing,
              ],
            ),
            if (widget.afterHeader != null) widget.afterHeader!,
            if (actions.isNotEmpty) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  for (var i = 0; i < actions.length; i++) ...[
                    if (i > 0) const SizedBox(width: 7),
                    Expanded(child: actions[i]),
                  ],
                ],
              ),
            ],
            if (widget.belowActions != null) widget.belowActions!,
            if (widget.details != null)
              AnimatedBuilder(
                animation: _open,
                builder: (context, child) => ClipRect(
                  child: Align(
                    alignment: Alignment.topCenter,
                    heightFactor: _open.value,
                    child: Opacity(opacity: _open.value, child: child),
                  ),
                ),
                child: Column(
                  key: _detailsKey,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [widget.details!],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
