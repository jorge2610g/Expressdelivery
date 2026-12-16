import 'package:flutter/material.dart';

import 'design/express_tokens.dart';

/// Piezas visuales comunes del portal de restaurantes (rediseño 2026-12-16).
/// Mismo estilo que el Inicio de `restaurant_shell.dart`: tarjetas blancas con
/// sombra suave, radios de 16, acentos por estado y títulos en negrita fuerte.
class RUi {
  RUi._();

  static const navy = Color(0xFF0B1A3A);
  static const amber = Color(0xFFD97706);
  static const purple = Color(0xFF7C3AED);
  static const green = ExpressColors.mint;
  static const blue = ExpressColors.blue;
  static const red = ExpressColors.coral;
  static const radius = 16.0;

  static const heroGradient = LinearGradient(
    colors: [Color(0xFF0B2A7A), ExpressColors.blue, Color(0xFF2F6BFF)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const foodGradient = LinearGradient(
    colors: [Color(0xFFFDE7C8), Color(0xFFF8C99A)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static BoxDecoration card({Color? color, Color? border}) => BoxDecoration(
        color: color ?? ExpressColors.surface,
        border: Border.all(color: border ?? ExpressColors.border),
        borderRadius: BorderRadius.circular(radius),
        boxShadow: const [
          BoxShadow(color: Color(0x0A0F172A), blurRadius: 12, offset: Offset(0, 4)),
        ],
      );
}

/// Contenedor de página: ancho máximo centrado y margen de 20.
class RPage extends StatelessWidget {
  const RPage({super.key, required this.children, this.maxWidth = 1180, this.onRefresh});
  final List<Widget> children;
  final double maxWidth;
  final Future<void> Function()? onRefresh;

  @override
  Widget build(BuildContext context) {
    final list = ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxWidth),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children),
          ),
        ),
      ],
    );
    return onRefresh == null ? list : RefreshIndicator(onRefresh: onRefresh!, child: list);
  }
}

/// Tarjeta blanca estándar.
class RCard extends StatelessWidget {
  const RCard({super.key, required this.child, this.padding = const EdgeInsets.all(18), this.color, this.border, this.margin});
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color;
  final Color? border;
  final EdgeInsetsGeometry? margin;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        margin: margin,
        padding: padding,
        decoration: RUi.card(color: color, border: border),
        child: child,
      );
}

/// Encabezado de sección: título, subtítulo opcional y acción a la derecha.
class RSectionTitle extends StatelessWidget {
  const RSectionTitle(this.text, {super.key, this.sub, this.trailing});
  final String text;
  final String? sub;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(text,
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: ExpressColors.text)),
              if (sub != null)
                Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Text(sub!, style: const TextStyle(fontSize: 13, color: ExpressColors.textMuted)),
                ),
            ]),
          ),
          if (trailing != null) trailing!,
        ]),
      );
}

/// Indicador numérico (KPI) con icono de color.
class RStat extends StatelessWidget {
  const RStat({super.key, required this.label, required this.value, required this.icon, required this.color, this.hint, this.hintColor});
  final String label;
  final String value;
  final IconData icon;
  final Color color;
  final String? hint;
  final Color? hintColor;

  @override
  Widget build(BuildContext context) => RCard(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(
              child: Text(label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: ExpressColors.textMuted)),
            ),
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(color: color.withValues(alpha: .12), borderRadius: BorderRadius.circular(10)),
              child: Icon(icon, color: color, size: 19),
            ),
          ]),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(value, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: ExpressColors.text)),
          ),
          const SizedBox(height: 2),
          Text(hint ?? ' ',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: hintColor ?? ExpressColors.textFaint)),
        ]),
      );
}

/// Etiqueta redondeada.
class RChip extends StatelessWidget {
  const RChip(this.text, {super.key, this.color, this.icon, this.solid = false});
  final String text;
  final Color? color;
  final IconData? icon;
  final bool solid;

