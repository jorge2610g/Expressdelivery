import 'package:flutter/material.dart';

import 'core/runtime_channel.dart';
import 'design/express_skeleton.dart';
import 'design/passenger_palette.dart';
import 'driver_notice_sheet.dart';
import 'money_format.dart';

/// Piezas de las páginas del conductor (maqueta, pantallas 5 a 10): cabecera
/// blanca, fondo gris y tarjetas blancas con filas.

/// «$ 1.500» en Chile y «Bs 12» en Bolivia.
String driverMoney(Object? value, Object? currency) {
  final amount = expressMoneyDouble(value) ?? 0;
  final text = expressMoney(amount.abs(), currency);
  final shown =
      text.startsWith('CLP ') ? '\$ ${text.substring(4)}' : text;
  return amount < 0 ? '− $shown' : shown;
}

enum DriverTone { blue, ok, wait, bad, off }

(Color, Color) driverToneColors(BuildContext context, DriverTone tone) {
  final dark = PassengerPalette.isDark(context);
  return switch (tone) {
    DriverTone.blue => (
        PassengerPalette.accentSoft(context),
        PassengerPalette.accent(context)
      ),
    DriverTone.ok => dark
        ? (const Color(0xFF12301F), const Color(0xFF86EFAC))
        : (PassengerPalette.greenLight, const Color(0xFF0F7A37)),
    DriverTone.wait => dark
        ? (const Color(0xFF3A2C10), const Color(0xFFFCD34D))
        : (const Color(0xFFFEF3C7), const Color(0xFF92400E)),
    DriverTone.bad => dark
        ? (const Color(0xFF3B1715), const Color(0xFFFCA5A5))
        : (PassengerPalette.redLight, const Color(0xFFB42318)),
    DriverTone.off => (
        PassengerPalette.soft(context),
        PassengerPalette.muted(context)
      ),
  };
}

class DriverPageAction {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool active;
  const DriverPageAction(this.icon, this.label, this.onTap,
      {this.active = false});
}

/// Página del conductor. [children] van separados 12 px.
class DriverPage extends StatelessWidget {
  final String title;
  final List<DriverPageAction> actions;
  final Future<void> Function()? onRefresh;
  final ScrollController? controller;
  final List<Widget> children;

  /// Contenido que ocupa toda la página (cargando).
  final Widget? body;

  /// Deja sitio para la barra inferior flotante.
  final bool tabBar;

  /// Botón fijo abajo (guardar).
  final Widget? bottom;
  const DriverPage({
    super.key,
    required this.title,
    this.actions = const [],
    this.onRefresh,
    this.controller,
    this.children = const [],
    this.body,
    this.tabBar = true,
    this.bottom,
  });

  @override
  Widget build(BuildContext context) {
    final text = PassengerPalette.text(context);
    final list = ListView.separated(
      controller: controller,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(
        14,
        14,
        14,
        tabBar
            ? passengerBarInset(context)
            : 24 + MediaQuery.paddingOf(context).bottom,
      ),
      itemCount: children.length,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (_, i) => children[i],
    );
    return Scaffold(
      bottomNavigationBar: bottom,
      backgroundColor: PassengerPalette.isDark(context)
          ? const Color(0xFF0B0B0B)
          : PassengerPalette.gray,
      appBar: AppBar(
        backgroundColor: PassengerPalette.surface(context),
        surfaceTintColor: PassengerPalette.surface(context),
        foregroundColor: text,
        elevation: 0,
        scrolledUnderElevation: 0,
        toolbarHeight: 60,
        titleSpacing: ModalRoute.of(context)?.impliesAppBarDismissal ?? false
            ? 0
            : 18,
        title: Text(
          title,
          style: TextStyle(
              color: text, fontSize: 22, fontWeight: FontWeight.w900),
        ),
        actions: [
          for (final a in actions)
            IconButton(
              tooltip: a.label,
              onPressed: a.onTap,
              style: IconButton.styleFrom(
                minimumSize: const Size(48, 48),
                backgroundColor: a.active
                    ? PassengerPalette.accentSoft(context)
                    : Colors.transparent,
                foregroundColor:
                    a.active ? PassengerPalette.accent(context) : text,
              ),
              icon: Icon(a.icon),
            ),
          const SizedBox(width: 6),
        ],
      ),
      body: body ??
          (onRefresh == null
              ? list
              : RefreshIndicator(onRefresh: onRefresh!, child: list)),
    );
  }
}

