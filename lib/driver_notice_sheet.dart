import 'package:flutter/material.dart';

import 'design/passenger_palette.dart';

/// Fila de una hoja de aviso: icono y texto, o título y monto.
class DriverNoticeRow {
  final IconData? icon;
  final String text;
  final String? value;
  const DriverNoticeRow(this.text, {this.icon, this.value});
}

/// Hoja única de los avisos del conductor (maqueta, pantalla 11): motivo,
/// explicación y un botón que lleva a resolverlo. Devuelve `true` solo si toca
/// el botón principal.
Future<bool> showDriverNotice(
  BuildContext context, {
  required IconData icon,
  required String title,
  required String message,
  required String primaryLabel,
  String? secondaryLabel = 'Ahora no',
  bool danger = false,
  List<DriverNoticeRow> rows = const [],
}) async {
  final result = await showDriverSheet<bool>(
    context,
    builder: (context) {
      final color = danger ? PassengerPalette.red : PassengerPalette.accent(context);
      return [
        Center(
          child: Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: danger
                  ? PassengerPalette.red.withValues(alpha: .1)
                  : PassengerPalette.accentSoft(context),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 38, color: color),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          title,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: PassengerPalette.text(context),
            fontSize: 24,
            height: 1.2,
            fontWeight: FontWeight.w900,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          message,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: PassengerPalette.muted(context),
            fontSize: 14.5,
            height: 1.4,
          ),
        ),
        if (rows.isNotEmpty) ...[
          const SizedBox(height: 14),
          DriverSheetCard(
            children: [
              for (final row in rows)
                Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  child: Row(
                    children: [
                      if (row.icon != null) ...[
                        DriverIconBox(row.icon!),
                        const SizedBox(width: 12),
                      ],
                      Expanded(
                        child: Text(
                          row.text,
                          style: TextStyle(
                            color: PassengerPalette.text(context),
                            fontSize: 15,
                            fontWeight: row.value == null
                                ? FontWeight.w800
                                : FontWeight.w600,
                          ),
                        ),
                      ),
                      if (row.value != null)
                        Text(
                          row.value!,
                          style: TextStyle(
                            color: PassengerPalette.text(context),
                            fontSize: 16,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ],
        const SizedBox(height: 16),
        DriverSheetButton(
          label: primaryLabel,
          onPressed: () => Navigator.pop(context, true),
        ),
        if (secondaryLabel != null) ...[
          const SizedBox(height: 10),
          DriverSheetButton(
            label: secondaryLabel,
            outlined: true,
            onPressed: () => Navigator.pop(context, false),
          ),
        ],
      ];
    },
  );
  return result ?? false;
}

/// Pregunta «¿Cómo quieres conectarte?» (Moto Express o Moto Plus). Devuelve
/// `economy`, `comfort` o `null` si cancela.
Future<String?> showDriverMotoModeSheet(
  BuildContext context, {
  required bool comfort,
}) {
  var plus = comfort;
  var accepted = false;
  return showDriverSheet<String>(
    context,
    dismissible: false,
    builder: (context) => [
      StatefulBuilder(
        builder: (context, setLocal) {
          Widget option(bool value, IconData icon, String title, String text) =>
              InkWell(
                onTap: () => setLocal(() => plus = value),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  child: Row(
                    children: [
                      DriverIconBox(icon),
                      const SizedBox(width: 12),
                      Expanded(
                        child: DriverTwoLines(title: title, subtitle: text),
                      ),
                      if (plus == value) ...[
                        const SizedBox(width: 8),
                        const _Chip('Elegido'),
                      ],
                    ],
                  ),
                ),
              );
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '¿Cómo quieres conectarte?',
                style: TextStyle(
                  color: PassengerPalette.text(context),
                  fontSize: 19,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Moto Plus se ofrece de 6:00 a 18:00.',
                style: TextStyle(
                  color: PassengerPalette.muted(context),
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 12),
              DriverSheetCard(
                children: [
                  Semantics(
                    selected: !plus,
                    child: option(false, Icons.two_wheeler_rounded,
                        'Moto Express', 'Con o sin sombrilla. Precio económico.'),
                  ),
                  Semantics(
                    selected: plus,
                    child: option(true, Icons.beach_access_rounded, 'Moto Plus',
                        'Solo si tu moto tiene sombrilla. Tarifa Plus.'),
                  ),
                ],
              ),
              if (plus) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEF3C7),
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: const Text(
                    'Regla de Moto Plus: si un pasajero reporta que tu '
                    'moto no tenía sombrilla, tu cuenta puede quedar '
                    'inhabilitada para Moto Plus. Verifica que la tengas '
                    'antes de conectarte.',
                    style: TextStyle(
                      color: Color(0xFF7C2D12),
                      fontSize: 13.5,
                      height: 1.4,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                DriverSheetCard(
                  children: [
                    CheckboxListTile(
                      controlAffinity: ListTileControlAffinity.leading,
                      value: accepted,
                      onChanged: (v) => setLocal(() => accepted = v == true),
                      title: Text(
                        'Mi moto tiene sombrilla y acepto la regla.',
                        style: TextStyle(
                          color: PassengerPalette.text(context),
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 16),
              DriverSheetButton(
                label: plus
                    ? 'Conectarme como Moto Plus'
                    : 'Conectarme como Moto Express',
                onPressed: plus && !accepted
                    ? null
                    : () => Navigator.pop(context, plus ? 'comfort' : 'economy'),
              ),
              const SizedBox(height: 10),
              DriverSheetButton(
                label: 'Cancelar',
                outlined: true,
                onPressed: () => Navigator.pop(context),
              ),
            ],
          );
        },
      ),
    ],
  );
}

/// Hoja inferior gris del conductor: crece con su contenido y se desliza solo
/// si no cabe.
Future<T?> showDriverSheet<T>(
  BuildContext context, {
  required List<Widget> Function(BuildContext context) builder,
  bool dismissible = true,

  /// Fondo blanco (ventanas del servicio en curso) en vez de gris.
  bool plain = false,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    isDismissible: dismissible,
    enableDrag: dismissible,
    backgroundColor: plain
        ? PassengerPalette.surface(context)
        : PassengerPalette.isDark(context)
            ? const Color(0xFF0B0B0B)
            : PassengerPalette.gray,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    clipBehavior: Clip.antiAlias,
    builder: (sheetContext) => SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
            16, 10, 16, 18 + MediaQuery.viewInsetsOf(sheetContext).bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 44,
                height: 5,
                decoration: BoxDecoration(
                  color: PassengerPalette.isDark(sheetContext)
                      ? const Color(0xFF4B5563)
                      : PassengerPalette.fieldLine,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
            const SizedBox(height: 14),
            ...builder(sheetContext),
          ],
        ),
      ),
    ),
  );
}

/// Tarjeta blanca con sus filas separadas por una línea.
class DriverSheetCard extends StatelessWidget {
  final List<Widget> children;
  const DriverSheetCard({super.key, required this.children});

  @override
  Widget build(BuildContext context) => Material(
        color: PassengerPalette.surface(context),
        borderRadius: BorderRadius.circular(22),
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0)
                Divider(height: 1, color: PassengerPalette.border(context)),
              children[i],
            ],
          ],
        ),
      );
}

