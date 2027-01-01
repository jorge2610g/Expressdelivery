import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import 'design/passenger_palette.dart';
import 'driver_home_pieces.dart';
import 'driver_merchant_logo.dart';
import 'driver_request_passenger.dart';
import 'map_vehicle_marker.dart';
import 'ride_price_mode.dart';

// Solicitudes del conductor (docs/maquetas/flujo-conductor, pantallas 2).
// Aquí solo se dibuja: los datos y las reglas llegan ya resueltos.

const Color _okGreen = Color(0xFF0F7A37);

/// Alto máximo de una tarjeta del conductor. La tarjeta mide lo que ocupa su
/// información; este tope solo actúa con letra muy grande o pantallas muy bajas,
/// para que siempre quede a la vista un trozo de mapa y sus botones.
double driverCardMaxHeight(BuildContext context) {
  final height = MediaQuery.sizeOf(context).height;
  return math.max(
      height * .64, height - MediaQuery.viewPaddingOf(context).top - 200);
}

const double driverRequestCardMargin = 12;

/// Encuadre de la ruta en el espacio libre entre el título y la tarjeta, medida
/// ya dibujada. Sirve con el mapa girado. Null si no hay con qué encuadrar.
CameraFit? driverRouteFit({
  required List<LatLng> points,
  required Size viewport,
  required EdgeInsets safeArea,
  required double cardHeight,
  bool titleVisible = false,

  /// Lo que tapa la cabecera; null = el título de la solicitud.
  double? topInset,
  double rightInset = 38,

  /// Hueco entre la ruta y la tarjeta (más si encima hay botones).
  double gap = 22,
}) {
  if (points.length < 2 || viewport.isEmpty) return null;
  // El marcador crece hacia arriba desde su punto.
  final top = safeArea.top +
      (topInset ?? (titleVisible ? 64 : 16)) +
      CompactMapMarkers.pinHeight;
  final bottom = safeArea.bottom + driverRequestCardMargin + cardHeight + gap;
  // Pantalla muy baja: se reparte lo que haya en vez de un encuadre imposible.
  final spare = viewport.height - top - bottom;
  final squeeze = spare < 48 ? (48 - spare) / 2 : 0.0;
  return CameraFit.coordinates(
    coordinates: points,
    maxZoom: 17,
    padding: EdgeInsets.fromLTRB(
      38,
      math.max(0, top - squeeze),
      rightInset,
      math.max(0, bottom - squeeze),
    ),
  );
}

/// Anillo con la cuenta atrás. Rojo en precio fijo y en los últimos 5 segundos.
class DriverRequestRing extends StatefulWidget {
  final DateTime? deadline;

  /// Turno del servidor (precio fijo): al llegar a 0 avisa con [onExpired].
  final bool fixedTurn;

  /// Segundos del aviso completo; null = lo que le queda a la solicitud.
  final int? windowSeconds;
  final double size;
  final VoidCallback? onExpired;
  const DriverRequestRing({
    super.key,
    required this.deadline,
    this.fixedTurn = false,
    this.windowSeconds,
    this.size = 56,
    this.onExpired,
  });

  @override
  State<DriverRequestRing> createState() => _DriverRequestRingState();
}

class _DriverRequestRingState extends State<DriverRequestRing> {
  Timer? _timer;
  late int _total;
  late int _left;
  bool _expiredNotified = false;

  int _remaining() {
    final deadline = widget.deadline;
    if (deadline == null) return 0;
    final ms =
        deadline.toUtc().difference(DateTime.now().toUtc()).inMilliseconds;
    return math.max(0, (ms + 999) ~/ 1000);
  }

  void _start() {
    _left = _remaining();
    _total = math.max(widget.windowSeconds ?? 1, math.max(1, _left));
    _expiredNotified = false;
  }