/// Título de sección.
class DriverHeading extends StatelessWidget {
  final String text;
  const DriverHeading(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
        child: Semantics(
          header: true,
          child: Text(
            text,
            style: TextStyle(
              color: PassengerPalette.text(context),
              fontSize: 16.5,
              fontWeight: FontWeight.w900,
            ),
          ),
        ),
      );
}

class DriverText extends StatelessWidget {
  final String text;
  const DriverText(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Text(
          text,
          style: TextStyle(
            color: PassengerPalette.muted(context),
            fontSize: 13.5,
            height: 1.4,
          ),
        ),
      );
}

class DriverChip extends StatelessWidget {
  final String text;
  final DriverTone tone;
  const DriverChip(this.text, {super.key, this.tone = DriverTone.off});

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = driverToneColors(context, tone);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration:
          BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12)),
      child: Text(
        text,
        style: TextStyle(
            color: fg, fontSize: 12.5, height: 1.2, fontWeight: FontWeight.w800),
      ),
    );
  }
}

/// Fila de una tarjeta: icono, textos y, a la derecha, monto o etiqueta.
class DriverRow extends StatelessWidget {
  final IconData icon;

  /// Icono gris sin cuadro.
  final bool plain;
  final DriverTone tone;
  final String title;
  final String? subtitle;
  final String? subtitle2;
  final String? value;
  final bool valueGreen;
  final String? chip;
  final DriverTone chipTone;
  final VoidCallback? onTap;
  final bool chevron;
  final bool danger;
  final bool selected;

  /// Con valor, la fila es un interruptor.
  final bool? switchOn;

