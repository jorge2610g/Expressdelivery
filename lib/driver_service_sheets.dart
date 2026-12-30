import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'design/passenger_palette.dart';
import 'friendly_app_error.dart';
import 'driver_notice_sheet.dart';

// Ventanas del servicio en curso del conductor (maqueta, pantalla 3): todas
// las confirmaciones usan la misma hoja inferior.

Widget _icon(BuildContext context, IconData icon, {bool danger = false}) =>
    Center(
      child: Container(
        width: 64,
        height: 64,
        decoration: BoxDecoration(
          color: danger
              ? PassengerPalette.red.withValues(alpha: .1)
              : PassengerPalette.accentSoft(context),
          shape: BoxShape.circle,
        ),
        child: Icon(
          icon,
          size: 32,
          color:
              danger ? PassengerPalette.red : PassengerPalette.accent(context),
        ),
      ),
    );

Widget _title(BuildContext context, String text) => Text(
      text,
      textAlign: TextAlign.center,
      style: TextStyle(
        color: PassengerPalette.text(context),
        fontSize: 22,
        height: 1.2,
        fontWeight: FontWeight.w900,
      ),
    );

Widget _text(BuildContext context, String text) => Text(
      text,
      textAlign: TextAlign.center,
      style: TextStyle(
        color: PassengerPalette.muted(context),
        fontSize: 14.5,
        height: 1.4,
      ),
    );

/// Pregunta de sí o no. Devuelve `true` solo con el botón principal.
Future<bool> showDriverConfirm(
  BuildContext context, {
  required IconData icon,
  required String title,
  required String message,
  required String okLabel,
  String noLabel = 'Volver',
  Widget? body,
  bool danger = false,
  bool dismissible = true,
}) async {
  final result = await showDriverSheet<bool>(
    context,
    plain: true,
    dismissible: dismissible,
    builder: (context) => [
      _icon(context, icon, danger: danger),
      const SizedBox(height: 14),
      _title(context, title),
      const SizedBox(height: 10),
      _text(context, message),
      if (body != null) ...[const SizedBox(height: 14), body],
      const SizedBox(height: 16),
      DriverSheetButton(
        label: okLabel,
        danger: danger,
        onPressed: () => Navigator.pop(context, true),
      ),
      const SizedBox(height: 10),
      DriverSheetButton(
        label: noLabel,
        outlined: true,
        onPressed: () => Navigator.pop(context, false),
      ),
    ],
  );
  return result ?? false;
}

/// La foto recién tomada, antes de enviarla. `true` = usarla, `false` = quitarla y
/// tomar otra, `null` = cerró la hoja.
Future<bool?> showDriverPhotoReview(
  BuildContext context, {
  required String title,
  required String message,
  required Uint8List? photo,
}) =>
    showDriverSheet<bool>(
      context,
      plain: true,
      builder: (context) {
        // Con pantalla chica o letra grande la foto se encoge para que se vean
        // los botones.
        final scale = MediaQuery.textScalerOf(context).scale(10) / 10;
        final height = math.max(120.0,
            math.min(360.0, MediaQuery.sizeOf(context).height - 300 * scale));
        final unreadable =
            _text(context, 'No se puede ver la vista previa de la foto.');
        return [
          _title(context, title),
          const SizedBox(height: 10),
          _text(context, message),
          const SizedBox(height: 14),
          if (photo == null)
            unreadable
          else
            Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxHeight: height),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: Image.memory(
                    photo,
                    fit: BoxFit.contain,
                    cacheWidth: 1080,
                    semanticLabel: 'Foto que tomaste',
                    errorBuilder: (_, __, ___) => unreadable,
                  ),
                ),
              ),
            ),
          const SizedBox(height: 16),
          DriverSheetButton(
            label: 'Usar esta foto',
            onPressed: () => Navigator.pop(context, true),
          ),
          const SizedBox(height: 10),
          DriverSheetButton(
            label: 'Quitar y tomar otra',
            outlined: true,
            onPressed: () => Navigator.pop(context, false),
          ),
        ];
      },
    );

