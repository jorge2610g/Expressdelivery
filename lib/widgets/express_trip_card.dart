import 'package:flutter/material.dart';

const Color _tripDark = Color(0xFF111827);
const Color _tripMuted = Color(0xFF4B5563);

bool _tripDarkTheme(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark;

/// Colores de la tarjeta de viaje (los mismos del viaje de taxi).
class ExpressTripColors {
  const ExpressTripColors._();

  static Color text(BuildContext context) =>
      _tripDarkTheme(context) ? Colors.white : _tripDark;

  static Color muted(BuildContext context) =>
      _tripDarkTheme(context) ? const Color(0xFF9CA3AF) : _tripMuted;

  static Color surface(BuildContext context) =>
      _tripDarkTheme(context) ? const Color(0xFF141414) : Colors.white;

  static Color soft(BuildContext context) => _tripDarkTheme(context)
      ? const Color(0xFF1E1E1E)
      : const Color(0xFFF1F3F6);

  static Color border(BuildContext context) => _tripDarkTheme(context)
      ? const Color(0xFF303030)
      : const Color(0xFFE5E7EB);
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
        ? const Color(0xFFD92D20)
        : (accent ?? ExpressTripColors.text(context));
    return Material(
      color: danger
          ? (_tripDarkTheme(context)
                ? const Color(0xFFD92D20).withValues(alpha: .16)
                : const Color(0xFFFEF2F2))
          : accent != null
          ? accent!.withValues(alpha: .12)
          : ExpressTripColors.soft(context),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: SizedBox(
          height: 46,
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
                    color: color,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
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

  /// false: tarjeta fija (sin manija) con el detalle siempre a la vista.
  final bool expandable;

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
    this.expandable = true,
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
      onVerticalDragStart: !widget.expandable
          ? null
          : (_) => _scrollingPanel = false,
      onVerticalDragUpdate: !widget.expandable ? null : (d) {
        if (_scrollPanel(d.delta.dy)) return;
        _open.value = (_open.value - d.delta.dy / _detailsHeight).clamp(
          0.0,
          1.0,
        );
      },
      onVerticalDragEnd: !widget.expandable ? null : (d) {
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
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: border),
          boxShadow: const [
            BoxShadow(
              color: Color(0x2E000000),
              blurRadius: 24,
              offset: Offset(0, 8),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (widget.expandable) GestureDetector(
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
                          FittedBox(fit: BoxFit.scaleDown, child: Row(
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
                                  color: muted,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          )),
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
                          color:
                              widget.titleColor ??
                              ExpressTripColors.text(context),
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        widget.subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: muted,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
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
            if (widget.details != null && !widget.expandable)
              widget.details!,
            if (widget.details != null && widget.expandable)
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