  /// Muestra el subtítulo entero en vez de cortarlo en dos líneas.
  final bool fullText;
  const DriverRow({
    super.key,
    required this.icon,
    this.plain = false,
    this.tone = DriverTone.blue,
    required this.title,
    this.subtitle,
    this.subtitle2,
    this.value,
    this.valueGreen = false,
    this.chip,
    this.chipTone = DriverTone.off,
    this.onTap,
    this.chevron = false,
    this.danger = false,
    this.selected = false,
    this.switchOn,
    this.fullText = false,
  });

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = driverToneColors(context, tone);
    final text = PassengerPalette.text(context);
    final muted = PassengerPalette.muted(context);
    // Con letra grande la etiqueta baja para no estrujar el título.
    final big = MediaQuery.textScalerOf(context).scale(10) > 12.5;
    Widget line(String value) => Text(
          value,
          maxLines: fullText ? null : 2,
          overflow: fullText ? null : TextOverflow.ellipsis,
          style: TextStyle(color: muted, fontSize: 13, height: 1.35),
        );
    return Semantics(
      selected: selected ? true : null,
      toggled: switchOn,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: subtitle == null ? 60 : 72),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              children: [
                if (plain)
                  SizedBox(
                    width: 28,
                    child: Icon(icon,
                        size: 24, color: danger ? PassengerPalette.red : muted),
                  )
                else
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                        color: bg, borderRadius: BorderRadius.circular(14)),
                    child: Icon(icon, size: 24, color: fg),
                  ),
                const SizedBox(width: 13),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          color: danger ? PassengerPalette.red : text,
                          fontSize: 16,
                          height: 1.25,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      if (subtitle != null) line(subtitle!),
                      if (subtitle2 != null) line(subtitle2!),
                      if (chip != null && big) ...[
                        const SizedBox(height: 6),
                        DriverChip(chip!, tone: chipTone),
                      ],
                    ],
                  ),
                ),
                if (value != null || (chip != null && !big)) ...[
                  const SizedBox(width: 10),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      if (value != null)
                        Text(
                          value!,
                          style: TextStyle(
                            color: valueGreen
                                ? driverToneColors(context, DriverTone.ok).$2
                                : text,
                            fontSize: 16,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      if (chip != null && !big) ...[
                        if (value != null) const SizedBox(height: 5),
                        DriverChip(chip!, tone: chipTone),
                      ],
                    ],
                  ),
                ],
                if (switchOn != null) ...[
                  const SizedBox(width: 10),
                  ExcludeSemantics(
                    child: Switch(
                      value: switchOn!,
                      activeThumbColor: Colors.white,
                      activeTrackColor: PassengerPalette.blue,
                      onChanged: onTap == null ? null : (_) => onTap!(),
                    ),
                  ),
                ],
                if (chevron) ...[
                  const SizedBox(width: 6),
                  Icon(Icons.chevron_right_rounded, color: muted),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Aviso con color, y un botón si lleva a resolverlo.
class DriverBanner extends StatelessWidget {
  final DriverTone tone;
  final IconData icon;
  final String title;
  final String? text;
  final String? action;
  final VoidCallback? onAction;

  /// Segunda salida, en texto, junto a la acción principal.
  final String? secondary;
  final VoidCallback? onSecondary;
  const DriverBanner({
    super.key,
    required this.tone,
    required this.icon,
    required this.title,
    this.text,
    this.action,
    this.onAction,
    this.secondary,
    this.onSecondary,
  });

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = driverToneColors(context, tone);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration:
          BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 23, color: fg),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: fg,
                    fontSize: 15.5,
                    height: 1.3,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                if (text != null) ...[
                  const SizedBox(height: 3),
                  Text(text!,
                      style: TextStyle(color: fg, fontSize: 13.5, height: 1.4)),
                ],
                if (action != null || secondary != null) ...[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (action != null)
                        FilledButton(
                          onPressed: onAction,
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(0, 48),
                            backgroundColor: PassengerPalette.blue,
                            foregroundColor: Colors.white,
                            shape: const StadiumBorder(),
                          ),
                          child: Text(action!,
                              style: const TextStyle(
                                  fontSize: 14.5, fontWeight: FontWeight.w800)),
                        ),
                      if (secondary != null)
                        TextButton(
                          onPressed: onSecondary,
                          style: TextButton.styleFrom(
                            minimumSize: const Size(0, 48),
                            // Sola, queda alineada con el texto del aviso.
                            padding: action == null ? EdgeInsets.zero : null,
                            foregroundColor: fg,
                          ),
                          child: Text(secondary!,
                              style: const TextStyle(
                                  fontSize: 14.5, fontWeight: FontWeight.w800)),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Selector de una sola opción en una pastilla gris.
class DriverSegments<T> extends StatelessWidget {
  final List<(T, String)> options;
  final T? value;
  final ValueChanged<T> onChanged;
  const DriverSegments({
    super.key,
    required this.options,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final dark = PassengerPalette.isDark(context);
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: dark ? const Color(0xFF26282D) : const Color(0xFFE5E7EB),
        borderRadius: BorderRadius.circular(28),
      ),
      child: Row(
        children: [
          for (final (key, label) in options)
            Expanded(
              child: Semantics(
                button: true,
                selected: key == value,
                child: Material(
                  color: key == value
                      ? PassengerPalette.blue
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(24),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(24),
                    onTap: () => onChanged(key),
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 48),
                      alignment: Alignment.center,
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          label,
                          maxLines: 1,
                          style: TextStyle(
                            color: key == value
                                ? Colors.white
                                : PassengerPalette.text(context),
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

enum DriverValue { normal, total, danger }

/// Tarjeta de dato y valor.
class DriverValues extends StatelessWidget {
  final List<(String, String, DriverValue)> rows;
  const DriverValues(this.rows, {super.key});

  @override
  Widget build(BuildContext context) => LayoutBuilder(
      builder: (context, box) => DriverSheetCard(
        children: [
          for (final (label, value, kind) in rows)
            Container(
              constraints: const BoxConstraints(minHeight: 46),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      label,
                      style: TextStyle(
                        color: PassengerPalette.text(context),
                        fontSize: kind == DriverValue.total ? 16.5 : 15,
                        fontWeight: kind == DriverValue.total
                            ? FontWeight.w900
                            : FontWeight.w500,
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: box.maxWidth * .5),
                    child: Text(
                      value,
                      textAlign: TextAlign.right,
                      style: TextStyle(
                        color: switch (kind) {
                          DriverValue.total => PassengerPalette.accent(context),
                          DriverValue.danger =>
                            driverToneColors(context, DriverTone.bad).$2,
                          _ => PassengerPalette.text(context),
                        },
                        fontSize: kind == DriverValue.total ? 16.5 : 15,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ));
}

/// Icono en círculo, título y explicación: vacío o resultado.
class DriverBadgeMessage extends StatelessWidget {
  final IconData icon;
  final String title;
  final String text;
  final DriverTone tone;
  const DriverBadgeMessage({
    super.key,
    required this.icon,
    required this.title,
    required this.text,
    this.tone = DriverTone.blue,
  });

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = driverToneColors(context, tone);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 14, 12, 10),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 76,
            height: 76,
            decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
            child: Icon(icon, size: 38, color: fg),
          ),
          const SizedBox(height: 10),
          Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: PassengerPalette.text(context),
              fontSize: 22,
              height: 1.2,
              fontWeight: FontWeight.w900,
            ),
          ),
          if (text.isNotEmpty) const SizedBox(height: 6),
          if (text.isNotEmpty) Text(
            text,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: PassengerPalette.muted(context),
              fontSize: 14,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }
}

/// Tarjeta azul con el monto principal.
class DriverHero extends StatelessWidget {
  final String label;
  final String amount;
  final List<String> lines;
  final List<Widget> actions;
  const DriverHero({
    super.key,
    required this.label,
    required this.amount,
    this.lines = const [],
    this.actions = const [],
  });

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
        decoration: BoxDecoration(
          color: PassengerPalette.blueDark,
          borderRadius: BorderRadius.circular(24),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label,
                style: const TextStyle(
                    color: PassengerPalette.blueLight, fontSize: 14)),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                amount,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 38,
                  height: 1.15,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
            for (final line in lines)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(line,
                    style: const TextStyle(
                        color: PassengerPalette.blueLight, fontSize: 14)),
              ),
            if (actions.isNotEmpty) ...[
              const SizedBox(height: 14),
              Row(
                children: [
                  for (var i = 0; i < actions.length; i++) ...[
                    if (i > 0) const SizedBox(width: 10),
                    Expanded(child: actions[i]),
                  ],
                ],
              ),
            ],
          ],
        ),
      );
}

/// Botón blanco de la tarjeta azul.
class DriverHeroButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onPressed;
  const DriverHeroButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) => FilledButton(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(50),
          padding: const EdgeInsets.symmetric(horizontal: 10),
          backgroundColor: Colors.white,
          foregroundColor: PassengerPalette.blue,
          disabledBackgroundColor: const Color(0x66FFFFFF),
          disabledForegroundColor: PassengerPalette.blueDark,
          shape: const StadiumBorder(),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 21),
            const SizedBox(width: 7),
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(label,
                    style: const TextStyle(
                        fontSize: 15.5, fontWeight: FontWeight.w900)),
              ),
            ),
          ],
        ),
      );
}

