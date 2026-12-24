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

  /// Borde de los botones con contorno y colores de lo desactivado (maqueta).
  static const line = ExpressColors.textMuted;
  static const offBg = Color(0xFFDFE2E8);
  static const offFg = Color(0xFF8B93A1);

  /// Pantalla ancha: la maqueta cambia márgenes y tamaños en el teléfono.
  static bool wide(BuildContext context) => MediaQuery.sizeOf(context).width >= 700;

  /// Margen de una página: 20/24/40 en computadora y 16/16/32 en teléfono.
  static EdgeInsets pagePadding(BuildContext context) => wide(context)
      ? const EdgeInsets.fromLTRB(24, 20, 24, 40)
      : const EdgeInsets.fromLTRB(16, 16, 16, 32);

  /// Tema solo del portal de restaurantes (web y app Express Restaurante), con
  /// las medidas de `docs/maquetas/flujo-restaurante/generador/estilos.css`.
  /// Parte del tema claro de Express sin cambiarlo para pasajeros ni conductores.
  static ThemeData theme() {
    final base = ExpressTheme.light();
    TextStyle font(double size, FontWeight weight) => TextStyle(
        fontFamily: ExpressType.family, fontSize: size, fontWeight: weight, letterSpacing: .1);
    TextStyle? tight(TextStyle? style, [double? size]) =>
        style?.copyWith(fontSize: size, letterSpacing: .1);
    final t = base.textTheme;
    final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(12));
    ButtonStyle button(Size min, double pad, TextStyle text) => ButtonStyle(
          minimumSize: WidgetStatePropertyAll(min),
          padding: WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: pad)),
          textStyle: WidgetStatePropertyAll(text),
          shape: WidgetStatePropertyAll(shape),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          visualDensity: VisualDensity.standard,
          iconSize: const WidgetStatePropertyAll(19),
        );
    OutlineInputBorder field(Color color, [double width = 1]) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: color, width: width));
    return base.copyWith(
      visualDensity: VisualDensity.standard,
      textTheme: t.copyWith(
        bodyLarge: tight(t.bodyLarge, 15),
        bodyMedium: tight(t.bodyMedium, 14.5),
        bodySmall: tight(t.bodySmall),
        labelLarge: tight(t.labelLarge),
        labelMedium: tight(t.labelMedium),
        labelSmall: tight(t.labelSmall),
        titleMedium: tight(t.titleMedium, 15),
        titleSmall: tight(t.titleSmall),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: button(const Size(64, 46), 18, font(15, FontWeight.w700)).copyWith(
          backgroundColor: WidgetStateProperty.resolveWith(
              (s) => s.contains(WidgetState.disabled) ? offBg : blue),
          foregroundColor: WidgetStateProperty.resolveWith(
              (s) => s.contains(WidgetState.disabled) ? offFg : Colors.white),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: button(const Size(64, 46), 18, font(15, FontWeight.w700)).copyWith(
          backgroundColor: const WidgetStatePropertyAll(ExpressColors.surface),
          foregroundColor: WidgetStateProperty.resolveWith(
              (s) => s.contains(WidgetState.disabled) ? offFg : blue),
          side: WidgetStateProperty.resolveWith((s) =>
              BorderSide(color: s.contains(WidgetState.disabled) ? offBg : line)),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: button(const Size(48, 44), 10, font(14, FontWeight.w700)).copyWith(
          foregroundColor: WidgetStateProperty.resolveWith(
              (s) => s.contains(WidgetState.disabled) ? offFg : blue),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: ExpressColors.surface,
        // Campos de 50 de alto, como en la maqueta.
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13.5),
        border: field(ExpressColors.border),
        enabledBorder: field(ExpressColors.border),
        disabledBorder: field(ExpressColors.border),
        focusedBorder: field(blue, 1.5),
        labelStyle: font(15, FontWeight.w400).copyWith(color: ExpressColors.textSoft),
        // La etiqueta flotante se dibuja al 75 %: queda en 11.5.
        floatingLabelStyle: font(15.33, FontWeight.w400).copyWith(color: ExpressColors.textSoft),
        hintStyle: font(15, FontWeight.w400).copyWith(color: ExpressColors.textFaint),
        helperStyle: font(12, FontWeight.w400).copyWith(color: ExpressColors.textSoft),
        helperMaxLines: 2,
        prefixIconColor: const Color(0xFF334155),
        suffixIconColor: const Color(0xFF334155),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((s) =>
            s.contains(WidgetState.selected) ? Colors.white : const Color(0xFF777777)),
        trackColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? blue : const Color(0xFFDFE0E8)),
        trackOutlineColor: WidgetStateProperty.resolveWith((s) =>
            s.contains(WidgetState.selected) ? Colors.transparent : const Color(0xFF777777)),
      ),
      dialogTheme: base.dialogTheme.copyWith(
        // Ancho de la maqueta: 460, o toda la pantalla menos 16 por lado.
        constraints: const BoxConstraints(minWidth: 460, maxWidth: 460),
        insetPadding: const EdgeInsets.all(16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        titleTextStyle: font(20, FontWeight.w800).copyWith(color: ExpressColors.text),
        actionsPadding: const EdgeInsets.fromLTRB(22, 0, 22, 22),
      ),
    );
  }

  /// Envuelve una pantalla del portal que no cuelga de su `MaterialApp` (app
  /// Android, pantallas apiladas y capa de aviso).
  static Widget themed(Widget child) => Theme(
      data: theme(),
      child: Builder(
          builder: (context) => DefaultTextStyle(
              style: Theme.of(context).textTheme.bodyMedium!, child: child)));

  static BoxDecoration card({Color? color, Color? border}) => BoxDecoration(
        color: color ?? ExpressColors.surface,
        border: Border.all(color: border ?? ExpressColors.border),
        borderRadius: BorderRadius.circular(radius),
        boxShadow: const [
          BoxShadow(color: Color(0x0A0F172A), blurRadius: 12, offset: Offset(0, 4)),
        ],
      );
}