/// Icono azul en su cuadro celeste.
class DriverIconBox extends StatelessWidget {
  final IconData icon;
  final double size;
  const DriverIconBox(this.icon, {super.key, this.size = 40});

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: PassengerPalette.accentSoft(context),
          borderRadius: BorderRadius.circular(size * .32),
        ),
        child: Icon(icon, size: size * .57, color: PassengerPalette.accent(context)),
      );
}

class DriverTwoLines extends StatelessWidget {
  final String title;
  final String subtitle;
  final double titleSize;
  const DriverTwoLines({
    super.key,
    required this.title,
    required this.subtitle,
    this.titleSize = 15.5,
  });

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            title,
            style: TextStyle(
              color: PassengerPalette.text(context),
              fontSize: titleSize,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 1),
          Text(
            subtitle,
            style: TextStyle(
              color: PassengerPalette.muted(context),
              fontSize: 12.5,
              height: 1.3,
            ),
          ),
        ],
      );
}

/// Botón de las hojas: azul relleno o blanco con borde.
class DriverSheetButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final bool outlined;
  final IconData? icon;

  /// Rojo: cancelar o SOS.
  final bool danger;
  const DriverSheetButton({
    super.key,
    this.danger = false,
    required this.label,
    required this.onPressed,
    this.outlined = false,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    const shape = StadiumBorder();
    const size = Size.fromHeight(52);
    const text = TextStyle(fontSize: 16, fontWeight: FontWeight.w800);
    final child = Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (icon != null) ...[Icon(icon, size: 23), const SizedBox(width: 9)],
        Flexible(
            child: Text(label, textAlign: TextAlign.center, style: text)),
      ],
    );
    return outlined
        ? OutlinedButton(
            style: OutlinedButton.styleFrom(
              minimumSize: size,
              shape: shape,
              backgroundColor: PassengerPalette.surface(context),
              foregroundColor:
                  danger ? PassengerPalette.red : PassengerPalette.text(context),
              side: BorderSide(
                color: danger
                    ? PassengerPalette.red
                    : PassengerPalette.isDark(context)
                    ? PassengerPalette.border(context)
                    : PassengerPalette.fieldLine,
              ),
            ),
            onPressed: onPressed,
            child: child,
          )
        : FilledButton(
            style: FilledButton.styleFrom(
              minimumSize: size,
              shape: shape,
              backgroundColor:
                  danger ? PassengerPalette.red : PassengerPalette.blue,
              foregroundColor: Colors.white,
            ),
            onPressed: onPressed,
            child: child,
          );
  }
}

class _Chip extends StatelessWidget {
  final String text;
  const _Chip(this.text);

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: PassengerPalette.accentSoft(context),
          borderRadius: BorderRadius.circular(99),
        ),
        child: Text(
          text,
          style: TextStyle(
            color: PassengerPalette.accent(context),
            fontSize: 12.5,
            fontWeight: FontWeight.w900,
          ),
        ),
      );
}