  @override
  Widget build(BuildContext context) {
    final c = color ?? ExpressColors.textSoft;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: solid ? c : (color == null ? ExpressColors.raised : c.withValues(alpha: .12)),
        borderRadius: BorderRadius.circular(ExpressRadii.pill),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (icon != null) ...[
          Icon(icon, size: 13, color: solid ? Colors.white : c),
          const SizedBox(width: 4),
        ],
        Text(text, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: solid ? Colors.white : c)),
      ]),
    );
  }
}

/// Filtro tipo píldora (pestañas).
class RFilterPill extends StatelessWidget {
  const RFilterPill(this.text, {super.key, required this.selected, required this.onTap});
  final String text;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: selected ? RUi.blue : ExpressColors.surface,
        shape: RoundedRectangleBorder(
          side: BorderSide(color: selected ? RUi.blue : ExpressColors.border),
          borderRadius: BorderRadius.circular(ExpressRadii.pill),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(ExpressRadii.pill),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Text(text,
                style: TextStyle(
                    fontSize: 13, fontWeight: FontWeight.w700, color: selected ? Colors.white : ExpressColors.textSoft)),
          ),
        ),
      );
}

/// Estado vacío con icono.
class REmpty extends StatelessWidget {
  const REmpty({super.key, required this.icon, required this.title, this.sub, this.action});
  final IconData icon;
  final String title;
  final String? sub;
  final Widget? action;

  @override
  Widget build(BuildContext context) => RCard(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 34),
        child: Column(children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(color: ExpressColors.blueInk, borderRadius: BorderRadius.circular(20)),
            child: Icon(icon, size: 32, color: RUi.blue),
          ),
          const SizedBox(height: 14),
          Text(title,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: ExpressColors.text)),
          if (sub != null) ...[
            const SizedBox(height: 4),
            Text(sub!, textAlign: TextAlign.center, style: const TextStyle(color: ExpressColors.textMuted)),
          ],
          if (action != null) ...[const SizedBox(height: 14), action!],
        ]),
      );
}

/// Cuadrícula adaptable: tantas columnas como quepan con `minWidth`.
class RGrid extends StatelessWidget {
  const RGrid({super.key, required this.children, required this.minWidth, this.gap = 12});
  final List<Widget> children;
  final double minWidth;
  final double gap;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        if (children.isEmpty) return const SizedBox.shrink();
        final cols = (c.maxWidth / minWidth).floor().clamp(1, children.length);
        final w = (c.maxWidth - gap * (cols - 1)) / cols;
        return Wrap(spacing: gap, runSpacing: gap, children: [
          for (final ch in children) SizedBox(width: w, child: ch),
        ]);
      });
}

/// Barra de progreso horizontal con etiqueta y valor.
class RBar extends StatelessWidget {
  const RBar({super.key, required this.label, required this.value, required this.fraction, this.color = RUi.blue});
  final String label;
  final String value;
  final double fraction;
  final Color color;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(
                child: Text(label,
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, color: ExpressColors.textSoft))),
            Text(value, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
          ]),
          const SizedBox(height: 5),
          ClipRRect(
            borderRadius: BorderRadius.circular(9),
            child: LinearProgressIndicator(
              value: fraction.clamp(0, 1).toDouble(),
              minHeight: 8,
              backgroundColor: ExpressColors.raised,
              valueColor: AlwaysStoppedAnimation(color),
            ),
          ),
        ]),
      );
}

/// Bloque destacado con degradado azul (saldo, resumen, etc.).
class RHero extends StatelessWidget {
  const RHero({super.key, required this.child, this.padding = const EdgeInsets.all(22)});
  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: padding,
        decoration: BoxDecoration(
          gradient: RUi.heroGradient,
          borderRadius: BorderRadius.circular(20),
          boxShadow: [BoxShadow(color: RUi.blue.withValues(alpha: .18), blurRadius: 18, offset: const Offset(0, 6))],
        ),
        child: DefaultTextStyle.merge(style: const TextStyle(color: Colors.white), child: child),
      );
}