/// Interruptor del portal: 46 × 27 (el de Material mide 52 × 32).
class RSwitch extends StatelessWidget {
  const RSwitch({super.key, required this.value, required this.onChanged, this.activeColor});
  final bool value;
  final ValueChanged<bool>? onChanged;
  final Color? activeColor;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 46,
        height: 27,
        child: FittedBox(
          fit: BoxFit.fill,
          child: SizedBox(
            width: 52,
            height: 32,
            child: OverflowBox(
              maxWidth: 60,
              maxHeight: 48,
              child: Switch(
                value: value,
                onChanged: onChanged,
                activeTrackColor: activeColor,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ),
          ),
        ),
      );
}

/// Fila de píldoras: en el teléfono se desliza hasta el borde de la pantalla
/// (`.des` de la maqueta) y en computadora pasa a la línea siguiente.
class RPills extends StatelessWidget {
  const RPills({super.key, required this.children, this.edge = 16});
  final List<Widget> children;

  /// Margen derecho de la página que la fila puede invadir.
  final double edge;

  @override
  Widget build(BuildContext context) {
    if (RUi.wide(context)) return Wrap(spacing: 8, runSpacing: 8, children: children);
    return LayoutBuilder(
      builder: (context, c) => SizedBox(
        height: 36,
        child: OverflowBox(
          alignment: Alignment.centerLeft,
          minWidth: c.maxWidth + edge,
          maxWidth: c.maxWidth + edge,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: EdgeInsets.only(right: edge),
            child: Row(children: [
              for (final (i, child) in children.indexed) ...[
                if (i > 0) const SizedBox(width: 8),
                child,
              ],
            ]),
          ),
        ),
      ),
    );
  }
}

/// Contenedor de página: ancho máximo centrado y márgenes de la maqueta.
class RPage extends StatelessWidget {
  const RPage({super.key, required this.children, this.maxWidth = 1180, this.onRefresh});
  final List<Widget> children;
  final double maxWidth;
  final Future<void> Function()? onRefresh;

  @override
  Widget build(BuildContext context) {
    final padding = RUi.pagePadding(context);
    final list = ListView(
      padding: padding,
      children: [
        Center(
          child: ConstrainedBox(
            // Como en la maqueta, el ancho máximo incluye el relleno de la página.
            constraints: BoxConstraints(maxWidth: maxWidth - padding.horizontal),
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
  const RSectionTitle(this.text, {super.key, this.sub, this.trailing, this.size = 18});
  final double size;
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
                  style: TextStyle(fontSize: size, fontWeight: FontWeight.w900, color: ExpressColors.text)),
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
          SizedBox(
            height: RUi.wide(context) ? 31 : 25,
            width: double.infinity,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(value,
                  style: TextStyle(
                      fontSize: RUi.wide(context) ? 26 : 21,
                      height: 1.2,
                      fontWeight: FontWeight.w900,
                      color: ExpressColors.text)),
            ),
          ),
          SizedBox(
            height: 17,
            child: Text(hint ?? ' ',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    fontSize: 12, height: 1.4, fontWeight: FontWeight.w600, color: hintColor ?? ExpressColors.textFaint)),
          ),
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
          child: Container(
            height: 34,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Center(
              widthFactor: 1,
              child: Text(text,
                  style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: selected ? Colors.white : ExpressColors.textSoft)),
            ),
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
          Container(
            height: 8,
            width: double.infinity,
            decoration: BoxDecoration(color: ExpressColors.raised, borderRadius: BorderRadius.circular(9)),
            alignment: Alignment.centerLeft,
            child: FractionallySizedBox(
              widthFactor: fraction.clamp(0, 1).toDouble(),
              heightFactor: 1,
              child: DecoratedBox(
                  decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(9))),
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