/// Dos datos lado a lado.
class DriverTiles extends StatelessWidget {
  final List<(String, String)> tiles;
  const DriverTiles(this.tiles, {super.key});

  @override
  Widget build(BuildContext context) => IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < tiles.length; i++) ...[
              if (i > 0) const SizedBox(width: 10),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: PassengerPalette.surface(context),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(tiles[i].$1,
                            style: TextStyle(
                                color: PassengerPalette.muted(context),
                                fontSize: 13)),
                      ),
                      const SizedBox(height: 2),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          tiles[i].$2,
                          style: TextStyle(
                            color: PassengerPalette.text(context),
                            fontSize: 19,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      );
}

/// Campo blanco con el nombre arriba.
class DriverField extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final String? hint;
  final TextInputType? keyboardType;
  final TextCapitalization capitalization;
  final ValueChanged<String>? onChanged;
  final bool amount;
  final bool autofocus;
  final int? maxLength;
  const DriverField({
    super.key,
    required this.controller,
    required this.label,
    this.hint,
    this.keyboardType,
    this.capitalization = TextCapitalization.none,
    this.onChanged,
    this.amount = false,
    this.autofocus = false,
    this.maxLength,
  });

  @override
  Widget build(BuildContext context) => TextField(
        controller: controller,
        autofocus: autofocus,
        keyboardType: keyboardType,
        textCapitalization: capitalization,
        onChanged: onChanged,
        maxLength: maxLength,
        style: TextStyle(
          color: PassengerPalette.text(context),
          fontSize: amount ? 26 : 16.5,
          fontWeight: FontWeight.w800,
        ),
        decoration: driverFieldDecoration(context, label, hint: hint),
      );
}