  @override
  void initState() {
    super.initState();
    _start();
    _timer = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (!mounted) return;
      final next = _remaining();
      if (next != _left) setState(() => _left = next);
      // Al terminar el turno el aviso se cierra solo.
      if (next <= 0 && widget.fixedTurn && !_expiredNotified) {
        _expiredNotified = true;
        widget.onExpired?.call();
      }
    });
  }

  @override
  void didUpdateWidget(covariant DriverRequestRing old) {
    super.didUpdateWidget(old);
    if (old.deadline != widget.deadline) _start();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.deadline == null) return const SizedBox.shrink();
    final open = _left > 3600;
    final seconds = widget.fixedTurn || widget.windowSeconds != null;
    final label = open
        ? 'Abierta'
        : seconds
            ? '$_left'
            : '${_left ~/ 60}:${(_left % 60).toString().padLeft(2, '0')}';
    final ink = widget.fixedTurn || _left <= 5
        ? PassengerPalette.red
        : PassengerPalette.accent(context);
    return SizedBox.square(
      dimension: widget.size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          SizedBox.square(
            dimension: widget.size - 5,
            child: CircularProgressIndicator(
              value: open ? 1 : (_left / _total).clamp(0.0, 1.0),
              strokeWidth: 5,
              backgroundColor: PassengerPalette.border(context),
              valueColor: AlwaysStoppedAnimation<Color>(ink),
            ),
          ),
          SizedBox(
            width: widget.size - 14,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                style: TextStyle(
                  color: PassengerPalette.text(context),
                  fontSize: open
                      ? 12
                      : !seconds
                          ? 15
                          : widget.size > 60
                              ? 24
                              : 20,
                  fontWeight: FontWeight.w900,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

enum DriverRequestNoteTone { info, money, wait, danger }

class DriverRequestNote extends StatelessWidget {
  final IconData icon;
  final String text;
  final DriverRequestNoteTone tone;
  const DriverRequestNote({
    super.key,
    required this.icon,
    required this.text,
    this.tone = DriverRequestNoteTone.info,
  });

  @override
  Widget build(BuildContext context) {
    final dark = PassengerPalette.isDark(context);
    final (background, ink) = switch (tone) {
      DriverRequestNoteTone.info => (
          PassengerPalette.accentSoft(context),
          dark ? const Color(0xFFC6DAFC) : PassengerPalette.blueDark,
        ),
      DriverRequestNoteTone.money => (
          dark ? const Color(0xFF12351F) : PassengerPalette.greenLight,
          dark ? const Color(0xFFB7E8C8) : const Color(0xFF14522C),
        ),
      DriverRequestNoteTone.wait => (
          dark ? const Color(0xFF3B2A0A) : const Color(0xFFFEF3C7),
          dark ? const Color(0xFFFCD9A0) : const Color(0xFF92400E),
        ),
      DriverRequestNoteTone.danger => (
          dark ? const Color(0xFF3B1512) : const Color(0xFFFEF2F2),
          dark ? const Color(0xFFFDA29B) : const Color(0xFFB42318),
        ),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Icon(icon, size: 19, color: ink),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                color: ink,
                fontSize: 13,
                height: 1.35,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// La solicitud sobre el mapa: título, cerrar y tarjeta.
class DriverRequestView extends StatefulWidget {
  final String title;
  final Widget ring;

  /// Foto verificada del pasajero, solo si la tiene.
  final String? photoPath;

  /// Pedido o envío de un local: su logo (o iniciales) en el lugar de la foto.
  final ({String name, String? logoUrl})? merchant;
  final String name;
  final bool verified;
  final String subtitle;
  final String priceLabel;
  final String price;

  /// Precio fijo: precio en verde y solo aceptar o rechazar.
  final bool fixed;

  /// Tipo de viaje. Null cuando el título ya lo dice (envío o pedido).
  final String? category;

  /// Línea bajo el encabezado (el cupón en precio fijo).
  final String? headline;

  /// Etiquetas junto al tipo de viaje; las fuertes van en azul oscuro.
  final List<({String label, bool strong})> tags;
  final List<Widget> notes;
  final String fromLabel;
  final String from;
  final String toLabel;
  final String to;
  final String pickupDistance;
  final String tripDistance;
  final String payment;

  final double fare;
  final List<double> steps;
  final String Function(num amount) money;

  /// Hora de salida de un programado, para el botón Aceptar.
  final String? scheduleLabel;
  final VoidCallback onClose;
  final VoidCallback onAccept;
  final ValueChanged<num> onQuickOffer;

  /// Aviso que depende del monto elegido (comisión de un ofertado sin plan).
  final String? Function(num amount)? offerNote;

  /// Solicitud sin precio: no hay nada que aceptar, el conductor pone el suyo.
  final VoidCallback? onOwnPrice;

  /// «Pedir sin destino»: sin destino ni montos; aceptar asigna el viaje.
  final bool agreed;
  final Widget Function(Widget card)? wrapCard;

  const DriverRequestView({
    super.key,
    required this.title,
    required this.ring,
    this.photoPath,
    this.merchant,
    required this.name,
    this.verified = false,
    required this.subtitle,
    required this.priceLabel,
    required this.price,
    required this.fixed,
    this.category,
    this.headline,
    this.tags = const [],
    this.notes = const [],
    this.fromLabel = 'Recogida',
    required this.from,
    this.toLabel = 'Destino',
    required this.to,
    required this.pickupDistance,
    required this.tripDistance,
    required this.payment,
    required this.fare,
    required this.steps,
    required this.money,
    this.scheduleLabel,
    required this.onClose,
    required this.onAccept,
    required this.onQuickOffer,
    this.offerNote,
    this.onOwnPrice,
    this.agreed = false,
    this.wrapCard,
  });

  @override
  State<DriverRequestView> createState() => _DriverRequestViewState();
}

class _DriverRequestViewState extends State<DriverRequestView> {
  int? _step;

  @override
  Widget build(BuildContext context) {
    final w = widget;
    final card = _Card(
      maxHeight: driverCardMaxHeight(context),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _header(context),
          const SizedBox(height: 12),
          Flexible(child: DriverFadeScroll(child: _details(context))),
          const SizedBox(height: 12),
          _actions(context),
        ],
      ),
    );
    // Transparente: el conductor puede mover y acercar el mapa por detrás.
    return Material(
      type: MaterialType.transparency,
      child: SafeArea(
        child: Stack(
          children: [
            Positioned(
              top: 8,
              left: 12,
              right: 12,
              child: Row(
                children: [
                  DecoratedBox(
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      boxShadow: driverFloatShadow,
                    ),
                    child: Material(
                      color: PassengerPalette.surface(context),
                      shape: const CircleBorder(),
                      child: IconButton(
                        tooltip: 'Cerrar la solicitud',
                        constraints: const BoxConstraints.tightFor(
                            width: 48, height: 48),
                        onPressed: w.onClose,
                        icon: Icon(Icons.close_rounded,
                            color: PassengerPalette.text(context)),
                      ),
                    ),
                  ),
                  Expanded(
                    child: Center(
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 44),
                        margin: const EdgeInsets.symmetric(horizontal: 8),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 20, vertical: 9),
                        decoration: BoxDecoration(
                          color: PassengerPalette.blueDark,
                          borderRadius: BorderRadius.circular(22),
                          boxShadow: driverFloatShadow,
                        ),
                        child: Text(
                          w.title,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 48),
                ],
              ),
            ),
            Positioned(
              left: driverRequestCardMargin,
              right: driverRequestCardMargin,
              bottom: driverRequestCardMargin,
              child: w.wrapCard?.call(card) ?? card,
            ),
          ],
        ),
      ),
    );
  }

  Widget _header(BuildContext context) {
    final w = widget;
    final text = PassengerPalette.text(context);
    final muted = PassengerPalette.muted(context);
    // Con letra grande el precio baja a su propia línea.
    final large = MediaQuery.textScalerOf(context).scale(16) > 19.5;
    final label = Text(
      w.priceLabel,
      style: TextStyle(
          color: muted, fontSize: 12, fontWeight: FontWeight.w700),
    );
    final ownPrice = w.onOwnPrice != null;
    // Texto en vez de un monto: parte en dos líneas y va a la derecha.
    final words = ownPrice || w.agreed;
    final priceText = Text(
        w.price,
        textAlign: words ? TextAlign.right : null,
        style: TextStyle(
          color: w.fixed
              ? (PassengerPalette.isDark(context)
                  ? const Color(0xFF7CE3A1)
                  : _okGreen)
              : PassengerPalette.accent(context),
          fontSize: w.agreed ? 12.5 : (ownPrice ? 17 : 26),
          height: 1.1,
          fontWeight: FontWeight.w900,
        ),
    );
    // «Pon tu precio» parte en dos líneas; un monto se achica.
    final price = words
        ? priceText
        : FittedBox(fit: BoxFit.scaleDown, child: priceText);
    final who = Row(
      children: [
        w.ring,
        const SizedBox(width: 10),
        if (w.merchant != null) ...[
          DriverMerchantLogo(
            key: const Key('driver-request-merchant-logo'),
            name: w.merchant!.name,
            url: w.merchant!.logoUrl,
            size: 48,
          ),
          const SizedBox(width: 10),
        ] else if (w.photoPath != null) ...[
          DriverVerifiedPassengerPhoto(path: w.photoPath!),
          const SizedBox(width: 10),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Flexible(
                    child: Text(
                      w.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          color: text,
                          fontSize: 18,
                          fontWeight: FontWeight.w900),
                    ),
                  ),
                  if (w.verified) ...[
                    const SizedBox(width: 5),
                    Icon(
                      Icons.verified_rounded,
                      size: 18,
                      color: PassengerPalette.accent(context),
                      semanticLabel: DriverRequestPassenger.verifiedLabel,
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 2),
              Text(
                w.subtitle,
                maxLines: large ? 2 : 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: muted, fontSize: 13),
              ),
            ],
          ),
        ),
        if (!large) ...[
          const SizedBox(width: 8),
          ConstrainedBox(
            constraints: BoxConstraints(
                maxWidth: w.agreed ? 82 : (ownPrice ? 76 : 130)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [label, const SizedBox(height: 1), price],
            ),
          ),
        ],
      ],
    );
    if (!large) return who;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        who,
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(child: label),
            const SizedBox(width: 10),
            Flexible(flex: 2, child: price),
          ],
        ),
      ],
    );
  }

  Widget _details(BuildContext context) {
    final w = widget;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (w.headline != null) ...[
          Text(
            w.headline!,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: PassengerPalette.isDark(context)
                  ? const Color(0xFF7CE3A1)
                  : _okGreen,
              fontSize: 14.5,
              height: 1.35,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 12),
        ],
        if (w.category != null || w.tags.isNotEmpty) ...[
          Align(
            alignment: Alignment.centerLeft,
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (w.category != null) _Tag(w.category!),
                for (final tag in w.tags) _Tag(tag.label, strong: tag.strong),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
        for (final note in w.notes) ...[note, const SizedBox(height: 12)],
        if (w.offerNote?.call(
              w.fixed || _step == null ? w.fare : w.fare + w.steps[_step!],
            )
            case final line?) ...[
          DriverRequestNote(
            key: const ValueKey('driver-commission-offer-line'),
            icon: Icons.percent_rounded,
            text: line,
          ),
          const SizedBox(height: 12),
        ],
        DriverRouteBlock(
          fromLabel: w.fromLabel,
          from: w.from,
          toLabel: w.toLabel,
          to: w.to,
        ),
        const SizedBox(height: 12),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Tile('A recoger', w.pickupDistance),
              if (!w.agreed) ...[
                const SizedBox(width: 8),
                _Tile('Viaje', w.tripDistance),
                const SizedBox(width: 8),
                _Tile('Pago', w.payment),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _actions(BuildContext context) {
    final w = widget;
    final step = w.fixed ? null : _step;
    final target = step == null ? w.fare : w.fare + w.steps[step];
    final accent = PassengerPalette.accent(context);
    final dark = PassengerPalette.isDark(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!w.fixed && !w.agreed && w.onOwnPrice == null) ...[
          Semantics(
            container: true,
            label: 'Pedir más por este viaje',
            child: Row(
              children: [
                for (var i = 0; i < w.steps.length; i++) ...[
                  if (i > 0) const SizedBox(width: 8),
                  Expanded(
                    child: Semantics(
                      selected: step == i,
                      child: OutlinedButton(
                        onPressed: () =>
                            setState(() => _step = step == i ? null : i),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 44),
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          shape: const StadiumBorder(),
                          foregroundColor: step == i
                              ? accent
                              : PassengerPalette.text(context),
                          backgroundColor: step == i
                              ? PassengerPalette.accentSoft(context)
                              : PassengerPalette.surface(context),
                          side: step == i
                              ? BorderSide(color: accent, width: 2)
                              : BorderSide(
                                  color: dark
                                      ? PassengerPalette.border(context)
                                      : PassengerPalette.fieldLine,
                                ),
                        ),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            '+ ${w.money(w.steps[i])}',
                            style: const TextStyle(
                                fontSize: 14.5, fontWeight: FontWeight.w800),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],
        Row(
          children: [
            Material(
              color:
                  dark ? const Color(0xFF3A1512) : PassengerPalette.redLight,
              shape: const CircleBorder(),
              child: IconButton(
                tooltip: w.agreed
                    ? 'Rechazar'
                    : w.fixed ? 'Rechazar' : 'Ignorar oferta',
                constraints:
                    const BoxConstraints.tightFor(width: 56, height: 56),
                onPressed: w.onClose,
                icon: Icon(
                  Icons.close_rounded,
                  size: 26,
                  color: dark ? const Color(0xFFFDA29B) : PassengerPalette.red,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton(
                onPressed: w.onOwnPrice ??
                    (step == null ? w.onAccept : () => w.onQuickOffer(target)),
                style: FilledButton.styleFrom(
                  backgroundColor: PassengerPalette.blue,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(0, 56),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  shape: const StadiumBorder(),
                ),
                child: Text(
                  w.onOwnPrice != null
                      ? driverOwnPriceButton
                      : w.agreed
                          ? 'Aceptar'
                          : (step == null ? 'Aceptar · ' : 'Contraofertar · ') +
                          w.money(target) +
                          (w.scheduleLabel != null && step == null
                              ? ' · ${w.scheduleLabel}'
                              : ''),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 17,
                    height: 1.15,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// «Esperando confirmación del pasajero», con el monto enviado.
class DriverOfferWaitingCard extends StatelessWidget {
  final int remainingSeconds;
  final String? amount;
  const DriverOfferWaitingCard({
    super.key,
    required this.remainingSeconds,
    this.amount,
  });

  @override
  Widget build(BuildContext context) {
    final seconds = remainingSeconds.clamp(0, 30);
    return _Card(
      maxHeight: driverCardMaxHeight(context),
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 22),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox.square(
              dimension: 72,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  SizedBox.square(
                    dimension: 66,
                    child: CircularProgressIndicator(
                      value: seconds / 30,
                      strokeWidth: 6,
                      backgroundColor: PassengerPalette.border(context),
                      valueColor: AlwaysStoppedAnimation<Color>(seconds <= 5
                          ? PassengerPalette.red
                          : PassengerPalette.accent(context)),
                    ),
                  ),
                  Text(
                    '$seconds',
                    textScaler: TextScaler.noScaling,
                    style: TextStyle(
                      color: PassengerPalette.text(context),
                      fontSize: 24,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Esperando confirmación del pasajero',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: PassengerPalette.text(context),
                fontSize: 20,
                height: 1.2,
                fontWeight: FontWeight.w900,
              ),
            ),
            if (amount != null) ...[
              const SizedBox(height: 12),
              _Tag('Tu oferta: $amount', size: 15),
            ],
            const SizedBox(height: 12),
            Text(
              'Mientras esperas no te llegará otra solicitud.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: PassengerPalette.muted(context),
                fontSize: 14,
                height: 1.4,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

typedef DriverRequestChip = ({IconData icon, String label});
typedef DriverRequestRow = ({
  IconData icon,
  String title,
  String near,
  String price,
  String from,
  String to,
  List<DriverRequestChip> chips,
  VoidCallback onTap,
});

/// «Solicitudes activas»: solo lo ofertado, para volver a verlo y ofertar.
class DriverRequestList extends StatelessWidget {
  final List<DriverRequestRow> rows;
  final VoidCallback onClose;
  const DriverRequestList({
    super.key,
    required this.rows,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    final text = PassengerPalette.text(context);
    final muted = PassengerPalette.muted(context);
    return Container(
      height: MediaQuery.sizeOf(context).height * .78,
      decoration: BoxDecoration(
        color: PassengerPalette.surface(context),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Container(
              width: 44,
              height: 5,
              decoration: BoxDecoration(
                color: PassengerPalette.isDark(context)
                    ? const Color(0xFF4B5563)
                    : PassengerPalette.fieldLine,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 0, 8, 8),
            child: Row(
              children: [
                Expanded(
                  child: Row(
                    children: [
                      Flexible(
                        child: Text(
                          'Solicitudes activas',
                          style: TextStyle(
                              color: text, fontSize: 22, fontWeight: FontWeight.w900),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Container(
                        constraints: const BoxConstraints(minWidth: 32),
                        padding:
                            const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                        decoration: BoxDecoration(
                          color: rows.isEmpty
                              ? PassengerPalette.soft(context)
                              : PassengerPalette.blue,
                          borderRadius: BorderRadius.circular(15),
                        ),
                        child: Text(
                          '${rows.length}',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: rows.isEmpty ? muted : Colors.white,
                            fontSize: 15,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Cerrar',
                  onPressed: onClose,
                  icon: Icon(Icons.close_rounded, color: text),
                ),
              ],
            ),
          ),
          Expanded(
            child: rows.isEmpty
                ? Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(40, 0, 40, 60),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 72,
                            height: 72,
                            decoration: BoxDecoration(
                              color: PassengerPalette.accentSoft(context),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(Icons.radar_rounded,
                                size: 36,
                                color: PassengerPalette.accent(context)),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            'No hay solicitudes activas',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                                color: text,
                                fontSize: 18,
                                fontWeight: FontWeight.w900),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Cuando llegue una, aparecerá aquí y también te avisaremos en Inicio.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                                color: muted, fontSize: 14, height: 1.4),
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView.separated(
                    padding: EdgeInsets.fromLTRB(
                        14, 4, 14, 20 + MediaQuery.paddingOf(context).bottom),
                    itemCount: rows.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (context, i) => _ListRow(rows[i]),
                  ),
          ),
        ],
      ),
    );
  }
}

class _ListRow extends StatelessWidget {
  final DriverRequestRow row;
  const _ListRow(this.row);

  @override
  Widget build(BuildContext context) {
    final text = PassengerPalette.text(context);
    final muted = PassengerPalette.muted(context);
    return Material(
      color: PassengerPalette.surface(context),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(color: PassengerPalette.border(context)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: row.onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: PassengerPalette.accentSoft(context),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(row.icon,
                        size: 23, color: PassengerPalette.accent(context)),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          row.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              color: text,
                              fontSize: 16,
                              fontWeight: FontWeight.w900),
                        ),
                        if (row.near.isNotEmpty)
                          Text(
                            row.near,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: muted, fontSize: 13),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    row.price,
                    style: TextStyle(
                      color: PassengerPalette.accent(context),
                      fontSize: 20,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              DriverRouteBlock(from: row.from, to: row.to),
              if (row.chips.isNotEmpty) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final chip in row.chips)
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: PassengerPalette.soft(context),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(chip.icon, size: 15, color: muted),
                            const SizedBox(width: 5),
                            Flexible(
                              child: Text(
                                chip.label,
                                style: TextStyle(
                                  color: text,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _Card extends StatelessWidget {
  final double maxHeight;
  final EdgeInsets padding;
  final Widget child;
  const _Card({
    required this.maxHeight,
    required this.child,
    this.padding = const EdgeInsets.all(16),
  });

  @override
  Widget build(BuildContext context) => Container(
        constraints: BoxConstraints(maxHeight: maxHeight),
        padding: padding,
        decoration: BoxDecoration(
          color: PassengerPalette.surface(context),
          borderRadius: BorderRadius.circular(28),
          boxShadow: const [
            BoxShadow(
              color: Color(0x3D111827),
              blurRadius: 24,
              offset: Offset(0, 6),
            ),
          ],
        ),
        child: child,
      );
}

/// Recogida y destino con sus puntos unidos por una línea.
class DriverRouteBlock extends StatelessWidget {
  final String? fromLabel;
  final String from;
  final String? toLabel;
  final String to;

  /// Los dos puntos en negrita (detalle del servicio).
  final bool bold;
  const DriverRouteBlock({
    super.key,
    this.fromLabel,
    required this.from,
    this.toLabel,
    required this.to,
    this.bold = false,
  });

  @override
  Widget build(BuildContext context) {
    final muted = PassengerPalette.muted(context);
    final list = fromLabel == null;
    Widget stop(String? label, String value, {required bool faint}) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (label != null)
              Text(label, style: TextStyle(color: muted, fontSize: 12)),
            Text(
              value,
              maxLines: list && !bold ? 1 : null,
              overflow: list && !bold ? TextOverflow.ellipsis : null,
              style: TextStyle(
                color: faint ? muted : PassengerPalette.text(context),
                fontSize: list ? 14.5 : 15,
                fontWeight: faint ? FontWeight.w400 : FontWeight.w800,
              ),
            ),
          ],
        );
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 20,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(
                children: [
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                          color: PassengerPalette.accent(context), width: 3),
                    ),
                  ),
                  const Expanded(
                    child: SizedBox(
                      width: 2,
                      child: ColoredBox(color: PassengerPalette.blueBorder),
                    ),
                  ),
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: PassengerPalette.isDark(context)
                          ? PassengerPalette.accent(context)
                          : PassengerPalette.blueDark,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                stop(fromLabel, from, faint: false),
                SizedBox(height: list ? 6 : 8),
                stop(toLabel, to, faint: list && !bold),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  final String label;
  final String value;
  const _Tile(this.label, this.value);

  @override
  Widget build(BuildContext context) => Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: PassengerPalette.soft(context),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label,
                  style: TextStyle(
                      color: PassengerPalette.muted(context), fontSize: 12)),
              const SizedBox(height: 2),
              Text(
                value,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: PassengerPalette.text(context),
                  fontSize: 15,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),
        ),
      );
}

class _Tag extends StatelessWidget {
  final String label;
  final double size;
  final bool strong;
  const _Tag(this.label, {this.size = 12.5, this.strong = false});

  @override
  Widget build(BuildContext context) => Container(
        padding: EdgeInsets.symmetric(horizontal: 11, vertical: size > 13 ? 7 : 4),
        decoration: BoxDecoration(
          color: strong
              ? PassengerPalette.blueDark
              : PassengerPalette.accentSoft(context),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: strong
                ? Colors.white
                : PassengerPalette.isDark(context)
                    ? const Color(0xFFC6DAFC)
                    : PassengerPalette.blueDark,
            fontSize: size,
            fontWeight: FontWeight.w800,
          ),
        ),
      );
}

/// El medio de la tarjeta. Normalmente mide lo que ocupa; solo si no cabe ni
/// con el tope de [driverCardMaxHeight] se desliza y se desvanece abajo.
class DriverFadeScroll extends StatefulWidget {
  final Widget child;
  const DriverFadeScroll({super.key, required this.child});

  @override
  State<DriverFadeScroll> createState() => _DriverFadeScrollState();
}

class _DriverFadeScrollState extends State<DriverFadeScroll> {
  bool _more = false;

  bool _update(ScrollMetrics metrics) {
    final more = metrics.extentAfter > 2;
    if (more != _more) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() => _more = more);
      });
    }
    return false;
  }

  @override
  Widget build(BuildContext context) => ShaderMask(
        blendMode: BlendMode.dstIn,
        shaderCallback: (rect) => LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          stops: const [0, .8, 1],
          colors: [
            Colors.black,
            Colors.black,
            _more ? Colors.transparent : Colors.black,
          ],
        ).createShader(rect),
        child: NotificationListener<ScrollMetricsNotification>(
          onNotification: (n) => _update(n.metrics),
          child: NotificationListener<ScrollUpdateNotification>(
            onNotification: (n) => _update(n.metrics),
            child: SingleChildScrollView(child: widget.child),
          ),
        ),
      );
}
