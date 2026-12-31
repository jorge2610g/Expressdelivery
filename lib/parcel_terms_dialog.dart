import 'parcel_wording.dart';
import 'package:flutter/material.dart';

import 'design/express_tokens.dart';
import 'design/passenger_palette.dart';

typedef _P = PassengerPalette;

/// Condiciones que el pasajero acepta al entrar a Envíos. Devuelve true solo si
/// marcó la casilla y aceptó; «Volver» y el botón atrás devuelven false. Tocar
/// fuera no la cierra.
Future<bool> showParcelTermsDialog(BuildContext context) async =>
    await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const ParcelTermsDialog(),
    ) ??
    false;

class ParcelTermsDialog extends StatefulWidget {
  const ParcelTermsDialog({super.key});

  @override
  State<ParcelTermsDialog> createState() => _ParcelTermsDialogState();
}

class _ParcelTermsDialogState extends State<ParcelTermsDialog> {
  bool _accepted = false;

  @override
  Widget build(BuildContext context) {
    final dark = _P.isDark(context);
    final panama = ExpressParcelWording.isPanama();
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      backgroundColor: _P.surface(context),
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                header: true,
                child: Text(
                  panama
                      ? 'Antes de hacer tu mandado'
                      : 'Antes de enviar tu paquete',
                  style: ExpressType.title.copyWith(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: _P.text(context),
                  ),
                ),
              ),
              const _Rule(
                // Sin ícono: la pesa dibujada.
                title: 'Máximo 10 kilos',
                text: 'El conductor solo puede llevar algo pequeño y '
                    'fácil de cargar.',
              ),
              Divider(height: 1, color: _P.border(context)),
              _Rule(
                icon: Icons.description_outlined,
                title: panama ? 'Qué puedes mandar' : 'Qué puedes enviar',
                text: 'Documentos, llaves, ropa o una caja pequeña bien '
                    'cerrada.',
              ),
              Divider(height: 1, color: _P.border(context)),
              _Rule(
                icon: Icons.block_rounded,
                title: panama
                    ? 'Está prohibido mandar'
                    : 'Está prohibido enviar',
                text: 'Drogas, armas, explosivos, productos inflamables o '
                    'cualquier cosa ilegal.',
                forbidden: true,
              ),
              const SizedBox(height: 4),
              MergeSemantics(
                child: Semantics(
                  checked: _accepted,
                  child: Material(
                    color: _P.soft(context),
                    borderRadius: BorderRadius.circular(14),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      key: const ValueKey('parcel-terms-check'),
                      onTap: () => setState(() => _accepted = !_accepted),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              width: 24,
                              height: 24,
                              decoration: BoxDecoration(
                                color: _accepted
                                    ? _P.blue
                                    : _P.surface(context),
                                borderRadius: BorderRadius.circular(7),
                                border: Border.all(
                                  width: 2,
                                  color:
                                      _accepted ? _P.blue : _P.disabledInk,
                                ),
                              ),
                              child: _accepted
                                  ? const Icon(Icons.check_rounded,
                                      size: 18, color: Colors.white)
                                  : null,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                'Acepto las condiciones: mi paquete pesa 10 '
                                'kilos o menos y no lleva nada prohibido.',
                                style: ExpressType.body.copyWith(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: _P.text(context),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _accepted
                    ? () => Navigator.of(context).pop(true)
                    : null,
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                  padding: const EdgeInsets.symmetric(
                      horizontal: 16, vertical: 12),
                  backgroundColor: _P.blue,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor:
                      dark ? _P.border(context) : _P.line,
                  disabledForegroundColor:
                      dark ? _P.muted(context) : _P.disabledInk,
                  shape: const StadiumBorder(),
                  textStyle: ExpressType.bodyStrong.copyWith(fontSize: 16),
                ),
                child: const Text('Aceptar y continuar',
                    textAlign: TextAlign.center),
              ),
              const SizedBox(height: 4),
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                style: TextButton.styleFrom(
                  minimumSize: const Size.fromHeight(44),
                  foregroundColor: _P.accent(context),
                ),
                child: const Text('Volver'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Rule extends StatelessWidget {
  final IconData? icon;
  final String title;
  final String text;
  final bool forbidden;
  const _Rule({
    this.icon,
    required this.title,
    required this.text,
    this.forbidden = false,
  });

  @override
  Widget build(BuildContext context) {
    final ink = forbidden ? _P.red : _P.accent(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: forbidden
                  ? (_P.isDark(context)
                      ? _P.red.withValues(alpha: .2)
                      : _P.redLight)
                  : _P.accentSoft(context),
              borderRadius: BorderRadius.circular(12),
            ),
            child: icon == null
                ? Center(
                    child: CustomPaint(
                      key: const ValueKey('parcel-terms-weight'),
                      size: const Size.square(24),
                      painter: _WeightPainter(ink),
                    ),
                  )
                : Icon(icon, size: 24, color: ink),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: ExpressType.bodyStrong.copyWith(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: _P.text(context),
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  text,
                  style: ExpressType.body.copyWith(
                    fontSize: 14,
                    color: _P.muted(context),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Pesa (argolla y cuerpo que se ensancha), la de la maqueta. Material no trae
/// una: «scale» se ve como un reloj de arena.
class _WeightPainter extends CustomPainter {
  final Color color;
  const _WeightPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24, size.height / 24);
    final line = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeJoin = StrokeJoin.round;
    canvas.drawCircle(const Offset(12, 5), 2.6, line);
    canvas.drawPath(
      Path()
        ..moveTo(6, 8)
        ..lineTo(18, 8)
        ..lineTo(20.5, 20)
        ..lineTo(3.5, 20)
        ..close(),
      line,
    );
  }

  @override
  bool shouldRepaint(_WeightPainter old) => old.color != color;
}