/// Borde completo con el nombre del campo dentro, no cortando la línea.
class _FieldBorder extends OutlineInputBorder {
  const _FieldBorder({super.borderSide, super.borderRadius});

  @override
  bool get isOutline => false;

  @override
  _FieldBorder copyWith({
    BorderSide? borderSide,
    BorderRadius? borderRadius,
    double? gapPadding,
  }) =>
      _FieldBorder(
        borderSide: borderSide ?? this.borderSide,
        borderRadius: borderRadius ?? this.borderRadius,
      );

  @override
  _FieldBorder scale(double t) => _FieldBorder(
        borderSide: borderSide.scale(t),
        borderRadius: borderRadius * t,
      );

  @override
  ShapeBorder? lerpFrom(ShapeBorder? a, double t) => a is _FieldBorder
      ? copyWith(borderSide: BorderSide.lerp(a.borderSide, borderSide, t))
      : this;

  @override
  ShapeBorder? lerpTo(ShapeBorder? b, double t) => b is _FieldBorder
      ? copyWith(borderSide: BorderSide.lerp(borderSide, b.borderSide, t))
      : this;

  @override
  void paint(
    Canvas canvas,
    Rect rect, {
    double? gapStart,
    double gapExtent = 0,
    double gapPercentage = 0,
    TextDirection? textDirection,
  }) =>
      super.paint(canvas, rect, textDirection: textDirection);
}

InputDecoration driverFieldDecoration(
  BuildContext context,
  String label, {
  String? hint,
}) {
  OutlineInputBorder border(Color color, double width) => _FieldBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: BorderSide(color: color, width: width),
      );
  final line = PassengerPalette.isDark(context)
      ? PassengerPalette.border(context)
      : PassengerPalette.fieldLine;
  return InputDecoration(
    labelText: label,
    hintText: hint,
    counterText: '',
    floatingLabelBehavior: FloatingLabelBehavior.always,
    labelStyle: TextStyle(color: PassengerPalette.muted(context)),
    hintStyle: TextStyle(
        color: PassengerPalette.muted(context), fontWeight: FontWeight.w500),
    filled: true,
    fillColor: PassengerPalette.surface(context),
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
    border: border(line, 1),
    enabledBorder: border(line, 1),
    focusedBorder: border(PassengerPalette.accent(context), 2),
  );
}

/// Título de una hoja.
class DriverSheetTitle extends StatelessWidget {
  final String text;
  const DriverSheetTitle(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 2, 4, 12),
        child: Text(
          text,
          style: TextStyle(
            color: PassengerPalette.text(context),
            fontSize: 22,
            height: 1.2,
            fontWeight: FontWeight.w900,
          ),
        ),
      );
}

/// Página que carga sus datos: esqueleto, error con «Reintentar» o contenido.
class DriverFuturePage<T> extends StatelessWidget {
  final String title;
  final Future<T> future;
  final VoidCallback onReload;
  final ExpressSkeletonKind skeleton;
  final String errorTitle;
  final List<DriverPageAction> actions;
  final List<Widget> Function(BuildContext context, T data) builder;
  const DriverFuturePage({
    super.key,
    required this.title,
    required this.future,
    required this.onReload,
    required this.errorTitle,
    required this.builder,
    this.skeleton = ExpressSkeletonKind.detail,
    this.actions = const [],
  });