/// Los botones de llegada del conductor.
enum DriverArrival { ride, parcelPickup, store, customer }

/// «Llegué» pregunta antes de enviar nada: un toque sin querer no avisa. Admite
/// una sola hoja y un solo envío a la vez.
class DriverArrivalGate {
  bool _busy = false;

  /// [stillValid] se mira al confirmar: si el servicio se canceló o cambió con
  /// la hoja abierta, no se envía.
  Future<void> run(
    BuildContext context,
    DriverArrival arrival, {
    required bool Function() stillValid,
    required Future<void> Function() send,
  }) async {
    if (_busy) return;
    _busy = true;
    try {
      // «Llegué al local» no avisa a nadie; los otros tres sí.
      final (title, message, ok) = switch (arrival) {
        DriverArrival.ride => (
            '¿Ya estás en la ubicación del pasajero?',
            'Le avisaremos que llegaste.',
            'Avisar'
          ),
        DriverArrival.parcelPickup => (
            '¿Ya estás en el punto de recogida?',
            'Avisaremos que llegaste.',
            'Avisar'
          ),
        DriverArrival.store => (
            '¿Ya estás en el local?',
            'Pasarás a retirar el pedido. No se avisa a nadie.',
            'Sí, llegué'
          ),
        DriverArrival.customer => (
            '¿Ya estás en la ubicación del cliente?',
            'Le avisaremos que llegaste.',
            'Avisar'
          ),
      };
      final confirmed = await showDriverConfirm(
        context,
        icon: Icons.location_on_rounded,
        title: title,
        message: message,
        okLabel: ok,
        noLabel: 'Cancelar',
      );
      if (!confirmed || !context.mounted || !stillValid()) return;
      await send();
    } finally {
      _busy = false;
    }
  }
}

/// Cuadro celeste con el monto grande de la ventana de cobro.
class DriverAmountBox extends StatelessWidget {
  final String label;
  final String value;
  final String detail;
  final List<Widget> extra;
  const DriverAmountBox({
    super.key,
    required this.label,
    required this.value,
    required this.detail,
    this.extra = const [],
  });

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: PassengerPalette.accentSoft(context),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(
          children: [
            Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: PassengerPalette.isDark(context)
                    ? const Color(0xFFC6DAFC)
                    : PassengerPalette.blueDark,
                fontSize: 13,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 6),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                value,
                style: TextStyle(
                  color: PassengerPalette.text(context),
                  fontSize: 36,
                  height: 1.1,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
            ...extra,
            if (detail.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                detail,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: PassengerPalette.muted(context),
                  fontSize: 14,
                  height: 1.4,
                ),
              ),
            ],
          ],
        ),
      );
}

class DriverSheetOption<T> {
  final T value;
  final IconData icon;
  final String title;
  final String? subtitle;
  final Color? color;
  final Key? key;
  const DriverSheetOption(
    this.value, {
    required this.icon,
    required this.title,
    this.subtitle,
    this.color,
    this.key,
  });
}

/// Lista de opciones: tocar una la elige.
Future<T?> showDriverOptions<T>(
  BuildContext context, {
  required String title,
  required List<DriverSheetOption<T>> options,
}) =>
    showDriverSheet<T>(
      context,
      plain: true,
      builder: (context) => [
        _title(context, title),
        const SizedBox(height: 14),
        for (final option in options) ...[
          _OptionTile(
            key: option.key,
            icon: option.icon,
            title: option.title,
            subtitle: option.subtitle,
            color: option.color,
            onTap: () => Navigator.pop(context, option.value),
          ),
          const SizedBox(height: 8),
        ],
        const SizedBox(height: 6),
        DriverSheetButton(
          label: 'Cerrar',
          outlined: true,
          onPressed: () => Navigator.pop(context),
        ),
      ],
    );