  @override
  Widget build(BuildContext context) => FutureBuilder<T>(
        future: future,
        builder: (context, snapshot) {
          final waiting = snapshot.connectionState != ConnectionState.done;
          final data = snapshot.data;
          return DriverPage(
            title: title,
            tabBar: false,
            actions: [
              ...actions,
              DriverPageAction(Icons.refresh_rounded, 'Actualizar', onReload),
            ],
            onRefresh: () async => onReload(),
            body: waiting && data == null ? ExpressSkeleton(skeleton) : null,
            children: snapshot.hasError && !waiting
                ? [
                    DriverBanner(
                      tone: DriverTone.bad,
                      icon: Icons.cloud_off_rounded,
                      title: errorTitle,
                      text: ExpressRuntimeChannel.userSafeError(
                        snapshot.error,
                        fallback: 'Revisa tu conexión e inténtalo de nuevo.',
                      ),
                      action: 'Reintentar',
                      onAction: onReload,
                    ),
                  ]
                : data == null
                    ? const []
                    : builder(context, data),
          );
        },
      );
}

/// Avances con su barra: nivel, prioridad, campeonato y retos.
class DriverProgressCard extends StatelessWidget {
  final List<DriverProgress> rows;
  const DriverProgressCard(this.rows, {super.key});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 2),
        decoration: BoxDecoration(
          color: PassengerPalette.surface(context),
          borderRadius: BorderRadius.circular(22),
        ),
        child: Column(
          children: [
            for (final row in rows)
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Icon(
                          row.icon,
                          size: 19,
                          color: driverToneColors(context, row.tone).$2,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            row.label,
                            style: TextStyle(
                              color: PassengerPalette.text(context),
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 160),
                          child: Text(
                            row.value,
                            textAlign: TextAlign.right,
                            style: TextStyle(
                              color: PassengerPalette.text(context),
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 7),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: row.progress.clamp(0.0, 1.0),
                        minHeight: 8,
                        color: row.tone == DriverTone.ok
                            ? PassengerPalette.green
                            : PassengerPalette.blue,
                        backgroundColor: PassengerPalette.accentSoft(context),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      );
}

class DriverProgress {
  final IconData icon;
  final String label;
  final String value;
  final double progress;
  final DriverTone tone;
  const DriverProgress({
    required this.icon,
    required this.label,
    required this.value,
    required this.progress,
    this.tone = DriverTone.blue,
  });
}

/// Campos, botones y fichas con el aspecto del conductor dentro de formularios
/// que todavía usan los controles de Material.
class DriverFormTheme extends StatelessWidget {
  final Widget child;
  const DriverFormTheme({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final base = Theme.of(context);
    final text = PassengerPalette.text(context);
    final accent = PassengerPalette.accent(context);
    final line = PassengerPalette.isDark(context)
        ? PassengerPalette.border(context)
        : PassengerPalette.fieldLine;
    OutlineInputBorder border(Color color, [double width = 1]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide(color: color, width: width),
        );
    return Theme(
      data: base.copyWith(
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: PassengerPalette.surface(context),
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
          labelStyle: TextStyle(color: PassengerPalette.muted(context)),
          prefixIconColor: PassengerPalette.muted(context),
          border: border(line),
          enabledBorder: border(line),
          focusedBorder: border(accent, 2),
        ),
        chipTheme: base.chipTheme.copyWith(
          backgroundColor: PassengerPalette.surface(context),
          selectedColor: PassengerPalette.accentSoft(context),
          labelStyle: base.textTheme.labelLarge
              ?.copyWith(color: text, fontWeight: FontWeight.w800),
          secondaryLabelStyle: base.textTheme.labelLarge
              ?.copyWith(color: accent, fontWeight: FontWeight.w800),
          checkmarkColor: accent,
          side: BorderSide(color: line),
          shape: const StadiumBorder(),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(0, 48),
            foregroundColor: text,
            side: BorderSide(color: line),
            shape: const StadiumBorder(),
          ),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            minimumSize: const Size(0, 48),
            backgroundColor: PassengerPalette.blue,
            foregroundColor: Colors.white,
            shape: const StadiumBorder(),
          ),
        ),
      ),
      child: child,
    );
  }
}