class _OptionTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final Color? color;
  final bool selected;
  final VoidCallback onTap;
  const _OptionTile({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.color,
    this.selected = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        selected: selected,
        child: Material(
          color: selected
              ? PassengerPalette.accentSoft(context)
              : PassengerPalette.surface(context),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(
              color: selected
                  ? PassengerPalette.accent(context)
                  : PassengerPalette.border(context),
              width: selected ? 2 : 1,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 56),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                child: Row(
                  children: [
                    Icon(icon,
                        size: 23,
                        color: color ?? PassengerPalette.accent(context)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: TextStyle(
                              color: PassengerPalette.text(context),
                              fontSize: 15.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          if (subtitle != null && subtitle!.isNotEmpty)
                            Text(
                              subtitle!,
                              style: TextStyle(
                                color: PassengerPalette.muted(context),
                                fontSize: 13,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
}

/// Pide un código con casillas y teclado propio. Con [submit], la hoja se
/// cierra solo si devuelve `null`; si no, muestra el error y deja reintentar.
class DriverCodeForm extends StatefulWidget {
  final String title;
  final String message;
  final int length;
  final String okLabel;
  final String incompleteError;
  final Future<String?> Function(String code)? submit;

  /// Envía el código al completar el último dígito, sin tocar el botón.
  final bool autoSubmit;
  final ValueChanged<String> onDone;
  final VoidCallback onCancel;
  const DriverCodeForm({
    super.key,
    required this.title,
    required this.message,
    required this.length,
    required this.okLabel,
    required this.incompleteError,
    this.submit,
    this.autoSubmit = false,
    required this.onDone,
    required this.onCancel,
  });

  @override
  State<DriverCodeForm> createState() => _DriverCodeFormState();
}

class _DriverCodeFormState extends State<DriverCodeForm> {
  final TextEditingController _controller = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onCode);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  String _last = '';

  void _onCode() {
    final text = _controller.text;
    if (text == _last) return; // Solo se movió el cursor.
    _last = text;
    setState(() => _error = null);
    if (widget.autoSubmit && text.length == widget.length) _send();
  }

  void _press(String digit) {
    final text = _controller.text;
    if (text.length < widget.length) _set(text + digit);
  }

  void _erase() {
    final text = _controller.text;
    if (text.isNotEmpty) _set(text.substring(0, text.length - 1));
  }

  void _set(String text) => _controller.value = TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      );

  Future<void> _send() async {
    if (_busy) return;
    final code = _controller.text.trim();
    if (!RegExp('^\\d{${widget.length}}\$').hasMatch(code)) {
      setState(() => _error = widget.incompleteError);
      return;
    }
    final submit = widget.submit;
    if (submit == null) {
      widget.onDone(code);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    String? error;
    try {
      error = await submit(code);
    } catch (e) {
      error = friendlyActionError('No se pudo entregar', e);
    }
    if (!mounted) return;
    if (error == null) {
      widget.onDone(code);
      return;
    }
    setState(() {
      _busy = false;
      _error = error;
      // Se borra para escribir el código otra vez.
      if (widget.autoSubmit) {
        _last = '';
        _controller.clear();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final text = _controller.text;
    return PopScope(
      canPop: !_busy,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _title(context, widget.title),
          const SizedBox(height: 10),
          _text(context, widget.message),
          const SizedBox(height: 14),
          Stack(
            alignment: Alignment.center,
            children: [
              ExcludeSemantics(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (var i = 0; i < widget.length; i++) ...[
                      if (i > 0) const SizedBox(width: 8),
                      Flexible(
                        child: Container(
                          width: widget.length > 4 ? 46 : 56,
                          height: 58,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              width: 2,
                              color: _error != null
                                  ? PassengerPalette.red
                                  : i == text.length
                                      ? PassengerPalette.accent(context)
                                      : PassengerPalette.isDark(context)
                                          ? PassengerPalette.border(context)
                                          : PassengerPalette.fieldLine,
                            ),
                          ),
                          child: Text(
                            i < text.length ? text[i] : '·',
                            textScaler: TextScaler.noScaling,
                            style: TextStyle(
                              color: PassengerPalette.text(context),
                              fontSize: 28,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              // Campo real, invisible: recibe el teclado físico y el pegado.
              Positioned.fill(
                child: Opacity(
                  opacity: 0,
                  alwaysIncludeSemantics: true,
                  child: Semantics(
                    label: widget.title,
                    child: TextField(
                    controller: _controller,
                    autofocus: true,
                    enabled: !_busy,
                    maxLength: widget.length,
                    keyboardType: TextInputType.none,
                    showCursor: false,
                    onSubmitted: (_) => _send(),
                    decoration: const InputDecoration(
                      counterText: '',
                      border: InputBorder.none,
                    ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (_error != null) ...[
            const SizedBox(height: 10),
            Semantics(
              liveRegion: true,
              child: Text(
                _error!,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: PassengerPalette.red,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
          const SizedBox(height: 14),
          for (final row in const [
            ['1', '2', '3'],
            ['4', '5', '6'],
            ['7', '8', '9'],
            ['', '0', '<'],
          ]) ...[
            Row(
              children: [
                for (var i = 0; i < row.length; i++) ...[
                  if (i > 0) const SizedBox(width: 8),
                  Expanded(
                    child: row[i].isEmpty
                        ? const SizedBox(height: 52)
                        : _Key(
                            label: row[i],
                            onTap: _busy
                                ? null
                                : row[i] == '<'
                                    ? _erase
                                    : () => _press(row[i]),
                          ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 8),
          ],
          const SizedBox(height: 8),
          DriverSheetButton(
            label: _busy ? 'Comprobando…' : widget.okLabel,
            onPressed: _busy ? null : _send,
          ),
          const SizedBox(height: 10),
          DriverSheetButton(
            label: 'Cancelar',
            outlined: true,
            onPressed: _busy ? null : widget.onCancel,
          ),
        ],
      ),
    );
  }
}

class _Key extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;
  const _Key({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: label == '<' ? 'Borrar' : null,
        child: Material(
          color: PassengerPalette.soft(context),
          borderRadius: BorderRadius.circular(16),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            // El campo conserva el foco para el teclado físico.
            canRequestFocus: false,
            onTap: onTap,
            child: SizedBox(
              height: 52,
              child: Center(
                child: label == '<'
                    ? Icon(Icons.backspace_outlined,
                        size: 23, color: PassengerPalette.text(context))
                    : Text(
                        label,
                        textScaler: TextScaler.noScaling,
                        style: TextStyle(
                          color: PassengerPalette.text(context),
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
              ),
            ),
          ),
        ),
      );
}

/// Motivo de cancelación del conductor. `null` = no cancela. [warning] avisa
/// en rojo lo que pasa al cancelar.
Future<String?> showDriverCancelReason(BuildContext context, String service,
        {String? warning}) =>
    showDriverSheet<String>(
      context,
      plain: true,
      builder: (context) =>
          [_CancelForm(service: service, warning: warning)],
    );

class _CancelForm extends StatefulWidget {
  final String service;
  final String? warning;
  const _CancelForm({required this.service, this.warning});

  @override
  State<_CancelForm> createState() => _CancelFormState();
}

class _CancelFormState extends State<_CancelForm> {
  static const _other = 'Otro motivo';
  static const _reasons = [
    'Cambié de planes',
    'El tiempo de espera es muy largo',
    'Elegí mal el origen o destino',
    'Problema con la tarifa',
    _other,
  ];
  final TextEditingController _controller = TextEditingController();
  String? _selected;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _title(context, 'Cancelar ${widget.service}'),
          const SizedBox(height: 10),
          _text(context, 'Puedes cancelar ahora. El motivo es opcional.'),
          const SizedBox(height: 14),
          for (final reason in _reasons) ...[
            _OptionTile(
              icon: _selected == reason
                  ? Icons.radio_button_checked_rounded
                  : Icons.radio_button_off_rounded,
              title: reason,
              selected: _selected == reason,
              onTap: () => setState(() => _selected = reason),
            ),
            const SizedBox(height: 8),
          ],
          if (_selected == _other) ...[
            _CommentField(
              controller: _controller,
              hint: 'Escribe el motivo (opcional)',
            ),
            const SizedBox(height: 8),
          ],
          const SizedBox(height: 8),
          if (widget.warning != null) ...[
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: PassengerPalette.red.withValues(alpha: .1),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: PassengerPalette.red),
              ),
              child: Text(
                widget.warning!,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: PassengerPalette.red,
                  fontSize: 14,
                  height: 1.4,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(height: 12),
          ],
          DriverSheetButton(
            label: 'Cancelar ahora',
            danger: true,
            onPressed: () {
              final custom = _controller.text.trim();
              Navigator.pop(
                context,
                _selected == _other && custom.isNotEmpty
                    ? custom
                    : _selected ?? 'Cancelado por el conductor',
              );
            },
          ),
          const SizedBox(height: 10),
          DriverSheetButton(
            label: 'Seguir ${widget.service}',
            outlined: true,
            onPressed: () => Navigator.pop(context),
          ),
        ],
      );
}

class _CommentField extends StatelessWidget {
  final TextEditingController controller;
  final String hint;
  const _CommentField({required this.controller, required this.hint});

  @override
  Widget build(BuildContext context) {
    OutlineInputBorder border(Color color) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: color),
        );
    return TextField(
      controller: controller,
      maxLines: 3,
      style: TextStyle(color: PassengerPalette.text(context), fontSize: 15),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(color: PassengerPalette.muted(context)),
        enabledBorder: border(PassengerPalette.isDark(context)
            ? PassengerPalette.border(context)
            : PassengerPalette.fieldLine),
        focusedBorder: border(PassengerPalette.accent(context)),
      ),
    );
  }
}

/// Calificar al pasajero o al cliente del envío. [submit] devuelve `null` si
/// se guardó o el mensaje de error. Devuelve `true` si quedó guardada.
Future<bool> showDriverRatingSheet(
  BuildContext context, {
  required String title,
  required Future<String?> Function(int score, String? comment) submit,
}) async =>
    await showDriverSheet<bool>(
      context,
      plain: true,
      builder: (context) => [_RatingForm(title: title, submit: submit)],
    ) ??
    false;

class _RatingForm extends StatefulWidget {
  final String title;
  final Future<String?> Function(int score, String? comment) submit;
  const _RatingForm({required this.title, required this.submit});

  @override
  State<_RatingForm> createState() => _RatingFormState();
}

class _RatingFormState extends State<_RatingForm> {
  final TextEditingController _comment = TextEditingController();
  int _score = 5;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final comment = _comment.text.trim();
    final error = await widget.submit(_score, comment.isEmpty ? null : comment);
    if (!mounted) return;
    if (error == null) {
      Navigator.pop(context, true);
      return;
    }
    setState(() {
      _busy = false;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _title(context, widget.title),
          const SizedBox(height: 10),
          _text(
            context,
            'La calificación es privada: la otra persona no verá quién la '
            'envió y no recibirá un push.',
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 1; i <= 5; i++)
                Flexible(
                  child: IconButton(
                    tooltip: i == 1 ? '1 estrella' : '$i estrellas',
                    constraints:
                        const BoxConstraints(minWidth: 52, minHeight: 52),
                    padding: EdgeInsets.zero,
                    onPressed: () => setState(() => _score = i),
                    icon: Icon(
                      i <= _score
                          ? Icons.star_rounded
                          : Icons.star_outline_rounded,
                      color: const Color(0xFFF5A623),
                      size: 42,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          _CommentField(
            controller: _comment,
            hint: 'Cuéntanos cómo fue el servicio',
          ),
          if (_error != null) ...[
            const SizedBox(height: 10),
            Text(
              _error!,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: PassengerPalette.red,
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
          const SizedBox(height: 16),
          DriverSheetButton(
            label: 'Enviar calificación',
            onPressed: _busy ? null : _send,
          ),
          const SizedBox(height: 10),
          DriverSheetButton(
            label: 'Después',
            outlined: true,
            onPressed: _busy ? null : () => Navigator.pop(context, false),
          ),
        ],
      );
}
